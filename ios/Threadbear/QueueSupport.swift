import SwiftUI
import ThreadbearKit

/// What the Duo's two screens share (ClosedQueueView, AnswerPadView): the
/// queue of asks, and sending an answer from it.

/// The answers sent from the queue that the runner hasn't taken yet, so
/// their asks leave the queue at once rather than sit there answered.
struct QueueAnswers {
    /// By thread: the card of asks answered.
    private var asks: [String: Double] = [:]
    /// By thread: when it last did anything, for one answered in words.
    private var words: [String: Date] = [:]

    func hides(_ thread: PhoneThread) -> Bool {
        guard thread.pendingApproval == nil else { return false }
        if let seq = asks[thread.threadId], thread.asksSeq == seq { return true }
        return words[thread.threadId] == thread.lastActivityAt
    }

    mutating func sent(_ thread: PhoneThread) {
        if let seq = thread.asksSeq { asks[thread.threadId] = seq } else { words[thread.threadId] = thread.lastActivityAt }
    }
}

extension AppModel {
    /// What's waiting, for the laptop and working, from the inbox's own
    /// threads as this phone shows them, less what's just been answered here.
    func decisionQueue(hiding answers: QueueAnswers) -> DecisionQueue {
        let s = sections
        var queue = DecisionQueue.build(s.starred + s.inbox + s.running + s.scheduled, now: now)
        queue.asks.removeAll { answers.hides($0.thread) }
        return queue
    }

    /// A message to a thread from the queue, with the answers picked on its
    /// card of asks, as the thread's own screen sends them.
    func sendFromQueue(_ text: String, answers: [AskAnswer] = [], to threadId: String) async throws {
        guard let backend = liveBackend(forPairing: currentPairingEpoch) else { throw TransportError.server("Not connected.") }
        _ = try await backend.send(threadId: threadId, text: text, answers: answers, images: [], videos: [])
    }
}

/// `-ThreadbearQueueFront <threadId>`: the ask the queue starts on, for screenshots.
enum QueueLaunch {
    static var front: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-ThreadbearQueueFront"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

/// Today's inbox over a Duo screen, with the way back to what's waiting.
struct InboxOverQueue: View {
    var back: () -> Void

    var body: some View {
        InboxView()
            .safeAreaInset(edge: .bottom) {
                Button(action: back) {
                    Label("Back to what's waiting", systemImage: "chevron.down")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 6)
            }
    }
}
