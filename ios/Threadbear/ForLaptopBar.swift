import SwiftUI
import ThreadbearKit

/// Under a thread's card of asks or its approval: how big the ask is, and
/// For laptop, which puts it off to answer there
/// (docs/iphone-duo-design/README.md, "The ladder"). Once sent it says so,
/// with Bring back. Shown at once (AppModel.shown) and put back with why if
/// the runner refuses, so a tap never waits.
struct ForLaptopBar: View {
    @Environment(AppModel.self) private var model
    let thread: PhoneThread
    /// Just before it's sent to the laptop, for the queue to move on.
    var sending: () -> Void = {}
    @State private var taps = 0

    private var sent: Bool { thread.forLaptopAt != nil }

    var body: some View {
        HStack(spacing: 8) {
            if sent {
                Label("For your laptop", systemImage: "laptopcomputer")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            } else if let size = AskSize.of(thread) {
                Text(Self.says(size))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Button {
                taps += 1
                if !sent { sending() }
                model.change(thread.threadId, .forLaptop(!sent))
            } label: {
                if sent {
                    Text("Bring back")
                } else {
                    Label("For laptop", systemImage: "laptopcomputer")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.secondary)
            // Its words stay on one line; the size beside it gives way.
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityHint(sent ? "Asks about this here again" : "Stops asking about this on your phone until you answer it on your laptop")
        }
        .padding(.horizontal, 4)
        .sensoryFeedback(.selection, trigger: taps)
        .animation(.default, value: sent)
    }

    /// The ask's size in words, for the card and the row's menu.
    static func says(_ size: AskSize) -> String {
        switch size {
        case .quick: "A quick one"
        case .more: "Needs a bit more"
        case .deep: "Best on your laptop"
        }
    }
}
