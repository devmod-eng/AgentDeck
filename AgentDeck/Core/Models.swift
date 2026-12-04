import Foundation

/// Where a session's process lives — used to jump back to its window.
struct HookContext: Sendable, Equatable {
    var pid: Int32?
    var tty: String?
    var termProgram: String?
    var bundleId: String?
    var itermSession: String?

    init(pid: Int32? = nil, tty: String? = nil, termProgram: String? = nil,
         bundleId: String? = nil, itermSession: String? = nil) {
        self.pid = pid; self.tty = tty; self.termProgram = termProgram
        self.bundleId = bundleId; self.itermSession = itermSession
    }

    init(headers: [String: String]) {
        func h(_ k: String) -> String? {
            guard let v = headers[k.lowercased()], !v.isEmpty, v != "??" else { return nil }
            return v
        }
        pid = h("x-claude-pid").flatMap { Int32($0) }
        tty = h("x-tty")
        termProgram = h("x-term-program")
        bundleId = h("x-bundle-id")
        itermSession = h("x-iterm-session")
    }

    /// Merge, keeping known values when the new event lacks them.
    func merged(with new: HookContext) -> HookContext {
        HookContext(pid: new.pid ?? pid, tty: new.tty ?? tty, termProgram: new.termProgram ?? termProgram,
                    bundleId: new.bundleId ?? bundleId, itermSession: new.itermSession ?? itermSession)
    }
}

struct HookEvent: Sendable {
    let payload: JSONValue

    var name: String { payload["hook_event_name"]?.string ?? "" }
    var sessionId: String { payload["session_id"]?.string ?? "unknown" }
    var cwd: String? { payload["cwd"]?.string }
    var toolName: String { payload["tool_name"]?.string ?? "" }
    var toolInput: JSONValue { payload["tool_input"] ?? .object([:]) }
    var toolUseId: String? { payload["tool_use_id"]?.string }
    var isSubagent: Bool { payload["agent_id"]?.string != nil }
}

enum TaskStatus: String, Sendable {
    case pending
    case inProgress = "in_progress"
    case completed
}

struct AgentTask: Identifiable, Equatable, Sendable {
    var id: String
    var subject: String
    var activeForm: String?
    var status: TaskStatus
}

struct Step: Identifiable, Equatable, Sendable {
    enum State: Sendable { case running, done, failed }
    let id: String
    var icon: String
    var text: String
    var state: State
    var date: Date
}

enum Phase: Equatable, Sendable {
    case starting, working, needsPermission, asking, idle
}

struct Session: Identifiable, Equatable, Sendable {
    let id: String
    var cwd: String
    var sessionTitle: String?
    var firstPrompt: String?
    var startedAt: Date
    var lastEventAt: Date
    var phase: Phase = .starting
    var activity: String = "Starting up"
    var tasks: [AgentTask] = []
    var steps: [Step] = []
    var lastCommand: String?
    var lastCommandOutput: String?
    var context = HookContext()
    var colorIndex: Int

    var projectName: String {
        let name = (cwd as NSString).lastPathComponent
        return name.isEmpty ? "Claude" : name
    }

    var displayTitle: String {
        if let t = sessionTitle, !t.isEmpty { return "\(projectName) · \(t)" }
        if let p = firstPrompt, !p.isEmpty { return "\(projectName) · \(p.truncated(32))" }
        return projectName
    }

    var completedCount: Int { tasks.filter { $0.status == .completed }.count }
    var currentTask: AgentTask? {
        tasks.first { $0.status == .inProgress } ?? tasks.first { $0.status == .pending }
    }
    var progress: Double { tasks.isEmpty ? 0 : Double(completedCount) / Double(tasks.count) }
}

struct QuestionOption: Equatable, Sendable, Identifiable {
    var id: String { label }
    let label: String
    let description: String?
}

struct Question: Equatable, Sendable, Identifiable {
    var id: String { question }
    let question: String
    let header: String?
    let options: [QuestionOption]
    let multiSelect: Bool
}

struct PendingRequest: Identifiable, Sendable {
    enum Kind: Sendable {
        case permission(tool: String, summary: String, detail: String?)
        case question([Question])
    }
    let id: UUID
    let sessionId: String
    let kind: Kind
    let toolInput: JSONValue
    let createdAt: Date
}

extension String {
    func truncated(_ n: Int) -> String {
        let oneLine = replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return oneLine.count <= n ? oneLine : String(oneLine.prefix(n - 1)) + "…"
    }
}
