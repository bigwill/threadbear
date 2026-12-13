import SwiftUI
import ThreadbearKit
import WidgetKit

/// What's waiting, on the Home Screen and the Lock Screen. It shows what the
/// app last saw: the app redraws it whenever the queue changes.
struct QueueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QueueWidget", provider: QueueProvider()) { entry in
            QueueWidgetView(glance: entry.glance)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Waiting on you")
        .description("What your threads are asking, with answers for the quick ones.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct QueueEntry: TimelineEntry {
    var date = Date.now
    var glance: QueueGlance
}

struct QueueProvider: TimelineProvider {
    /// Shown in the widget gallery and while it loads.
    static let sample = QueueGlance(
        waiting: 2, forLaptop: 1, working: 1,
        front: .init(threadId: "sample", askId: "", title: "Release 1.2", place: "Garden planner", size: "quick",
                     prompt: "Run a command", code: "git push origin v1.2.0", answers: [
                         .init(id: 0, label: "Allow", tone: .go), .init(id: 1, label: "Deny", tone: .stop),
                     ]),
        next: ["Date picker on small screens"])

    func placeholder(in context: Context) -> QueueEntry { QueueEntry(glance: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (QueueEntry) -> Void) {
        completion(QueueEntry(glance: context.isPreview ? Self.sample : GlanceStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<QueueEntry>) -> Void) {
        completion(Timeline(entries: [QueueEntry(glance: GlanceStore.load())], policy: .never))
    }
}

struct QueueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var glance: QueueGlance

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(glance.headline, systemImage: "tray.full")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("\(glance.waiting)").font(.title2.weight(.semibold)).minimumScaleFactor(0.6)
                    Image(systemName: "tray.full").font(.caption2)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(glance.headline)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(glance.headline).font(.headline).lineLimit(1)
                if let front = glance.front {
                    Text(front.title).lineLimit(1)
                }
                if !glance.tally.isEmpty {
                    Text(glance.tally).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(glance.front?.link)
        case .systemMedium:
            medium
        default:
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(glance.waiting)").font(.system(size: 44, weight: .semibold, design: .rounded)).minimumScaleFactor(0.6)
                .accessibilityHidden(true)
            Text(glance.waiting == 0 ? "Nothing needs you" : "waiting on you").font(.subheadline.weight(.semibold))
                .accessibilityLabel(glance.headline)
            Spacer(minLength: 0)
            if glance.forLaptop > 0 {
                Label("\(glance.forLaptop) for your laptop", systemImage: "laptopcomputer").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if glance.working > 0 {
                Label("\(glance.working) working", systemImage: "gearshape.2").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(glance.front?.link)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            CountLines(glance: glance)
            if let front = glance.front {
                Link(destination: front.link ?? URL(string: "threadbear://open")!) {
                    AskLines(ask: front, promptLines: front.answers.isEmpty ? 2 : 1)
                }
                .foregroundStyle(.primary)
                Spacer(minLength: 0)
                if !front.answers.isEmpty {
                    AnswerRow(ask: front, compact: true)
                } else if let next = glance.next.first {
                    Text("Then: \(next)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Spacer(minLength: 0)
                Text(glance.isEmpty ? "Your threads are quiet." : "Nothing to answer from here.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
