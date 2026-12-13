import AppIntents
import SwiftUI
import ThreadbearKit
import WidgetKit

/// The pieces the widgets and the activity share.

/// An ask's answers in a row: a tap answers, once the phone is unlocked.
struct AnswerRow: View {
    var ask: QueueGlance.Ask
    var compact = false

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ask.answers) { answer in
                Button(intent: QueueAnswerIntent(threadId: ask.threadId, askId: ask.askId, key: answer.id)) {
                    Text(answer.label)
                        .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(compact ? .small : .regular)
                .tint(tint(answer.tone))
            }
        }
    }

    /// Colour only on the one that moves things along and the one that stops it.
    private func tint(_ tone: QueueGlance.Tone) -> Color {
        switch tone {
        case .go: .blue
        case .stop: .red.opacity(0.85)
        case .plain: .gray.opacity(0.55)
        }
    }
}

/// The ask in front: whose it is, what it asks, and the command if it has one.
/// What it asks and the command can hold anything an agent wrote (a path, a
/// token in a command line), so they're marked private: the system blanks
/// them while the phone is locked and shows them once it knows it's him,
/// as it does a notification's preview. The thread's title stays, as it
/// does in a notification.
struct AskLines: View {
    var ask: QueueGlance.Ask
    var promptLines = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ask.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                if !ask.place.isEmpty {
                    Text(ask.place).font(.caption).foregroundStyle(.secondary).lineLimit(1).layoutPriority(-1)
                }
            }
            if !ask.prompt.isEmpty {
                Text(ask.prompt).font(.footnote).foregroundStyle(.secondary).lineLimit(promptLines).privacySensitive()
            }
            if let code = ask.code {
                Text(code).font(.system(.caption, design: .monospaced)).lineLimit(1).truncationMode(.middle).privacySensitive()
            }
            if ask.answers.isEmpty {
                Label(ask.says, systemImage: "iphone").font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How much is waiting, and under it what's for the laptop and working.
struct CountLines: View {
    var glance: QueueGlance

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(glance.headline, systemImage: glance.waiting == 0 ? "checkmark.circle" : "tray.full")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 8)
            if !glance.tally.isEmpty {
                Text(glance.tally).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}
