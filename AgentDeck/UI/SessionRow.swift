import SwiftUI

struct ProgressBar: View {
    let value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.subtleFill)
                Capsule().fill(Theme.accent).frame(width: max(0, geo.size.width * value))
            }
        }
        .frame(height: 3)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

struct IconButton: View {
    let symbol: String
    let help: String
    var tint: Color = Theme.textSecondary
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hover ? Theme.textPrimary : tint)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(hover ? Theme.subtleFill : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Avatar, title, activity, and "done/total Task" progress line.
struct SessionSummary: View {
    let session: Session
    var avatarSize: CGFloat = 32

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if Preferences.shared.showAvatars {
                PixelBot(color: Theme.avatarColor(session.colorIndex), phase: session.phase, size: avatarSize)
                    .padding(.top, 2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(session.displayTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(session.activity)
                    .font(.system(size: 11))
                    .foregroundStyle(session.phase == .needsPermission || session.phase == .asking
                                     ? Theme.warn : Theme.textSecondary)
                    .lineLimit(1)
                if !session.tasks.isEmpty {
                    HStack(spacing: 4) {
                        Text("\(session.completedCount)/\(session.tasks.count)")
                            .foregroundStyle(Theme.accent)
                        if let t = session.currentTask {
                            Text(t.subject).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    ProgressBar(value: session.progress).padding(.top, 2)
                } else {
                    HStack(spacing: 4) {
                        Circle().fill(Theme.phaseColor(session.phase)).frame(width: 5, height: 5)
                        Text(phaseLabel).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
    }

    private var phaseLabel: String {
        switch session.phase {
        case .starting: "Starting"
        case .working: "Working"
        case .needsPermission: "Needs permission"
        case .asking: "Has a question"
        case .idle: "Idle"
        }
    }
}

struct SessionRow: View {
    @Environment(SessionStore.self) private var store
    let session: Session
    @State private var hover = false

    var body: some View {
        let pending = store.pendingRequest(for: session.id)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                SessionSummary(session: session)
                Spacer(minLength: 6)
                VStack(spacing: 2) {
                    IconButton(symbol: "arrow.up.forward.square", help: "Jump to this session") {
                        WindowJumper.jump(to: session)
                    }
                    IconButton(symbol: "xmark", help: "Dismiss") { store.dismiss(session.id) }
                }
            }
            if let pending { PromptCard(request: pending) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(hover && pending == nil ? Theme.cardHover : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(pending != nil ? Theme.warn.opacity(0.9) : Theme.stroke, lineWidth: pending != nil ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onHover { hover = $0 }
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.18)) { store.selectedSessionId = session.id }
        }
    }
}
