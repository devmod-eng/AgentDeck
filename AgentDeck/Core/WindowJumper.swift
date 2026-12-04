import AppKit

/// Brings a session's host window to the front.
/// - Terminal / iTerm2: selects the exact tab by tty (AppleScript).
/// - VS Code / Cursor / Windsurf: focuses the window for the session's folder.
/// - Anything else: activates the host app.
enum WindowJumper {
    static let editorBundleIds: Set<String> = [
        "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.todesktop.230313mzl4w4u92",
        "com.exafunction.windsurf", "com.vscodium",
    ]

    @MainActor
    static func jump(to session: Session) {
        let ctx = session.context
        var bundleId = ctx.bundleId
        if bundleId == nil {
            switch ctx.termProgram {
            case "vscode": bundleId = "com.microsoft.VSCode"
            case "Apple_Terminal": bundleId = "com.apple.Terminal"
            case "iTerm.app": bundleId = "com.googlecode.iterm2"
            default: break
            }
        }
        guard let bundleId else { return }

        if bundleId == "com.apple.Terminal", let tty = ctx.tty {
            runAppleScript("""
            tell application "Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is "/dev/\(tty)" then
                            set selected tab of w to t
                            set index of w to 1
                        end if
                    end repeat
                end repeat
                activate
            end tell
            """)
        } else if bundleId == "com.googlecode.iterm2", let tty = ctx.tty {
            runAppleScript("""
            tell application "iTerm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is "/dev/\(tty)" then
                                select w
                                tell t to select
                                tell s to select
                            end if
                        end repeat
                    end repeat
                end repeat
                activate
            end tell
            """)
        } else if editorBundleIds.contains(bundleId) || ctx.termProgram == "vscode", !session.cwd.isEmpty {
            // Opening an already-open folder focuses its existing window.
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-b", bundleId, session.cwd]
            try? p.run()
        } else {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first?.activate()
        }
    }

    private static func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error { NSLog("AgentDeck: AppleScript error \(error)") }
        }
    }
}
