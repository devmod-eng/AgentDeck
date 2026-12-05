import AppKit
import SwiftUI

@main
enum AgentDeckMain {
    static func main() {
        if CommandLine.arguments.contains("--uninstall") {
            exit(Uninstaller.runFromCommandLine())
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)   // menu bar app, no Dock icon
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
@Observable
final class AppState {
    var collapsed = false
    var hooksInstalled = HookInstaller.isInstalled()
    @ObservationIgnored weak var panel: FloatingPanel?

    func hidePanel() { panel?.orderOut(nil) }
    func showPanel() { panel?.orderFrontRegardless() }
    func togglePanel() { (panel?.isVisible ?? false) ? hidePanel() : showPanel() }

    func installHooks() {
        do {
            let backup = try HookInstaller.install()
            hooksInstalled = HookInstaller.isInstalled()
            notify("Hooks installed",
                   "Claude Code sessions you start or resume from now on will appear in AgentDeck."
                   + (backup.map { "\n\nBackup: \($0.path)" } ?? ""))
        } catch {
            notify("Couldn't install hooks", error.localizedDescription, style: .warning)
        }
    }

    func uninstallHooks() {
        do {
            let backup = try HookInstaller.uninstall()
            hooksInstalled = HookInstaller.isInstalled()
            notify("Hooks removed", "AgentDeck no longer receives Claude Code events."
                   + (backup.map { "\n\nBackup: \($0.path)" } ?? ""))
        } catch {
            notify("Couldn't remove hooks", error.localizedDescription, style: .warning)
        }
    }

    func uninstallApp() {
        let confirm = NSAlert()
        confirm.messageText = "Uninstall AgentDeck?"
        confirm.informativeText = "This removes the Claude Code hooks (a backup of settings.json is kept), "
            + "the login item, ~/.agentdeck and your AgentDeck settings, then moves AgentDeck to the Trash and quits."
        confirm.alertStyle = .warning
        confirm.addButton(withTitle: "Uninstall")
        confirm.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        do {
            try Uninstaller.run(trashApp: true)
            NSApp.terminate(nil)
        } catch {
            hooksInstalled = HookInstaller.isInstalled()
            notify("Couldn't uninstall", error.localizedDescription, style: .warning)
        }
    }

    private func notify(_ title: String, _ text: String, style: NSAlert.Style = .informational) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = style
        NSApp.activate()
        alert.runModal()
    }
}

/// Borderless, always-on-top panel that doesn't steal focus from your editor.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = SessionStore()
    let appState = AppState()
    private var server: HookServer?
    private var panel: FloatingPanel!
    private var statusItem: NSStatusItem!
    private var anchorTop: CGFloat = 0
    private var anchorRight: CGFloat = 0
    private var adjusting = false
    private var settingsWindow: NSWindow?
    private var appearanceObservation: NSKeyValueObservation?
    private let prefs = Preferences.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        startServer()
        buildPanel()
        buildStatusItem()
        observeSystemAppearance()
        applyPanelPreferences()
        store.onAttentionNeeded = { [weak self] in
            guard let self, self.prefs.bringForward else { return }
            self.appState.collapsed = false
            self.appState.showPanel()
        }
    }

    private func startServer() {
        do {
            let token = try HookInstaller.prepareSupportFiles()
            let store = self.store
            let server = HookServer(port: HookInstaller.defaultPort, token: token) { request, responder in
                Task { @MainActor in store.handle(request, responder: responder) }
            }
            try server.start()
            self.server = server
        } catch {
            let alert = NSAlert()
            alert.messageText = "AgentDeck couldn't start"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func buildPanel() {
        let panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 200),
                                  styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                                  backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false   // drawn by SwiftUI
        panel.hidesOnDeactivate = false

        let root = DeckView().environment(store).environment(appState)
        let host = NSHostingController(rootView: root)
        host.sizingOptions = [.preferredContentSize]
        host.view.wantsLayer = true
        host.view.layer?.backgroundColor = .clear
        panel.contentViewController = host

        // Top-right corner, below the menu bar.
        if let screen = NSScreen.main?.visibleFrame {
            // Size to the SwiftUI content first; the panel is 0×0 until its first layout.
            let fitting = host.view.fittingSize
            let size = NSSize(width: max(fitting.width, 340), height: max(fitting.height, 40))
            panel.setContentSize(size)
            panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 16, y: screen.maxY - size.height - 12))
        }
        anchorTop = panel.frame.maxY
        anchorRight = panel.frame.maxX

        let nc = NotificationCenter.default
        nc.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.adjusting else { return }
                self.anchorTop = self.panel.frame.maxY
                self.anchorRight = self.panel.frame.maxX
            }
        }
        // Grow/shrink downward from the top edge as content changes.
        nc.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.adjusting = true
                // Keep the top-right corner fixed (content height and the width setting both change).
                self.panel.setFrameOrigin(NSPoint(x: self.anchorRight - self.panel.frame.width,
                                                  y: self.anchorTop - self.panel.frame.height))
                self.adjusting = false
            }
        }

        self.panel = panel
        appState.panel = panel
        panel.orderFrontRegardless()
    }

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.stack.badge.person.crop",
                                           accessibilityDescription: "AgentDeck")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        appState.hooksInstalled = HookInstaller.isInstalled()
        menu.addItem(item(panel.isVisible ? "Hide AgentDeck" : "Show AgentDeck", #selector(togglePanel), "d"))
        menu.addItem(item("Settings…", #selector(openSettings), ","))
        menu.addItem(.separator())
        let status = NSMenuItem(title: appState.hooksInstalled ? "Claude Code hooks: installed" : "Claude Code hooks: not installed",
                                action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if appState.hooksInstalled {
            menu.addItem(item("Remove Claude Code hooks…", #selector(uninstallHooks)))
        } else {
            menu.addItem(item("Install Claude Code hooks…", #selector(installHooks)))
        }
        let handBack = NSMenu()
        for secs in [30, 60, 120, 300, 540] {
            let mi = item(secs < 60 ? "\(secs) seconds" : "\(secs / 60) min", #selector(setHandBack(_:)))
            mi.tag = secs
            mi.state = Int(store.handBackAfter) == secs ? .on : .off
            handBack.addItem(mi)
        }
        let hb = NSMenuItem(title: "Hand prompts back to terminal after", action: nil, keyEquivalent: "")
        hb.submenu = handBack
        menu.addItem(hb)
        menu.addItem(.separator())
        menu.addItem(item("Uninstall AgentDeck…", #selector(uninstallApp)))
        menu.addItem(item("Quit AgentDeck", #selector(quit), "q"))
    }

    private func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: action, keyEquivalent: key)
        mi.target = self
        return mi
    }

    @objc private func togglePanel() { appState.togglePanel() }
    @objc private func installHooks() { appState.installHooks() }
    @objc private func uninstallHooks() { appState.uninstallHooks() }
    @objc private func setHandBack(_ sender: NSMenuItem) { store.handBackAfter = TimeInterval(sender.tag) }
    @objc private func uninstallApp() { appState.uninstallApp() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView().environment(store).environment(appState))
            let window = NSWindow(contentViewController: host)
            window.title = "AgentDeck Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setFrameAutosaveName("AgentDeckSettings")
            if !window.setFrameUsingName("AgentDeckSettings") { window.center() }
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Preferences

    /// Re-applies window-level settings whenever they change (Observation-driven).
    private func applyPanelPreferences() {
        withObservationTracking {
            panel.collectionBehavior = prefs.allSpaces
                ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                : []   // stays on the Space it's on
        } onChange: { [weak self] in
            Task { @MainActor in self?.applyPanelPreferences() }
        }
    }

    private func observeSystemAppearance() {
        let update: @MainActor () -> Void = { [weak self] in
            self?.prefs.systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        update()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { _, _ in
            Task { @MainActor in update() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Release every held prompt so Claude Code falls back to its own UI immediately.
        for req in store.pending { store.handBack(req.id) }
        server?.stop()
    }
}
