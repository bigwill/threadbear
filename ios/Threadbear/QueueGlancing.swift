import ActivityKit
import OSLog
import SwiftUI
import ThreadbearKit
import WidgetKit

/// Keeps the widgets and the Lock Screen activity on the queue as the app
/// sees it (docs/iphone-duo-design/README.md, "Lock Screen Live Activity
/// and Home Screen widgets"), and takes the answers tapped on them.
///
/// The activity starts when something is waiting on him, stays while that
/// or anything is still working, and ends when both are done. Only while
/// the app is running: with it closed they show what it last saw.
@MainActor final class QueueGlancing {
    static let shared = QueueGlancing()

    private var shown: QueueGlance?
    /// One change at a time, in order, so a late start can't follow an end.
    private var syncing: Task<Void, Never>?
    /// Asks answered from a widget or the activity and not yet taken by the
    /// runner, by thread: they leave at once.
    private var answered: [String: String] = [:]

    /// Follows the model's queue for as long as the app runs, with or
    /// without a window (a tapped answer can launch it in the background).
    func follow(_ model: AppModel) {
        QueueAnswering.answer = { [weak self, weak model] threadId, askId, key in
            guard let self, let model else { return }
            await self.answer(threadId: threadId, askId: askId, key: key, model: model)
        }
        track(model)
    }

    /// Which reading of the model is the live one: a change wakes only that.
    private var reading = 0

    private func track(_ model: AppModel) {
        reading += 1
        let mine = reading
        let latest: QueueGlance? = withObservationTracking { self.glance(of: model) } onChange: { [weak self, weak model] in
            Task { @MainActor in
                guard let self, let model, self.reading == mine else { return }
                self.track(model)
            }
        }
        if let latest { show(latest) }
    }

    /// Nil while there's nothing to go on yet (the inbox still loading), so
    /// what's showing stays. The in-app demo's sample threads never show;
    /// a scripted `-ThreadbearFake` launch's do, for screenshots.
    private func glance(of model: AppModel) -> QueueGlance? {
        guard model.isPaired else { return QueueGlance() }
        if model.isFake, !ProcessInfo.processInfo.arguments.contains("-ThreadbearFake") { return QueueGlance() }
        guard model.loaded.contains(.inbox) else { return nil }
        var queue = model.decisionQueue(hiding: QueueAnswers())
        queue.asks.removeAll { answered[$0.id] == QueueGlance.askId($0.thread) }
        return QueueGlance.of(queue, front: QueueLaunch.front, title: { model.title(of: $0) }, place: { $0.placeText })
    }

    private func show(_ glance: QueueGlance) {
        guard glance != shown else { return }
        shown = glance
        if GlanceStore.save(glance) { WidgetCenter.shared.reloadAllTimelines() }
        let before = syncing
        syncing = Task {
            await before?.value
            await Self.sync(glance)
        }
    }

    @concurrent nonisolated private static func sync(_ glance: QueueGlance) async {
        let running = Activity<QueueActivityAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
        let content = ActivityContent(state: glance, staleDate: nil, relevanceScore: glance.waiting > 0 ? 100 : 50)
        if glance.waiting == 0, glance.working == 0 {
            for activity in Activity<QueueActivityAttributes>.activities { await activity.end(content, dismissalPolicy: .immediate) }
        } else if let running {
            await running.update(content)
        } else if glance.waiting > 0, ActivityAuthorizationInfo().areActivitiesEnabled {
            // Refused when he's turned Live Activities off, or from the
            // background: the widgets still show it, and the next time the
            // app is in front it starts.
            do {
                _ = try Activity.request(attributes: QueueActivityAttributes(), content: content, pushType: nil)
            } catch {
                Logger(subsystem: "com.mikecann.threadbear", category: "glance").info("activity not started: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// An answer tapped on the activity or a widget: sent as the thread's
    /// own card sends it, and only if the thread is still on that ask.
    private func answer(threadId: String, askId: String, key: Int, model: AppModel) async {
        // Launched for this in the background, the inbox may not be in yet.
        for _ in 0..<40 where !model.loaded.contains(.inbox) { try? await Task.sleep(for: .milliseconds(250)) }
        let s = model.sections
        guard let thread = (s.starred + s.inbox + s.running + s.scheduled).first(where: { $0.threadId == threadId }),
              QueueGlance.stillAsking(thread, askId: askId),
              let backend = model.liveBackend(forPairing: model.currentPairingEpoch) else { return }
        let pad = AnswerPad.of(thread)
        guard pad.sendsOnTap, let step = pad.steps.first, let pressed = step.keys.first(where: { $0.id == key }) else { return }
        // It leaves the queue at once, and comes back if the answer is refused.
        answered[threadId] = askId
        track(model)
        do {
            switch (pad.kind, thread.pendingApproval) {
            case let (.approval(approvalId), .approval(_, _, _, options, _, _, _)):
                guard options.indices.contains(key) else { throw TransportError.server("That answer isn't there any more.") }
                _ = try await backend.respond(threadId: threadId, approvalId: approvalId, decision: options[key])
            case let (.questions(approvalId), .question(_, questions)):
                let answers = Answers.build(questions, chosen: [step.index: [pressed.label]], typed: "")
                _ = try await backend.answer(threadId: threadId, approvalId: approvalId, answers: answers, summary: Answers.summary(questions, answers: answers))
            case (.asks, _):
                let asks = thread.asks ?? []
                let picks = [step.index: key]
                try await model.sendFromQueue(AskAnswer.message(asks: asks, picks: picks, extra: ""),
                                              answers: AskAnswer.answers(asks: asks, picks: picks).map(\.answer), to: threadId)
            default:
                throw TransportError.server("That can't be answered from here.")
            }
        } catch {
            answered[threadId] = nil
            track(model)
            model.report(error)
        }
    }
}
