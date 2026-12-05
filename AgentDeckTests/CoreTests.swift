import Foundation
import Testing
@testable import AgentDeck

private func event(_ json: String) -> HookEvent {
    HookEvent(payload: JSONValue.parse(Data(json.utf8))!)
}

private func newSession() -> Session {
    Session(id: "s1", cwd: "/Users/me/proj", startedAt: .now, lastEventAt: .now, colorIndex: 0)
}

@Suite struct ReducerTests {
    @Test func promptSetsTitleAndWorking() {
        var s = newSession()
        SessionReducer.apply(event(#"{"hook_event_name":"UserPromptSubmit","session_id":"s1","prompt":"polish the video"}"#), to: &s)
        #expect(s.phase == .working)
        #expect(s.displayTitle == "proj · polish the video")
    }

    @Test func toolStepLifecycle() {
        var s = newSession()
        SessionReducer.apply(event(#"{"hook_event_name":"PreToolUse","session_id":"s1","tool_name":"Bash","tool_use_id":"t1","tool_input":{"command":"npm test","description":"Run tests"}}"#), to: &s)
        #expect(s.activity == "Run tests")
        #expect(s.lastCommand == "npm test")
        #expect(s.steps.last?.state == .running)
        SessionReducer.apply(event(#"{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"Bash","tool_use_id":"t1","tool_input":{"command":"npm test"},"tool_response":{"stdout":"ok\n5 passed"}}"#), to: &s)
        #expect(s.steps.last?.state == .done)
        #expect(s.lastCommandOutput == "ok\n5 passed")
    }

    @Test func todoWriteReplacesTasks() {
        var s = newSession()
        s.phase = .working
        SessionReducer.apply(event(#"{"hook_event_name":"PreToolUse","session_id":"s1","tool_name":"TodoWrite","tool_input":{"todos":[{"content":"Cut footage","status":"completed","activeForm":"Cutting footage"},{"content":"Render","status":"in_progress","activeForm":"Rendering"},{"content":"Export","status":"pending","activeForm":"Exporting"}]}}"#), to: &s)
        #expect(s.tasks.count == 3)
        #expect(s.completedCount == 1)
        #expect(s.currentTask?.subject == "Render")
    }

    @Test func taskCreateAndUpdate() {
        var s = newSession()
        s.phase = .working
        SessionReducer.apply(event(#"{"hook_event_name":"TaskCreated","session_id":"s1","task_id":"1","task_subject":"Write script"}"#), to: &s)
        SessionReducer.apply(event(#"{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"TaskCreate","tool_input":{"subject":"Write script","activeForm":"Writing script"},"tool_response":{"task":{"id":"1"}}}"#), to: &s)
        SessionReducer.apply(event(#"{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"TaskCreate","tool_input":{"subject":"Record"},"tool_response":"Task #2 created successfully"}"#), to: &s)
        #expect(s.tasks.map(\.id) == ["1", "2"])
        SessionReducer.apply(event(#"{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"TaskUpdate","tool_input":{"taskId":"1","status":"in_progress"}}"#), to: &s)
        #expect(s.activity == "Writing script")
        SessionReducer.apply(event(#"{"hook_event_name":"TaskCompleted","session_id":"s1","task_id":"1","task_subject":"Write script"}"#), to: &s)
        #expect(s.completedCount == 1)
        #expect(s.progress == 0.5)
    }

    @Test func stopGoesIdle() {
        var s = newSession()
        s.phase = .working
        SessionReducer.apply(event(#"{"hook_event_name":"Stop","session_id":"s1"}"#), to: &s)
        #expect(s.phase == .idle)
    }

    @Test func parsesQuestions() {
        let input = JSONValue.parse(Data(#"{"questions":[{"question":"Which hook?","header":"Hook","multiSelect":false,"options":[{"label":"Pain","description":"d"},{"label":"Number"}]}]}"#.utf8))!
        let qs = SessionReducer.parseQuestions(input)
        #expect(qs.count == 1)
        #expect(qs[0].options.map(\.label) == ["Pain", "Number"])
    }
}

@Suite struct ReplyTests {
    @Test func allowAndDenyShape() {
        let allow = JSONValue.parse(HookReply.allowPermission())!
        #expect(allow["hookSpecificOutput"]?["hookEventName"]?.string == "PermissionRequest")
        #expect(allow["hookSpecificOutput"]?["decision"]?["behavior"]?.string == "allow")
        let deny = JSONValue.parse(HookReply.denyPermission())!
        #expect(deny["hookSpecificOutput"]?["decision"]?["behavior"]?.string == "deny")
        #expect(deny["hookSpecificOutput"]?["decision"]?["message"]?.string != nil)
    }

    @Test func answerKeepsOriginalInput() {
        let input = JSONValue.parse(Data(#"{"questions":[{"question":"Which hook?","header":"Hook","multiSelect":false,"options":[{"label":"Pain"}]}]}"#.utf8))!
        let reply = JSONValue.parse(HookReply.answerQuestions(originalInput: input, answers: ["Which hook?": ["Pain"]]))!
        let out = reply["hookSpecificOutput"]!
        #expect(out["hookEventName"]?.string == "PreToolUse")
        #expect(out["permissionDecision"]?.string == "allow")
        #expect(out["updatedInput"]?["questions"] == input["questions"])
        #expect(out["updatedInput"]?["answers"]?["Which hook?"]?.string == "Pain")
        // Integers must stay integers when re-encoded.
        #expect(String(data: JSONValue.number(5).encoded(), encoding: .utf8) == "5")
    }
}

@Suite struct InstallerTests {
    let cmd = "\"/Users/me/.agentdeck/agentdeck-hook.sh\""

    @Test func mergePreservesUserHooksAndIsIdempotent() {
        let user: [String: Any] = [
            "model": "opus",
            "hooks": ["PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "my-linter"]]]]],
        ]
        let once = HookInstaller.merged(user, command: cmd)
        let twice = HookInstaller.merged(once, command: cmd)
        #expect(once["model"] as? String == "opus")
        let pre = (twice["hooks"] as! [String: Any])["PreToolUse"] as! [[String: Any]]
        #expect(pre.count == 2)   // user's hook + exactly one of ours
        #expect(HookInstaller.isInstalled(in: twice))
    }

    @Test func removeRestoresOriginal() {
        let user: [String: Any] = [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "say done"]]]]],
        ]
        let removed = HookInstaller.removed(HookInstaller.merged(user, command: cmd))
        #expect(!HookInstaller.isInstalled(in: removed))
        let hooks = removed["hooks"] as! [String: Any]
        #expect(Array(hooks.keys) == ["Stop"])
        #expect(HookInstaller.removed(HookInstaller.merged([:], command: cmd)).isEmpty)
    }

    @Test func detectsPartialInstallForUninstall() {
        let full = HookInstaller.merged([:], command: cmd)
        var hooks = full["hooks"] as! [String: Any]
        hooks.removeValue(forKey: "Stop")
        let partial: [String: Any] = ["hooks": hooks]
        #expect(!HookInstaller.isInstalled(in: partial))
        #expect(HookInstaller.hasAnyHook(in: partial))
        #expect(!HookInstaller.hasAnyHook(in: HookInstaller.removed(partial)))
        #expect(!HookInstaller.hasAnyHook(in: ["hooks": ["Stop": [["hooks": [["command": "say done"]]]]]]))
    }
}

@Suite struct SettingsParseTests {
    @Test func refusesInvalidJSON() {
        #expect(throws: HookInstaller.InstallError.self) {
            try HookInstaller.parseSettings(Data(#"{"model": opus"#.utf8), path: "x")
        }
        #expect(throws: HookInstaller.InstallError.self) {
            try HookInstaller.parseSettings(Data("// comment\n{}".utf8), path: "x")
        }
    }

    @Test func emptyFileIsEmptySettings() throws {
        #expect(try HookInstaller.parseSettings(Data("  \n".utf8), path: "x").isEmpty)
        #expect(try HookInstaller.parseSettings(Data(#"{"a":1}"#.utf8), path: "x")["a"] as? Int == 1)
    }
}

@Suite struct HTTPParseTests {
    @Test func waitsForFullBody() {
        let body = #"{"a":1}"#
        let full = "POST /hook HTTP/1.1\r\nX-AgentDeck-Token: abc\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
        let partial = Data(full.utf8).dropLast(2)
        #expect(HookServer.parse(Data(partial)) == nil)
        let parsed = HookServer.parse(Data(full.utf8))
        #expect(parsed?.method == "POST")
        #expect(parsed?.request.headers["x-agentdeck-token"] == "abc")
        #expect(parsed?.request.body == Data(body.utf8))
    }
}
