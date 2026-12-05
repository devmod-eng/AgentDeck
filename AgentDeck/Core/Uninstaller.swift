import AppKit
import ServiceManagement

/// Removes everything AgentDeck adds to the Mac: Claude Code hooks, the login item,
/// ~/.agentdeck, saved preferences, and (optionally) the app itself.
enum Uninstaller {
    struct Result {
        var settingsBackup: URL?
        var trashedApp: URL?
    }

    /// Hooks go first: if they can't be removed, nothing else is touched, so Claude Code
    /// never keeps calling a hook script that no longer exists.
    @discardableResult
    static func run(trashApp: Bool) throws -> Result {
        var result = Result()
        result.settingsBackup = try HookInstaller.uninstall()

        try? SMAppService.mainApp.unregister()
        try? FileManager.default.removeItem(at: HookInstaller.supportDir)
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
            UserDefaults.standard.synchronize()
        }

        if trashApp {
            let app = Bundle.main.bundleURL
            var trashed: NSURL?
            try FileManager.default.trashItem(at: app, resultingItemURL: &trashed)
            result.trashedApp = trashed as URL?
        }
        return result
    }

    /// Quits other running copies (used by the command-line uninstall).
    static func quitOtherInstances() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: id)
        where app.processIdentifier != me {
            app.terminate()
        }
    }

    /// `AgentDeck --uninstall`: for when the menu bar icon can't be reached.
    static func runFromCommandLine() -> Int32 {
        quitOtherInstances()
        do {
            let r = try run(trashApp: true)
            print("AgentDeck removed.")
            if let b = r.settingsBackup { print("Claude Code settings backup: \(b.path)") }
            if let t = r.trashedApp { print("App moved to Trash: \(t.path)") }
            return 0
        } catch {
            FileHandle.standardError.write(Data("Uninstall failed: \(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}
