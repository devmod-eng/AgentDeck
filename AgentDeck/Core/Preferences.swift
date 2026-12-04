import AppKit
import Observation
import ServiceManagement
import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable, Sendable {
    case dark, light, system
    var id: String { rawValue }
    var label: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .system: "Match system"
        }
    }
}

/// User-tunable appearance and behavior, persisted in UserDefaults.
/// Views read it through `Theme`, so changes apply live.
@MainActor
@Observable
final class Preferences {
    static let shared = Preferences()

    static let accentPresets: [(name: String, hex: String)] = [
        ("Mint", "#5EEAD4"), ("Lime", "#C6F432"), ("Sky", "#5AA9FF"), ("Violet", "#A78BFA"),
        ("Pink", "#FF7AB6"), ("Orange", "#FF9F45"), ("Gold", "#FACC15"), ("Red", "#FF5C5C"),
    ]
    static let sounds = ["Glass", "Ping", "Pop", "Tink", "Purr", "Hero", "Submarine", "Funk", "Bottle", "Morse"]

    static let defaults: [String: Any] = [
        "themeMode": ThemeMode.dark.rawValue,
        "accentHex": "#5EEAD4",
        "panelOpacity": 1.0,
        "panelWidth": 340.0,
        "showAvatars": true,
        "animateAvatars": true,
        "soundName": "Glass",
        "bringForward": true,
        "allSpaces": true,
    ]

    @ObservationIgnored private let store: UserDefaults

    var themeMode: ThemeMode { didSet { store.set(themeMode.rawValue, forKey: "themeMode") } }
    var accentHex: String { didSet { store.set(accentHex, forKey: "accentHex") } }
    var panelOpacity: Double { didSet { store.set(panelOpacity, forKey: "panelOpacity") } }
    var panelWidth: Double { didSet { store.set(panelWidth, forKey: "panelWidth") } }
    var showAvatars: Bool { didSet { store.set(showAvatars, forKey: "showAvatars") } }
    var animateAvatars: Bool { didSet { store.set(animateAvatars, forKey: "animateAvatars") } }
    var soundName: String { didSet { store.set(soundName, forKey: "soundName") } }
    var bringForward: Bool { didSet { store.set(bringForward, forKey: "bringForward") } }
    var allSpaces: Bool { didSet { store.set(allSpaces, forKey: "allSpaces") } }

    /// Tracks the macOS appearance for `.system` mode.
    var systemIsDark: Bool = true

    init(store: UserDefaults = .standard) {
        self.store = store
        store.register(defaults: Self.defaults)
        themeMode = ThemeMode(rawValue: store.string(forKey: "themeMode") ?? "") ?? .dark
        accentHex = store.string(forKey: "accentHex") ?? "#5EEAD4"
        panelOpacity = store.double(forKey: "panelOpacity")
        panelWidth = store.double(forKey: "panelWidth")
        showAvatars = store.bool(forKey: "showAvatars")
        animateAvatars = store.bool(forKey: "animateAvatars")
        soundName = store.string(forKey: "soundName") ?? "Glass"
        bringForward = store.bool(forKey: "bringForward")
        allSpaces = store.bool(forKey: "allSpaces")
    }

    var isDark: Bool {
        switch themeMode {
        case .dark: true
        case .light: false
        case .system: systemIsDark
        }
    }

    var accent: Color {
        get { Color(hex: accentHex) ?? Color(red: 0.37, green: 0.92, blue: 0.83) }
        set { accentHex = newValue.hexString }
    }

    func playAlert() { NSSound(named: soundName)?.play() }

    func resetToDefaults() {
        for key in Self.defaults.keys { store.removeObject(forKey: key) }
        themeMode = .dark
        accentHex = "#5EEAD4"
        panelOpacity = 1.0
        panelWidth = 340
        showAvatars = true
        animateAvatars = true
        soundName = "Glass"
        bringForward = true
        allSpaces = true
    }

    // MARK: Launch at login (not stored here: the system is the source of truth)

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchAtLogin(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#5EEAD4" }
        let r = Int((c.redComponent * 255).rounded()), g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
    }
}
