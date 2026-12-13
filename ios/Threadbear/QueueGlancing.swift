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
/// or anything is still working, and ends when both are done. With the app
/// closed the backend keeps the activity's counts current by push (numbers
/// and ids only, so the ask it shows is the one the app last drew, kept
/// while the push says it's still open: `QueueGlance.filled`); the widgets
/// show what the app last saw.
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
        self.model = model
        #if DEBUG
        playPushFromLaunchArguments()
        #endif
        QueueAnswering.answer = { [weak self, weak model] threadId, askId, key in
            guard let self, let model else { return }
            await self.answer(threadId: threadId, askId: askId, key: key, model: model)
        }
        track(model)
    }

    private weak var model: AppModel?
    /// The activities whose push tokens are being passed to the backend.
    private var watching: Set<String> = []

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
        #if DEBUG
        if pushPlayed { return }
        #endif
        shown = glance
        if GlanceStore.save(glance) { WidgetCenter.shared.reloadAllTimelines() }
        let before = syncing
        syncing = Task {
            await before?.value
            await Self.sync(glance)
            for id in await Self.running() where !watching.contains(id) {
                watching.insert(id)
                Task {
                    await Self.tokens(of: id) { [weak self] hex in
                        await self?.model?.activityToken(hex)
                    }
                    watching.remove(id)
                }
            }
        }
    }

    #if DEBUG
    /// `-ThreadbearGlancePush kept|moved`: a few seconds after launch the
    /// activity gets a state as the backend's push would give it, counts and
    /// ids with no words, since the simulator takes no Live Activity push.
    /// `kept` says the ask in front is still open (and one more is waiting);
    /// `moved` says it isn't. The app's own updates stop, as if it were closed.
    private var pushPlayed = false

    func playPushFromLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-ThreadbearGlancePush"), i + 1 < args.count else { return }
        let kept = args[i + 1] == "kept"
        Task {
            try? await Task.sleep(for: .seconds(5))
            guard let shown else { return }
            pushPlayed = true
            let still = kept ? [shown.front?.key ?? "", "other|ask"] : ["other|ask"]
            let json = #"{"waiting":\#(shown.waiting + (kept ? 1 : -1)),"forLaptop":\#(shown.forLaptop),"working":\#(shown.working),"still":\#(String(data: try! JSONEncoder().encode(still), encoding: .utf8)!)}"#
            guard let pushed = try? JSONDecoder().decode(QueueGlance.self, from: Data(json.utf8)) else { return }
            await Self.sync(pushed)
        }
    }
    #endif

    @concurrent nonisolated private static func running() async -> [String] {
        Activity<QueueActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }.map(\.id)
    }

    /// Hands on an activity's push token each time the system gives it one,
    /// for the backend to send the queue's counts to while the app is closed
    /// (phone:registerActivity), then nil once the activity is over.
    @concurrent nonisolated private static func tokens(of id: String, to send: @escaping @Sendable (String?) async -> Void) async {
        // Each looks the activity up for itself: it can't be shared between tasks.
        let find: @Sendable () -> Activity<QueueActivityAttributes>? = { Activity<QueueActivityAttributes>.activities.first { $0.id == id } }
        guard find() != nil else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                guard let activity = find() else { return }
                for await token in activity.pushTokenUpdates {
                    await send(token.map { String(format: "%02x", $0) }.joined())
                }
            }
            group.addTask {
                guard let activity = find() else { return }
                for await state in activity.activityStateUpdates where state == .ended || state == .dismissed { return }
            }
            // Over, by either's account: the token is no use to anyone now.
            await group.next()
            group.cancelAll()
        }
        await send(nil)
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
                _ = try Activity.request(attributes: QueueActivityAttributes(), content: content, pushType: .token)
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
