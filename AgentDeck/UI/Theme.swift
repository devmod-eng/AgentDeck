import SwiftUI

enum Theme {
    static let panel = Color(red: 0.075, green: 0.078, blue: 0.09)
    static let card = Color(red: 0.13, green: 0.135, blue: 0.15)
    static let cardHover = Color(red: 0.16, green: 0.165, blue: 0.18)
    static let stroke = Color.white.opacity(0.07)
    static let accent = Color(red: 0.37, green: 0.92, blue: 0.83)      // mint
    static let warn = Color(red: 1.0, green: 0.72, blue: 0.30)        // amber
    static let danger = Color(red: 1.0, green: 0.38, blue: 0.40)
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.55)
    static let textTertiary = Color.white.opacity(0.35)

    static let avatarColors: [Color] = [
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
