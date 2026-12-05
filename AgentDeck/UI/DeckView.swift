import SwiftUI

struct DeckView: View {
    @Environment(SessionStore.self) private var store
    @Environment(AppState.self) private var app
    private var prefs: Preferences { .shared }
    @Environment(\.snapshotMode) private var snapshotMode

    var body: some View {
        VStack(spacing: 0) {
            header
            if !app.collapsed {
                Divider().overlay(Theme.stroke)
                content
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .frame(width: prefs.panelWidth)
        .background(
            ZStack {
                if prefs.panelOpacity < 1 && !snapshotMode { VisualEffectBackground(dark: prefs.isDark) }
                Theme.panel.opacity(prefs.panelOpacity)
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.stroke))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .environment(\.colorScheme, Theme.colorScheme)
    }

    private var header: some View {
        HStack(spacing: 6) {
            if let sid = store.selectedSessionId, store.session(sid) != nil, !app.collapsed {
                IconButton(symbol: "chevron.left", help: "Back") {
                    withAnimation(.easeInOut(duration: 0.18)) { store.selectedSessionId = nil }
                }
            } else {
                Circle()
                    .fill(store.pending.isEmpty ? Theme.accent : Theme.warn)
                    .frame(width: 7, height: 7)
                    .padding(.leading, 6)
            }
            Text("AgentDeck")
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("\(store.visibleSessions.count)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
            if !store.pending.isEmpty {
                Text("\(store.pending.count) waiting")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Theme.warn))
            }
            Spacer()
            IconButton(symbol: store.soundEnabled ? "speaker.wave.2" : "speaker.slash",
                       help: store.soundEnabled ? "Mute alerts" : "Unmute alerts") {
                store.soundEnabled.toggle()
                if store.soundEnabled { prefs.playAlert() }
            }
            IconButton(symbol: app.collapsed ? "chevron.down" : "chevron.up",
                       help: app.collapsed ? "Expand" : "Collapse") {
                withAnimation(.easeInOut(duration: 0.18)) { app.collapsed.toggle() }
            }
            IconButton(symbol: "xmark", help: "Hide (reopen from the menu bar)") { app.hidePanel() }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
    }

    @ViewBuilder private var content: some View {
        if let sid = store.selectedSessionId, let session = store.session(sid) {
            SessionDetailView(session: session)
        } else if store.visibleSessions.isEmpty {
            EmptyStateView()
        } else {
            CappedScroll {
                VStack(spacing: 6) {
                    ForEach(store.visibleSessions) { s in SessionRow(session: s) }
                }
            }
        }
    }
}

struct EmptyStateView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack(spacing: 10) {
            PixelBot(color: Theme.accent, phase: .idle, size: 36)
            if app.hooksInstalled {
                Text("No agents running")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                Text("Start a Claude Code session and it will show up here.")
                    .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            } else {
                Text("Connect Claude Code")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                Text("AgentDeck adds a small hook to ~/.claude/settings.json (it makes a backup first). Sessions you start afterwards appear here.")
                    .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PillButton(title: "Install hooks", style: .primary) { app.installHooks() }
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
    }
}

/// Behind-window blur, so a semi-transparent panel stays readable.
struct VisualEffectBackground: NSViewRepresentable {
    let dark: Bool
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = .hudWindow
        v.appearance = NSAppearance(named: dark ? .vibrantDark : .vibrantLight)
    }
}
