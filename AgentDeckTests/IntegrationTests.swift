import Foundation
import Testing
@testable import AgentDeck

@Suite struct ServerRoundTripTests {
    /// Real HookServer on a spare port: held request answered with the allow JSON.
    @Test func allowReplyReachesClient() async throws {
        let port: UInt16 = 47899
        let server = HookServer(port: port, token: "t0k") { _, responder in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                responder.respond(HookReply.allowPermission())
            }
        }
        try server.start()
        defer { server.stop() }
        try await Task.sleep(for: .milliseconds(200))

        var req = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/hook")!)
        req.httpMethod = "POST"
        req.setValue("t0k", forHTTPHeaderField: "X-AgentDeck-Token")
        req.httpBody = Data(#"{"hook_event_name":"PermissionRequest"}"#.utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        #expect((resp as? HTTPURLResponse)?.statusCode == 200)
        #expect(data == HookReply.allowPermission())

        var bad = req
        bad.setValue("wrong", forHTTPHeaderField: "X-AgentDeck-Token")
        let (_, badResp) = try await URLSession.shared.data(for: bad)
        #expect((badResp as? HTTPURLResponse)?.statusCode == 401)
    }
}

@Suite struct RealSettingsDryRun {
    /// Read-only: merge + remove on the user's real settings must round-trip.
    /// Enable with TEST_RUNNER_REAL_SETTINGS=/path/to/settings.json
    @Test func mergeThenRemoveRoundTrips() throws {
        guard let path = ProcessInfo.processInfo.environment["REAL_SETTINGS"] else { return }
        let original = try HookInstaller.parseSettings(Data(contentsOf: URL(fileURLWithPath: path)), path: path)
        let merged = HookInstaller.merged(original, command: HookInstaller.command)
        #expect(HookInstaller.isInstalled(in: merged))
        let back = HookInstaller.removed(merged)
        #expect(NSDictionary(dictionary: back).isEqual(to: original))
        #expect(Set(merged.keys) == Set(original.keys).union(["hooks"]))
    }
}
