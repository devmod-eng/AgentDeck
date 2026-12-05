import SwiftUI

struct SettingsView: View {
    @Environment(SessionStore.self) private var store
    @Environment(AppState.self) private var app
    @Bindable private var prefs = Preferences.shared
    @State private var launchAtLogin = Preferences.shared.launchAtLogin
    @State private var loginError: String?

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                PanelPreview()
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }

            Section("Appearance") {
                Picker("Theme", selection: $prefs.themeMode) {
                    ForEach(ThemeMode.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)

                LabeledContent("Accent color") {
                    HStack(spacing: 6) {
                        ForEach(Preferences.accentPresets, id: \.hex) { preset in
                            AccentSwatch(hex: preset.hex, name: preset.name,
                                         selected: prefs.accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame) {
                                prefs.accentHex = preset.hex
                            }
                        }
                        ColorPicker("Custom", selection: $prefs.accent, supportsOpacity: false)
                            .labelsHidden()
                            .help("Custom color")
                    }
                }

                LabeledContent("Panel opacity") {
                    HStack {
                        Slider(value: $prefs.panelOpacity, in: 0.55...1)
                        Text("\(Int(prefs.panelOpacity * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
                    }
                }
                LabeledContent("Panel width") {
                    HStack {
                        Slider(value: $prefs.panelWidth, in: 300...460, step: 10)
                        Text("\(Int(prefs.panelWidth)) pt").monospacedDigit().frame(width: 50, alignment: .trailing)
                    }
                }
                Toggle("Show robot avatars", isOn: $prefs.showAvatars)
                Toggle("Animate robots", isOn: $prefs.animateAvatars)
                    .disabled(!prefs.showAvatars)
            }

            Section("Alerts") {
                Toggle("Play a sound when an agent needs you", isOn: $store.soundEnabled)
                LabeledContent("Sound") {
                    HStack {
                        Picker("Sound", selection: $prefs.soundName) {
                            ForEach(Preferences.sounds, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 160)
                        Button("Play") { prefs.playAlert() }
                    }
                }
                .disabled(!store.soundEnabled)
                .onChange(of: prefs.soundName) { prefs.playAlert() }
                Toggle("Bring the panel forward when an agent needs you", isOn: $prefs.bringForward)
            }

            Section {
                Picker("Hand unanswered prompts back to the terminal after", selection: $store.handBackAfter) {
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                    Text("2 minutes").tag(120.0)
                    Text("5 minutes").tag(300.0)
                    Text("9 minutes").tag(540.0)
                }
                Toggle("Show on all Spaces and over full-screen apps", isOn: $prefs.allSpaces)
                Toggle("Launch AgentDeck at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { try prefs.setLaunchAtLogin(on) } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = prefs.launchAtLogin
                        }
                    }
            } header: {
                Text("Behavior")
            } footer: {
                if let loginError { Text(loginError).foregroundStyle(.red) }
            }

            Section {
                LabeledContent("Hooks") {
                    HStack {
                        Circle().fill(app.hooksInstalled ? Color.green : Color.orange).frame(width: 8, height: 8)
                        Text(app.hooksInstalled ? "Installed" : "Not installed")
                        Spacer()
                        if app.hooksInstalled {
                            Button("Remove…") { app.uninstallHooks() }
                        } else {
                            Button("Install…") { app.installHooks() }
                        }
                    }
                }
            } header: {
                Text("Claude Code")
            } footer: {
                Text("Hooks live in ~/.claude/settings.json. A backup is saved next to it whenever AgentDeck changes it.")
            }

            Section {
                HStack {
                    Button("Uninstall AgentDeck…", role: .destructive) { app.uninstallApp() }
                    Spacer()
                    Button("Reset to Defaults") {
                        prefs.resetToDefaults()
                        store.soundEnabled = true
                        store.handBackAfter = 120
                    }
                }
                .listRowBackground(Color.clear)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .frame(minHeight: 560)
        .onAppear { app.hooksInstalled = HookInstaller.isInstalled() }
    }
}

struct AccentSwatch: View {
    let hex: String
    let name: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex) ?? .gray)
                .frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(Color.primary.opacity(selected ? 0.9 : 0), lineWidth: 2).padding(-3))
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A sample session card drawn with the current theme settings.
struct PanelPreview: View {
    private var prefs: Preferences { .shared }

    private var sample: Session {
        var s = Session(id: "preview", cwd: "/demo/checkout-api", startedAt: .now, lastEventAt: .now, colorIndex: 0)
        s.firstPrompt = "Add rate limiting"
        s.phase = .working
        s.activity = "Running tests"
        s.tasks = [
            AgentTask(id: "1", subject: "Add token bucket", status: .completed),
            AgentTask(id: "2", subject: "Write tests", activeForm: "Writing tests", status: .inProgress),
            AgentTask(id: "3", subject: "Update docs", status: .pending),
        ]
        return s
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Circle().fill(Theme.accent).frame(width: 7, height: 7)
                Text("AgentDeck").font(.system(size: 12.5, weight: .bold)).foregroundStyle(Theme.textPrimary)
                Text("1").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.textTertiary)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            Divider().overlay(Theme.stroke)
            HStack(alignment: .top) {
                SessionSummary(session: sample)
                Spacer()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.stroke))
            .padding(8)
        }
        .frame(width: min(prefs.panelWidth, 420))
        .background(Theme.panel.opacity(prefs.panelOpacity))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.stroke))
        .environment(\.colorScheme, Theme.colorScheme)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Preview of the panel with the current settings")
    }
}
