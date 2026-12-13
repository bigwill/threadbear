import ActivityKit
import AppIntents
import ThreadbearKit

// These compile into the app, where everything is on the main actor unless
// it says otherwise, and into the widget extension, where nothing is. Each
// type says which it is, so it means the same in both.

/// The Lock Screen activity: what's waiting, drawn from a `QueueGlance`.
/// One at a time, with nothing fixed for its life, so its state is all of it.
nonisolated struct QueueActivityAttributes: ActivityAttributes {
    typealias ContentState = QueueGlance
}

/// An answer button on the Lock Screen activity or a widget. The system
/// runs it in the app, which sends the answer as the thread's own card
/// would. The phone must be unlocked for it: an answer can let an agent
/// run a command, so it's never taken from a locked phone.
struct QueueAnswerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Answer a thread"
    static let isDiscoverable = false
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Thread") var threadId: String
    @Parameter(title: "Ask") var askId: String
    @Parameter(title: "Answer") var key: Int

    init() {}

    init(threadId: String, askId: String, key: Int) {
        self.threadId = threadId
        self.askId = askId
        self.key = key
    }

    @MainActor func perform() async throws -> some IntentResult {
        await QueueAnswering.answer?(threadId, askId, key)
        return .result()
    }
}

/// Set by the app at launch; nil in the widget extension, where the intent
/// is only named, never run.
@MainActor enum QueueAnswering {
    static var answer: (@MainActor @Sendable (_ threadId: String, _ askId: String, _ key: Int) async -> Void)?
}

nonisolated extension QueueGlance.Ask {
    /// Opens the app on this thread, the link the Mac app takes too
    /// (ThreadbearApp's onOpenURL).
    var link: URL? {
        var parts = URLComponents()
        parts.scheme = "threadbear"
        parts.host = "thread"
        parts.path = "/" + threadId
        return parts.url
    }
}
