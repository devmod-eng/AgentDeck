import Foundation

/// Pure state transitions: hook event → session. No I/O, so it is unit-tested directly.
enum SessionReducer {
    static let maxSteps = 40

    static func apply(_ e: HookEvent, to s: inout Session, now: Date = Date()) {
        s.lastEventAt = now
        if let cwd = e.cwd, !cwd.isEmpty, s.cwd.isEmpty || e.name == "SessionStart" { s.cwd = cwd }
        if let t = e.payload["session_title"]?.string, !t.isEmpty { s.sessionTitle = t }

        switch e.name {
        case "SessionStart":
            if e.payload["source"]?.string == "clear" {
                s.tasks = []; s.steps = []; s.firstPrompt = nil; s.sessionTitle = nil
            }
            s.phase = .idle
            s.activity = "Ready"

        case "UserPromptSubmit":
            let prompt = e.payload["prompt"]?.string ?? ""
            if s.firstPrompt == nil, !prompt.isEmpty, !prompt.hasPrefix("/") { s.firstPrompt = prompt }
            s.phase = .working
            s.activity = "Thinking…"
            addStep(&s, id: "prompt-\(now.timeIntervalSince1970)", icon: "person.fill",
                    text: prompt.truncated(80), state: .done, now: now)

        case "PreToolUse":
            s.phase = .working
            applyTaskTool(e, to: &s)
            if isTaskTool(e.toolName) { break }
            let (icon, text) = describe(tool: e.toolName, input: e.toolInput)
            s.activity = e.isSubagent ? "Subagent: \(text)" : text
            if e.toolName == "Bash" { s.lastCommand = e.toolInput["command"]?.string; s.lastCommandOutput = nil }
            addStep(&s, id: e.toolUseId ?? UUID().uuidString, icon: icon, text: s.activity, state: .running, now: now)

        case "PostToolUse", "PostToolUseFailure":
            let failed = e.name == "PostToolUseFailure"
            applyTaskTool(e, to: &s)
            if let id = e.toolUseId, let i = s.steps.lastIndex(where: { $0.id == id }) {
                s.steps[i].state = failed ? .failed : .done
            }
            if e.toolName == "Bash" {
                let r = e.payload["tool_response"]
                let out = r?["stdout"]?.string ?? r?.string ?? e.payload["error"]?.string
                if let out { s.lastCommandOutput = tail(out, lines: 6) }
            }
            if s.phase == .needsPermission || s.phase == .asking { s.phase = .working }
            if s.phase == .working { s.activity = currentActivity(s) }

        case "PermissionRequest":
            s.phase = .needsPermission
            s.activity = "Needs permission: \(describe(tool: e.toolName, input: e.toolInput).1)"

        case "Notification":
            switch e.payload["notification_type"]?.string {
            case "idle_prompt": s.phase = .idle; s.activity = "Waiting for you"
            case "permission_prompt" where s.phase != .needsPermission:
                s.activity = e.payload["message"]?.string ?? "Needs your attention"
            default: break
            }

        case "Stop":
            s.phase = .idle
            for i in s.steps.indices where s.steps[i].state == .running { s.steps[i].state = .done }
            s.activity = s.tasks.isEmpty || s.completedCount == s.tasks.count ? "Done — waiting for you" : "Paused — waiting for you"

        case "TaskCreated":
            let id = e.payload["task_id"]?.string ?? "\(s.tasks.count + 1)"
            let subject = e.payload["task_subject"]?.string ?? "Task \(id)"
            upsertTask(&s, AgentTask(id: id, subject: subject, activeForm: nil, status: .pending))

        case "TaskCompleted":
            if let i = findTask(s, id: e.payload["task_id"]?.string, subject: e.payload["task_subject"]?.string) {
                s.tasks[i].status = .completed
            }

        default: break
        }
    }

    // MARK: Tasks

    static func isTaskTool(_ name: String) -> Bool {
        ["TaskCreate", "TaskUpdate", "TodoWrite", "TaskList", "TaskGet"].contains(name)
    }

    /// Task tools: TodoWrite is applied on PreToolUse (input is the whole list);
    /// TaskCreate/TaskUpdate on PostToolUse (the response carries the id).
    static func applyTaskTool(_ e: HookEvent, to s: inout Session) {
        let input = e.toolInput
        switch (e.name, e.toolName) {
        case ("PreToolUse", "TodoWrite"):
            guard let todos = input["todos"]?.array else { return }
            s.tasks = todos.enumerated().map { i, t in
                AgentTask(id: t["id"]?.string ?? "\(i + 1)",
                          subject: t["content"]?.string ?? t["subject"]?.string ?? "Task \(i + 1)",
                          activeForm: t["activeForm"]?.string,
                          status: TaskStatus(rawValue: t["status"]?.string ?? "") ?? .pending)
            }
        case ("PostToolUse", "TaskCreate"):
            let subject = input["subject"]?.string ?? input["content"]?.string ?? "Task"
            let response = e.payload["tool_response"] ?? .null
            let id = response.firstString(forKeys: ["id", "taskId", "task_id"])
                ?? response.string.flatMap(firstNumberAfterHash)
                ?? findTask(s, id: nil, subject: subject).map { s.tasks[$0].id }
                ?? "\(s.tasks.count + 1)"
            var task = AgentTask(id: id, subject: subject, activeForm: input["activeForm"]?.string, status: .pending)
            if let i = findTask(s, id: id, subject: subject) { task.status = s.tasks[i].status }
            upsertTask(&s, task)
        case ("PostToolUse", "TaskUpdate"):
            let id = input["taskId"]?.string ?? input["task_id"]?.string ?? input["id"]?.string
            guard let i = findTask(s, id: id, subject: nil) else { return }
            if let st = input["status"]?.string {
                if st == "deleted" { s.tasks.remove(at: i); return }
                if let status = TaskStatus(rawValue: st) { s.tasks[i].status = status }
            }
            if let subj = input["subject"]?.string { s.tasks[i].subject = subj }
            if let af = input["activeForm"]?.string { s.tasks[i].activeForm = af }
        default: break
        }
        if e.name == "PostToolUse", isTaskTool(e.toolName) || e.toolName == "TodoWrite", s.phase == .working {
            s.activity = currentActivity(s)
        }
    }

    static func upsertTask(_ s: inout Session, _ t: AgentTask) {
        if let i = findTask(s, id: t.id, subject: t.subject) {
            s.tasks[i].id = t.id
            s.tasks[i].subject = t.subject
            if t.activeForm != nil { s.tasks[i].activeForm = t.activeForm }
        } else {
            s.tasks.append(t)
        }
    }

    static func findTask(_ s: Session, id: String?, subject: String?) -> Int? {
        if let id, let i = s.tasks.firstIndex(where: { $0.id == id }) { return i }
        if let subject, let i = s.tasks.firstIndex(where: { $0.subject == subject }) { return i }
        return nil
    }

    static func currentActivity(_ s: Session) -> String {
        if let t = s.tasks.first(where: { $0.status == .inProgress }) { return t.activeForm ?? t.subject }
        return s.steps.last(where: { $0.state == .running })?.text ?? s.steps.last?.text ?? "Working…"
    }

    private static func firstNumberAfterHash(_ text: String) -> String? {
        guard let r = text.range(of: #"#(\d+)"#, options: .regularExpression) else { return nil }
        return String(text[r].dropFirst())
    }

    // MARK: Steps

    static func addStep(_ s: inout Session, id: String, icon: String, text: String, state: Step.State, now: Date) {
        s.steps.append(Step(id: id, icon: icon, text: text, state: state, date: now))
        if s.steps.count > maxSteps { s.steps.removeFirst(s.steps.count - maxSteps) }
    }

    static func describe(tool: String, input: JSONValue) -> (icon: String, text: String) {
        func file(_ k: String = "file_path") -> String {
            (input[k]?.string).map { ($0 as NSString).lastPathComponent } ?? "file"
        }
        switch tool {
        case "Bash":
            let d = input["description"]?.string
            return ("terminal", d ?? "Running \(input["command"]?.string?.truncated(48) ?? "a command")")
        case "Read": return ("doc.text", "Reading \(file())")
        case "Edit", "MultiEdit": return ("pencil", "Editing \(file())")
        case "Write": return ("square.and.pencil", "Writing \(file())")
        case "NotebookEdit": return ("pencil", "Editing \(file("notebook_path"))")
        case "Grep": return ("magnifyingglass", "Searching for \(input["pattern"]?.string?.truncated(30) ?? "text")")
        case "Glob": return ("folder", "Finding \(input["pattern"]?.string?.truncated(30) ?? "files")")
        case "WebFetch":
            let host = (input["url"]?.string).flatMap { URL(string: $0)?.host } ?? "the web"
            return ("globe", "Fetching \(host)")
        case "WebSearch": return ("globe", "Searching the web: \(input["query"]?.string?.truncated(30) ?? "")")
        case "Task", "Agent": return ("person.2", "Delegating: \(input["description"]?.string?.truncated(36) ?? "subtask")")
        case "AskUserQuestion": return ("questionmark.bubble", "Asking you a question")
        case "ToolSearch": return ("shippingbox", "Loading tools")
        case "Skill": return ("sparkles", "Using skill \(input["skill"]?.string ?? "")")
        default:
            if tool.hasPrefix("mcp__") {
                let parts = tool.split(separator: "_", omittingEmptySubsequences: true)
                return ("puzzlepiece", "Using \(parts.last.map(String.init) ?? tool)")
            }
            return ("wrench", "Using \(tool)")
        }
    }

    static func tail(_ text: String, lines: Int) -> String {
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        return all.suffix(lines).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Prompts

    static func parseQuestions(_ input: JSONValue) -> [Question] {
        (input["questions"]?.array ?? []).compactMap { q in
            guard let text = q["question"]?.string else { return nil }
            let opts = (q["options"]?.array ?? []).compactMap { o -> QuestionOption? in
                guard let l = o["label"]?.string else { return nil }
                return QuestionOption(label: l, description: o["description"]?.string)
            }
            return Question(question: text, header: q["header"]?.string, options: opts,
                            multiSelect: q["multiSelect"]?.bool ?? false)
        }
    }

    static func permissionSummary(tool: String, input: JSONValue) -> (summary: String, detail: String?) {
        let desc = describe(tool: tool, input: input).text
        switch tool {
        case "Bash": return (desc, input["command"]?.string)
        case "Edit", "MultiEdit", "Write", "Read": return (desc, input["file_path"]?.string)
        case "WebFetch": return (desc, input["url"]?.string)
        default:
            let raw = String(data: input.encoded(), encoding: .utf8)
            return (desc, raw.map { $0.truncated(160) })
        }
    }
}

/// Builds the JSON replies Claude Code expects from blocking hooks.
enum HookReply {
    static func allowPermission() -> Data {
        JSONValue.object(["hookSpecificOutput": .object([
            "hookEventName": .string("PermissionRequest"),
            "decision": .object(["behavior": .string("allow")]),
        ])]).encoded()
    }

    static func denyPermission(message: String = "The user denied this from AgentDeck.") -> Data {
        JSONValue.object(["hookSpecificOutput": .object([
            "hookEventName": .string("PermissionRequest"),
            "decision": .object(["behavior": .string("deny"), "message": .string(message)]),
        ])]).encoded()
    }

    /// Allow AskUserQuestion with the original input plus `answers` (question text → label).
    /// Multi-select answers are joined with ", ".
    static func answerQuestions(originalInput: JSONValue, answers: [String: [String]]) -> Data {
        var input = originalInput.object ?? [:]
        input["answers"] = .object(answers.mapValues { .string($0.joined(separator: ", ")) })
        return JSONValue.object(["hookSpecificOutput": .object([
            "hookEventName": .string("PreToolUse"),
            "permissionDecision": .string("allow"),
            "updatedInput": .object(input),
        ])]).encoded()
    }
}
