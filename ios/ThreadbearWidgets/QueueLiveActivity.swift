import ActivityKit
import SwiftUI
import ThreadbearKit
import WidgetKit

/// The queue on the Lock Screen and in the Dynamic Island, which is where
/// the Duo's outer screen shows it. A quick ask gets its answers; a bigger
/// one says to open the app; laptop work is a count.
struct QueueLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: QueueActivityAttributes.self) { context in
            let glance = Self.drawn(context.state)
            LockScreenQueue(glance: glance)
                .padding(14)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(glance.front?.link)
        } dynamicIsland: { context in
            let glance = Self.drawn(context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(glance.waiting)", systemImage: glance.waiting == 0 ? "checkmark.circle" : "tray.full")
                        .font(.title3.weight(.semibold))
                        .accessibilityLabel(glance.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        if glance.forLaptop > 0 { Label("\(glance.forLaptop)", systemImage: "laptopcomputer").accessibilityLabel("\(glance.forLaptop) for your laptop") }
                        if glance.working > 0 { Label("\(glance.working)", systemImage: "gearshape.2").accessibilityLabel("\(glance.working) working") }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let front = glance.front {
                            AskLines(ask: front, promptLines: 1)
                            if !front.answers.isEmpty { AnswerRow(ask: front, compact: true) }
                        } else {
                            Text(glance.headline).font(.subheadline.weight(.semibold))
                            if !glance.tally.isEmpty { Text(glance.tally).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: glance.waiting == 0 ? "gearshape.2" : "tray.full")
                    .accessibilityLabel("Threadbear")
            } compactTrailing: {
                Text("\(glance.waiting == 0 ? glance.working : glance.waiting)")
                    .font(.body.weight(.semibold))
                    .accessibilityLabel(glance.waiting == 0 ? "\(glance.working) working" : glance.headline)
            } minimal: {
                Text("\(glance.waiting == 0 ? glance.working : glance.waiting)")
                    .font(.body.weight(.semibold))
                    .accessibilityLabel(glance.waiting == 0 ? "\(glance.working) working" : glance.headline)
            }
            .widgetURL(glance.front?.link)
            .keylineTint(glance.waiting == 0 ? .gray : .blue)
        }
    }
}

extension QueueLiveActivity {
    /// A state pushed by the backend has counts and no words. The ask the
    /// app last drew is put back while the push says it's still open.
    static func drawn(_ state: QueueGlance) -> QueueGlance {
        state.filled(from: GlanceStore.load())
    }
}

struct LockScreenQueue: View {
    var glance: QueueGlance

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CountLines(glance: glance)
            if let front = glance.front {
                AskLines(ask: front)
                if !front.answers.isEmpty { AnswerRow(ask: front) }
            }
        }
        .foregroundStyle(.white)
    }
}
