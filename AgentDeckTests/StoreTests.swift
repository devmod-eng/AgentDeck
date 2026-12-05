import AppKit
import Foundation
import SwiftUI
import Testing
@testable import AgentDeck

final class FakeResponder: HookReplying, @unchecked Sendable {
    var replies: [Data?] = []
    var closeHandler: (@Sendable () -> Void)?
    func respond(_ body: Data?, status: String) { replies.append(body) }
    func onClose(_ handler: @escaping @Sendable () -> Void) { closeHandler = handler }
    var replied: Bool { !replies.isEmpty }
}

@MainActor
func send(_ store: SessionStore, _ json: String, pid: String = "") -> FakeResponder {
    let r = FakeResponder()
    store.handle(HookRequest(headers: ["x-claude-pid": pid, "x-term-program": "vscode"], body: Data(json.utf8)), responder: r)
    return r
}

@MainActor
@Suite struct StoreTests {
    @Test func nonBlockingEventsReplyImmediately() {
        let store = SessionStore()
        let r = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"a","cwd":"/x/proj","prompt":"hi"}"#)
        #expect(r.replies.count == 1 && r.replies[0] == nil)
        #expect(store.visibleSessions.count == 1)
        #expect(store.session("a")?.context.termProgram == "vscode")
    }

    @Test func permissionIsHeldUntilAllowed() throws {
        let store = SessionStore()
        let r = send(store, #"{"hook_event_name":"PermissionRequest","session_id":"a","cwd":"/x","tool_name":"Bash","tool_input":{"command":"ls"}}"#)
        #expect(!r.replied)
        #expect(store.session("a")?.phase == .needsPermission)
        let req = try #require(store.pendingRequest(for: "a"))
        store.allow(req.id)
        let body = try #require(r.replies.first ?? nil)
        #expect(JSONValue.parse(body)?["hookSpecificOutput"]?["decision"]?["behavior"]?.string == "allow")
        #expect(store.pending.isEmpty)
    }

    @Test func askUserQuestionPermissionIsNotHeldTwice() {
        let store = SessionStore()
        let r = send(store, #"{"hook_event_name":"PermissionRequest","session_id":"a","tool_name":"AskUserQuestion","tool_input":{}}"#)
        #expect(r.replied)
        #expect(store.pending.isEmpty)
    }

    @Test func questionAnsweredFromWidget() throws {
        let store = SessionStore()
        let r = send(store, #"{"hook_event_name":"PreToolUse","session_id":"a","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Which?","header":"Pick","options":[{"label":"A"},{"label":"B"}]}]}}"#)
        #expect(!r.replied)
        let req = try #require(store.pendingRequest(for: "a"))
        store.answer(req.id, answers: ["Which?": ["B"]])
        let body = try #require(r.replies.first ?? nil)
        #expect(JSONValue.parse(body)?["hookSpecificOutput"]?["updatedInput"]?["answers"]?["Which?"]?.string == "B")
    }

    @Test func handBackAndStopReleaseWithNoDecision() throws {
        let store = SessionStore()
        let r1 = send(store, #"{"hook_event_name":"PermissionRequest","session_id":"a","tool_name":"Bash","tool_input":{"command":"ls"}}"#)
        store.handBack(try #require(store.pendingRequest(for: "a")).id)
        #expect(r1.replies.count == 1 && r1.replies[0] == nil)

        let r2 = send(store, #"{"hook_event_name":"PermissionRequest","session_id":"a","tool_name":"Bash","tool_input":{"command":"ls"}}"#)
        _ = send(store, #"{"hook_event_name":"Stop","session_id":"a"}"#)
        #expect(r2.replies.count == 1 && r2.replies[0] == nil)
        #expect(store.pending.isEmpty)
    }

    @Test func dismissHidesUntilUserActsAgain() {
        let store = SessionStore()
        _ = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"a","prompt":"x"}"#)
        store.dismiss("a")
        _ = send(store, #"{"hook_event_name":"PostToolUse","session_id":"a","tool_name":"Read","tool_input":{}}"#)
        #expect(store.visibleSessions.isEmpty)
        _ = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"a","prompt":"again"}"#)
        #expect(store.visibleSessions.count == 1)
    }

    @Test func sessionEndRemoves() {
        let store = SessionStore()
        _ = send(store, #"{"hook_event_name":"SessionStart","session_id":"a","source":"startup"}"#)
        _ = send(store, #"{"hook_event_name":"SessionEnd","session_id":"a","reason":"other"}"#)
        #expect(store.sessions.isEmpty)
    }
}

/// Renders the real panel to PNG for visual review. Set TEST_RUNNER_SNAPSHOT_DIR to enable.
@MainActor
@Suite struct SnapshotTests {
    @Test func renderPanel() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        // Render with the default look, then put the user's saved settings back.
        let defaults = UserDefaults.standard
        let keys = Array(Preferences.defaults.keys) + ["soundEnabled"]
        let stored = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        let saved = keys.map { stored[$0] }
        let prefs = Preferences.shared
        prefs.resetToDefaults()
        prefs.panelOpacity = 1
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        let store = SessionStore()
        store.soundEnabled = true
        let todos = #"{"todos":[{"content":"Map the API routes","status":"completed","activeForm":"Mapping routes"},{"content":"Add token bucket","status":"completed","activeForm":"Adding token bucket"},{"content":"Write tests","status":"in_progress","activeForm":"Writing tests"},{"content":"Update docs","status":"pending","activeForm":"Updating docs"}]}"#
        _ = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"a","cwd":"/x/checkout-api","prompt":"Add rate limiting to the API"}"#)
        _ = send(store, #"{"hook_event_name":"PreToolUse","session_id":"a","tool_name":"TodoWrite","tool_input":\#(todos)}"#)
        _ = send(store, #"{"hook_event_name":"PreToolUse","session_id":"a","tool_name":"Bash","tool_use_id":"b1","tool_input":{"command":"npm test -- ratelimit","description":"Running rate limit tests"}}"#)
        _ = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"b","cwd":"/x/docs-site","prompt":"Fix the broken links in the docs"}"#)
        _ = send(store, #"{"hook_event_name":"PreToolUse","session_id":"b","tool_name":"Read","tool_use_id":"r1","tool_input":{"file_path":"/x/docs-site/guide.md"}}"#)
        _ = send(store, #"{"hook_event_name":"PermissionRequest","session_id":"b","cwd":"/x/docs-site","tool_name":"Bash","tool_input":{"command":"rm -rf .cache && npm run build"}}"#)
        _ = send(store, #"{"hook_event_name":"UserPromptSubmit","session_id":"c","cwd":"/x/mobile-app","prompt":"Set up push notifications"}"#)
        _ = send(store, #"{"hook_event_name":"PreToolUse","session_id":"c","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Which push provider should I use?","header":"Provider","options":[{"label":"APNs directly","description":"No extra service"},{"label":"Firebase","description":"Also covers Android"}]}]}}"#)
        _ = send(store, #"{"hook_event_name":"Stop","session_id":"d","cwd":"/x/landing-page"}"#)

        let appState = AppState()
        appState.hooksInstalled = true
        try render(DeckView().environment(store).environment(appState), to: "\(dir)/panel-list.png")
        store.selectedSessionId = "a"
        try render(DeckView().environment(store).environment(appState), to: "\(dir)/panel-detail.png")
        store.selectedSessionId = nil
        try renderInWindow(SettingsView().environment(store).environment(appState), to: "\(dir)/settings.png")
        // Light theme + custom accent.
        prefs.themeMode = .light
        prefs.accentHex = "#A78BFA"
        try render(DeckView().environment(store).environment(appState), to: "\(dir)/panel-light.png")
        prefs.themeMode = .dark
        prefs.accentHex = "#5EEAD4"

        let empty = SessionStore()
        appState.hooksInstalled = false
        try render(DeckView().environment(empty).environment(appState), to: "\(dir)/panel-empty.png")
    }

    /// AppKit-backed controls (Form, Picker, Slider) need a real window to draw.
    private func renderInWindow(_ view: some View, to path: String) throws {
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: min(size.height, 1400)),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        window.appearance = NSAppearance(named: .darkAqua)
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 2),
                                                pixelsHigh: Int(host.bounds.height * 2), bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    private func render(_ view: some View, to path: String) throws {
        let renderer = ImageRenderer(content: view.environment(\.snapshotMode, true).padding(28).background(LinearGradient(colors: [Color(red: 0.16, green: 0.20, blue: 0.32), Color(red: 0.30, green: 0.22, blue: 0.40)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        renderer.scale = 2
        let image = try #require(renderer.nsImage)
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
