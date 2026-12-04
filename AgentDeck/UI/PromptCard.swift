import SwiftUI

/// Inline permission request or question, answered without leaving the widget.
struct PromptCard: View {
    @Environment(SessionStore.self) private var store
    let request: PendingRequest

    var body: some View {
        switch request.kind {
        case let .permission(tool, summary, detail):
            PermissionCard(id: request.id, tool: tool, summary: summary, detail: detail)
        case let .question(questions):
            QuestionCard(id: request.id, questions: questions)
        }
    }
}

struct PillButton: View {
    let title: String
    var style: Style = .secondary
    let action: () -> Void
    enum Style { case primary, secondary, danger }
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .foregroundStyle(foreground)
                .background(Capsule().fill(background.opacity(hover ? 1 : 0.85)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    private var foreground: Color { style == .primary ? .black : Theme.textPrimary }
    private var background: Color {
        switch style {
        case .primary: Theme.accent
        case .secondary: Color.white.opacity(0.1)
        case .danger: Theme.danger.opacity(0.75)
        }
    }
}

struct PermissionCard: View {
    @Environment(SessionStore.self) private var store
    let id: UUID
    let tool: String
    let summary: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(summary, systemImage: "lock.shield")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(4)
                    .textSelection(.enabled)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.35)))
            }
            HStack(spacing: 6) {
                PillButton(title: "Allow", style: .primary) { store.allow(id) }
                PillButton(title: "Deny", style: .danger) { store.deny(id) }
                Spacer()
                PillButton(title: "In terminal") { store.handBack(id) }
            }
        }
    }
}

struct QuestionCard: View {
    @Environment(SessionStore.self) private var store
    let id: UUID
    let questions: [Question]
    @State private var picks: [String: Set<String>] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(questions) { q in
                VStack(alignment: .leading, spacing: 5) {
                    if let h = q.header, !h.isEmpty {
                        Text(h.uppercased())
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 3).fill(Theme.warn))
                    }
                    Text(q.question)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(q.options) { opt in
                        optionRow(q, opt)
                    }
                }
            }
            HStack(spacing: 6) {
                PillButton(title: "Send", style: .primary) {
                    store.answer(id, answers: picks.mapValues { Array($0).sorted() })
                }
                .disabled(!allAnswered)
                .opacity(allAnswered ? 1 : 0.4)
                Spacer()
                PillButton(title: "Answer in terminal") { store.handBack(id) }
            }
        }
    }

    private var allAnswered: Bool { questions.allSatisfy { !(picks[$0.question] ?? []).isEmpty } }

    private func optionRow(_ q: Question, _ opt: QuestionOption) -> some View {
        let selected = picks[q.question, default: []].contains(opt.label)
        return Button {
            var set = picks[q.question, default: []]
            if q.multiSelect {
                if selected { set.remove(opt.label) } else { set.insert(opt.label) }
            } else {
                set = [opt.label]
            }
            picks[q.question] = set
        } label: {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: q.multiSelect
                      ? (selected ? "checkmark.square.fill" : "square")
                      : (selected ? "largecircle.fill.circle" : "circle"))
                    .font(.system(size: 11))
                    .foregroundStyle(selected ? Theme.accent : Theme.textTertiary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(opt.label).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.textPrimary)
                    if let d = opt.description, !d.isEmpty {
                        Text(d).font(.system(size: 10)).foregroundStyle(Theme.textSecondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(selected ? Theme.accent.opacity(0.12) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(selected ? Theme.accent.opacity(0.7) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
