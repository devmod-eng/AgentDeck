import Foundation
import Security

/// Files under ~/.agentdeck and the Claude Code settings merge.
enum HookInstaller {
    static let defaultPort: UInt16 = 47823
    static let marker = "agentdeck-hook.sh"

    static var supportDir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".agentdeck") }
    static var hookScript: URL { supportDir.appendingPathComponent(marker) }
    static var settingsFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    /// (event, matcher, timeout seconds). Blocking events get a long timeout; the app
    /// hands prompts back to the terminal well before it.
    static let events: [(String, String?, Int)] = [
        ("SessionStart", nil, 10),
        ("SessionEnd", nil, 5),
        ("UserPromptSubmit", nil, 10),
        ("PreToolUse", "*", 600),
        ("PostToolUse", "*", 10),
        ("PostToolUseFailure", "*", 10),
        ("PermissionRequest", "*", 600),
        ("Notification", nil, 10),
        ("Stop", nil, 10),
        ("TaskCreated", nil, 10),
        ("TaskCompleted", nil, 10),
    ]

    // MARK: Support files (safe to run every launch)

    /// Ensures the hook script, port and token exist. Returns the token.
    @discardableResult
    static func prepareSupportFiles(port: UInt16 = defaultPort) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(at: supportDir, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        let tokenURL = supportDir.appendingPathComponent("token")
        var token = (try? String(contentsOf: tokenURL, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if token.count < 32 {
            var bytes = [UInt8](repeating: 0, count: 24)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            token = bytes.map { String(format: "%02x", $0) }.joined()
            try token.write(to: tokenURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokenURL.path)
        }
        try String(port).write(to: supportDir.appendingPathComponent("port"), atomically: true, encoding: .utf8)
        if let bundled = Bundle.main.url(forResource: "agentdeck-hook", withExtension: "sh") {
            let data = try Data(contentsOf: bundled)
            if (try? Data(contentsOf: hookScript)) != data { try data.write(to: hookScript, options: .atomic) }
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookScript.path)
        }
        return token
    }

    // MARK: settings.json

    static var command: String { "\"\(hookScript.path)\"" }

    static func isInstalled() -> Bool {
        guard let settings = readSettings() else { return false }
        return isInstalled(in: settings)
    }

    static func install() throws -> URL? {
        let current = readSettings() ?? [:]
        let backup = try backupSettings()
        try writeSettings(merged(current, command: command))
        return backup
    }

    static func uninstall() throws -> URL? {
        guard let current = readSettings() else { return nil }
        let backup = try backupSettings()
        try writeSettings(removed(current))
        return backup
    }

    // Pure helpers (tested).

    static func isInstalled(in settings: [String: Any]) -> Bool {
        guard let hooks = settings["hooks"] as? [String: Any] else { return false }
        return events.allSatisfy { ev in
            (hooks[ev.0] as? [[String: Any]] ?? []).contains(where: isOurs)
        }
    }

    static func merged(_ settings: [String: Any], command: String) -> [String: Any] {
        var out = removed(settings)
        var hooks = out["hooks"] as? [String: Any] ?? [:]
        for (event, matcher, timeout) in events {
            var groups = hooks[event] as? [[String: Any]] ?? []
            var group: [String: Any] = ["hooks": [["type": "command", "command": command, "timeout": timeout]]]
            if let matcher { group["matcher"] = matcher }
            groups.append(group)
            hooks[event] = groups
        }
        out["hooks"] = hooks
        return out
    }

    static func removed(_ settings: [String: Any]) -> [String: Any] {
        var out = settings
        guard var hooks = out["hooks"] as? [String: Any] else { return out }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept = groups.filter { !isOurs($0) }
            if kept.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = kept }
        }
        if hooks.isEmpty { out.removeValue(forKey: "hooks") } else { out["hooks"] = hooks }
        return out
    }

    private static func isOurs(_ group: [String: Any]) -> Bool {
        (group["hooks"] as? [[String: Any]] ?? []).contains {
            ($0["command"] as? String)?.contains(marker) == true
        }
    }

    private static func readSettings() -> [String: Any]? {
        guard let data = try? Data(contentsOf: settingsFile) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func writeSettings(_ settings: [String: Any]) throws {
        try FileManager.default.createDirectory(at: settingsFile.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: settings,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: settingsFile, options: .atomic)
    }

    private static func backupSettings() throws -> URL? {
        guard FileManager.default.fileExists(atPath: settingsFile.path) else { return nil }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dest = settingsFile.deletingLastPathComponent().appendingPathComponent("settings.json.agentdeck-backup-\(stamp)")
        try FileManager.default.copyItem(at: settingsFile, to: dest)
        return dest
    }
}
