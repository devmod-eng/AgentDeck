import SwiftUI

/// Colors for the current theme and accent, read from `Preferences` (observed, so views update live).
@MainActor
enum Theme {
    private static var p: Preferences { .shared }
    private static var dark: Bool { p.isDark }

    static var panel: Color { dark ? Color(red: 0.075, green: 0.078, blue: 0.09) : Color(red: 0.965, green: 0.965, blue: 0.97) }
    static var card: Color { dark ? Color(red: 0.13, green: 0.135, blue: 0.15) : .white }
    static var cardHover: Color { dark ? Color(red: 0.16, green: 0.165, blue: 0.18) : Color(red: 0.93, green: 0.93, blue: 0.94) }
    static var stroke: Color { dark ? Color.white.opacity(0.07) : Color.black.opacity(0.08) }
    static var accent: Color { p.accent }
    /// Text/icons drawn on top of the accent color.
    static var onAccent: Color { p.accent.isLight ? .black : .white }
    static var warn: Color { dark ? Color(red: 1.0, green: 0.72, blue: 0.30) : Color(red: 0.85, green: 0.50, blue: 0.0) }
    static var danger: Color { Color(red: 1.0, green: 0.38, blue: 0.40) }
    static var textPrimary: Color { dark ? Color.white.opacity(0.94) : Color.black.opacity(0.88) }
    static var textSecondary: Color { dark ? Color.white.opacity(0.55) : Color.black.opacity(0.55) }
    static var textTertiary: Color { dark ? Color.white.opacity(0.35) : Color.black.opacity(0.35) }
    static var subtleFill: Color { dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06) }
    static var codeBackground: Color { dark ? Color.black.opacity(0.4) : Color.black.opacity(0.05) }
    static var colorScheme: ColorScheme { dark ? .dark : .light }

    nonisolated static let avatarColors: [Color] = [
        Color(red: 0.36, green: 0.55, blue: 1.0),
        Color(red: 1.0, green: 0.45, blue: 0.62),
        Color(red: 1.0, green: 0.62, blue: 0.25),
        Color(red: 0.62, green: 0.45, blue: 1.0),
        Color(red: 0.30, green: 0.82, blue: 0.55),
        Color(red: 0.98, green: 0.82, blue: 0.25),
        Color(red: 0.25, green: 0.80, blue: 0.92),
        Color(red: 0.95, green: 0.40, blue: 0.30),
    ]

    static func avatarColor(_ index: Int) -> Color { avatarColors[index % avatarColors.count] }

    static func phaseColor(_ p: Phase) -> Color {
        switch p {
        case .needsPermission, .asking: warn
        case .working: accent
        case .idle, .starting: textTertiary
        }
    }
}

private struct SnapshotModeKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// ImageRenderer can't draw ScrollView contents; snapshot tests turn scrolling off.
    var snapshotMode: Bool {
        get { self[SnapshotModeKey.self] }
        set { self[SnapshotModeKey.self] = newValue }
    }
}

/// A vertical ScrollView capped at `maxHeight` that hugs its content when shorter.
struct CappedScroll<Content: View>: View {
    @Environment(\.snapshotMode) private var snapshotMode
    var maxHeight: CGFloat = 560
    @ViewBuilder let content: () -> Content

    var body: some View {
        if snapshotMode {
            content()
        } else {
            ScrollView { content() }
                .scrollIndicators(.never)
                .frame(maxHeight: maxHeight)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Small spinning arc (pure SwiftUI, so it also renders in snapshots).
struct Spinner: View {
    var size: CGFloat = 10
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let angle = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360
            Circle()
                .trim(from: 0.15, to: 0.85)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
    }
}

extension Color {
    /// Perceived brightness check, to pick readable text on top of a color.
    var isLight: Bool {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return true }
        return (0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent) > 0.6
    }
}
