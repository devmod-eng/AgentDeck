import AppKit
import SwiftUI
import Testing
@testable import AgentDeck

@MainActor
@Suite struct PreferencesTests {
    private func freshDefaults() -> UserDefaults {
        let name = "agentdeck.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func defaultsAndPersistence() {
        let d = freshDefaults()
        let p = Preferences(store: d)
        #expect(p.themeMode == .dark && p.panelWidth == 340 && p.panelOpacity == 1 && p.showAvatars)
        p.themeMode = .light
        p.accentHex = "#FF7AB6"
        p.panelWidth = 400
        let reloaded = Preferences(store: d)
        #expect(reloaded.themeMode == .light)
        #expect(reloaded.accentHex == "#FF7AB6")
        #expect(reloaded.panelWidth == 400)
        #expect(!reloaded.isDark)
    }

    @Test func resetRestoresDefaults() {
        let p = Preferences(store: freshDefaults())
        p.themeMode = .system; p.showAvatars = false; p.soundName = "Pop"; p.allSpaces = false
        p.resetToDefaults()
        #expect(p.themeMode == .dark && p.showAvatars && p.soundName == "Glass" && p.allSpaces)
    }

    @Test func systemModeFollowsAppearance() {
        let p = Preferences(store: freshDefaults())
        p.themeMode = .system
        p.systemIsDark = false
        #expect(!p.isDark)
        p.systemIsDark = true
        #expect(p.isDark)
    }

    @Test func hexRoundTrip() {
        for preset in Preferences.accentPresets {
            #expect(Color(hex: preset.hex)!.hexString == preset.hex)
        }
        #expect(Color(hex: "nope") == nil)
        #expect(Color(hex: "#C6F432")!.isLight)
        #expect(!Color(hex: "#3030A0")!.isLight)
    }

    @Test func soundsExist() {
        for s in Preferences.sounds { #expect(NSSound(named: s) != nil, "missing sound \(s)") }
    }
}
