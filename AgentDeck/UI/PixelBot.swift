import SwiftUI

/// AgentDeck's mascot: a little antenna robot drawn from a pixel grid.
/// It bobs while working and its antenna lights up when it needs you.
struct PixelBot: View {
    let color: Color
    let phase: Phase
    var size: CGFloat = 32

    private static let grid = [
        "....a....",
        "....#....",
        ".#######.",
        "##o###o##",
        ".#######.",
        ".##mmm##.",
        ".#######.",
        "..#...#..",
        "..#...#..",
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !Preferences.shared.animateAvatars || (phase != .working && !needsYou))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let animate = Preferences.shared.animateAvatars
            let bob = animate && phase == .working ? sin(t * 5) * size * 0.04 : 0
            let blinkOn = needsYou && animate ? (Int(t * 3) % 2 == 0) : true
            let warn = Theme.warn
            Canvas { ctx, sz in
                let cell = sz.width / 9
                for (y, row) in Self.grid.enumerated() {
                    for (x, ch) in row.enumerated() {
                        let fill: Color?
                        switch ch {
                        case "#": fill = color
                        case "o", "m": fill = Color.black.opacity(0.75)
                        case "a": fill = needsYou ? (blinkOn ? warn : color.opacity(0.4)) : color
                        default: fill = nil
                        }
                        guard let fill else { continue }
                        let r = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell + 0.3, height: cell + 0.3)
                        ctx.fill(Path(r), with: .color(fill))
                    }
                }
            }
            .frame(width: size, height: size)
            .offset(y: bob)
        }
        .frame(width: size, height: size)
        .opacity(phase == .idle ? 0.75 : 1)
        .accessibilityHidden(true)
    }

    private var needsYou: Bool { phase == .needsPermission || phase == .asking }
}
