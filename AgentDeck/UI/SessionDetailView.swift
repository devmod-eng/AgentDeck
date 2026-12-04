import SwiftUI

/// Step-by-step view of one session: tasks, recent tool steps, last terminal command.
struct SessionDetailView: View {
    @Environment(SessionStore.self) private var store
    let session: Session

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    SessionSummary(session: session, avatarSize: 38)
                    Spacer(minLength: 6)
                    IconButton(symbol: "arrow.up.forward.square", help: "Jump to this session") {
                        WindowJumper.jump(to: session)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))

                if let pending = store.pendingRequest(for: session.id) {
                    PromptCard(request: pending)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.warn.opacity(0.9), lineWidth: 1.5))
                }

                if !session.tasks.isEmpty {
                    section("Tasks") {
                        ForEach(session.tasks) { t in taskRow(t) }
                    }
                }

                if !session.steps.isEmpty {
                    section("Recent steps") {
                        ForEach(session.steps.suffix(8).reversed()) { step in stepRow(step) }
                    }
                }

                if let cmd = session.lastCommand {
                    section("Terminal") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("$ \(cmd)")
                                .foregroundStyle(Theme.accent)
                                .lineLimit(3)
                            if let out = session.lastCommandOutput, !out.isEmpty {
                                Text(out).foregroundStyle(Theme.textSecondary).lineLimit(6)
                            }
                        }
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.4)))
                    }
                }

                Text(session.cwd)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 4)
            }
        }
        .scrollIndicators(.never)
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 4, content: content)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
        }
    }

    private func taskRow(_ t: AgentTask) -> some View {
        HStack(spacing: 7) {
            Group {
                switch t.status {
                case .completed: Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                case .inProgress: ProgressView().controlSize(.mini).tint(Theme.accent)
                case .pending: Image(systemName: "circle").foregroundStyle(Theme.textTertiary)
                }
            }
            .font(.system(size: 11))
            .frame(width: 14, height: 14)
            Text(t.status == .inProgress ? (t.activeForm ?? t.subject) : t.subject)
                .font(.system(size: 11, weight: t.status == .inProgress ? .semibold : .regular))
                .foregroundStyle(t.status == .completed ? Theme.textTertiary : Theme.textPrimary)
                .strikethrough(t.status == .completed, color: Theme.textTertiary)
                .lineLimit(2)
        }
    }

    private func stepRow(_ step: Step) -> some View {
        HStack(spacing: 7) {
            Image(systemName: step.icon)
                .font(.system(size: 10))
                .foregroundStyle(step.state == .failed ? Theme.danger : Theme.textSecondary)
                .frame(width: 14)
            Text(step.text)
                .font(.system(size: 11))
                .foregroundStyle(step.state == .running ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if step.state == .running {
                ProgressView().controlSize(.mini).tint(Theme.accent)
            } else if step.state == .failed {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 9)).foregroundStyle(Theme.danger)
            }
        }
    }
}
