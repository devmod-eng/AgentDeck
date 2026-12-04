import AppKit
import Foundation
import Observation

/// App-wide state: live sessions and prompts waiting on the user.
@MainActor
@Observable
final class SessionStore {
    private(set) var sessions: [Session] = []
    private(set) var pending: [PendingRequest] = []
    var selectedSessionId: String?

    var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: "soundEnabled") }
    }
    /// Seconds before an unanswered prompt is handed back to the terminal.
    var handBackAfter: TimeInterval {
        didSet { UserDefaults.standard.set(handBackAfter, forKey: "handBackAfter") }
    }

    /// Called whenever a new prompt needs the user (to surface the panel).
    var onAttentionNeeded: (() -> Void)?

    @ObservationIgnored private var responders: [UUID: any HookReplying] = [:]
    @ObservationIgnored private var dismissed: Set<String> = []
    @ObservationIgnored private var colorCounter = 0
    @ObservationIgnored private var livenessTimer: Timer?

    init() {
        let d = UserDefaults.standard
        soundEnabled = d.object(forKey: "soundEnabled") as? Bool ?? true
        handBackAfter = d.object(forKey: "handBackAfter") as? Double ?? 120
        livenessTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pruneDeadSessions() }
        }
    }

    func session(_ id: String) -> Session? { sessions.first { $0.id == id } }
    func pendingRequest(for sessionId: String) -> PendingRequest? { pending.first { $0.sessionId == sessionId } }

    // MARK: Incoming hooks

    func handle(_ request: HookRequest, responder: any HookReplying) {
        guard let payload = JSONValue.parse(request.body) else { responder.respond(nil); return }
        let event = HookEvent(payload: payload)
        let context = HookContext(headers: request.headers)
        let sid = event.sessionId

        if event.name == "SessionEnd" {
            releasePending(for: sid)
            sessions.removeAll { $0.id == sid }
            dismissed.remove(sid)
            if selectedSessionId == sid { selectedSessionId = nil }
            responder.respond(nil)
            return
        }

        if event.name == "SessionStart" || event.name == "UserPromptSubmit" { dismissed.remove(sid) }
        if event.name == "Stop" { releasePending(for: sid) }

        var session = self.session(sid) ?? newSession(sid, cwd: event.cwd)
        session.context = session.context.merged(with: context)
        SessionReducer.apply(event, to: &session)

        // Blocking prompts.
        var held = false
        if event.name == "PermissionRequest", event.toolName != "AskUserQuestion" {
            let (summary, detail) = SessionReducer.permissionSummary(tool: event.toolName, input: event.toolInput)
            hold(PendingRequest(id: UUID(), sessionId: sid,
                                kind: .permission(tool: event.toolName, summary: summary, detail: detail),
                                toolInput: event.toolInput, createdAt: Date()), responder: responder)
            held = true
        } else if event.name == "PreToolUse", event.toolName == "AskUserQuestion", !event.isSubagent {
            let questions = SessionReducer.parseQuestions(event.toolInput)
            if !questions.isEmpty {
                session.phase = .asking
                session.activity = "Asking: \(questions[0].question.truncated(50))"
                hold(PendingRequest(id: UUID(), sessionId: sid, kind: .question(questions),
                                    toolInput: event.toolInput, createdAt: Date()), responder: responder)
                held = true
            }
        }

        upsert(session)
        if !held { responder.respond(nil) }
    }

    private func newSession(_ id: String, cwd: String?) -> Session {
        defer { colorCounter += 1 }
        return Session(id: id, cwd: cwd ?? "", startedAt: Date(), lastEventAt: Date(), colorIndex: colorCounter)
    }

    private func upsert(_ s: Session) {
        if let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i] = s } else { sessions.append(s) }
    }

    var visibleSessions: [Session] { sessions.filter { !dismissed.contains($0.id) } }

    // MARK: Prompts

    private func hold(_ req: PendingRequest, responder: any HookReplying) {
        releasePending(for: req.sessionId)   // only one open prompt per session
        pending.append(req)
        responders[req.id] = responder
        dismissed.remove(req.sessionId)
        responder.onClose { [weak self] in
            Task { @MainActor in self?.dropPending(req.id) }
        }
        let delay = handBackAfter
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated { self?.resolve(req.id, with: nil) }
        }
        if soundEnabled { NSSound(named: "Glass")?.play() }
        onAttentionNeeded?()
    }

    /// Reply to a held hook. `nil` hands the prompt back to Claude Code's own UI.
    func resolve(_ id: UUID, with reply: Data?) {
        guard let req = pending.first(where: { $0.id == id }) else { return }
        responders.removeValue(forKey: id)?.respond(reply)
        pending.removeAll { $0.id == id }
        if var s = session(req.sessionId) {
            if reply == nil {
                s.activity = "Waiting for you in the terminal"
            } else {
                s.phase = .working
                s.activity = "Working…"
            }
            upsert(s)
        }
    }

    func allow(_ id: UUID) { resolve(id, with: HookReply.allowPermission()) }
    func deny(_ id: UUID) { resolve(id, with: HookReply.denyPermission()) }
    func handBack(_ id: UUID) { resolve(id, with: nil) }

    func answer(_ id: UUID, answers: [String: [String]]) {
        guard let req = pending.first(where: { $0.id == id }) else { return }
        resolve(id, with: HookReply.answerQuestions(originalInput: req.toolInput, answers: answers))
    }

    private func dropPending(_ id: UUID) {
        responders.removeValue(forKey: id)
        pending.removeAll { $0.id == id }
    }

    private func releasePending(for sessionId: String) {
        for req in pending where req.sessionId == sessionId { resolve(req.id, with: nil) }
    }

    // MARK: Housekeeping

    func dismiss(_ sessionId: String) {
        releasePending(for: sessionId)
        dismissed.insert(sessionId)
        if selectedSessionId == sessionId { selectedSessionId = nil }
    }

    private func pruneDeadSessions() {
        let now = Date()
        for s in sessions {
            let dead: Bool
            if let pid = s.context.pid {
                dead = kill(pid, 0) != 0 && errno == ESRCH
            } else {
                dead = now.timeIntervalSince(s.lastEventAt) > 6 * 3600
            }
            if dead {
                releasePending(for: s.id)
                sessions.removeAll { $0.id == s.id }
                if selectedSessionId == s.id { selectedSessionId = nil }
            }
        }
    }
}
