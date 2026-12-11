import Foundation

/// What the closed phone shows (docs/iphone-duo-design/README.md): the
/// threads waiting on an answer that can be given here, one at a time and
/// most urgent first; the ones for the laptop, which it only lists; and
/// what's working. Built from the inbox's own threads, so a hibernating or
/// archived one is in none of them.
public struct DecisionQueue: Sendable, Equatable {
    public struct Item: Sendable, Equatable, Identifiable {
        public var thread: PhoneThread
        public var size: AskSize
        public var id: String { thread.threadId }

        public init(thread: PhoneThread, size: AskSize) {
            self.thread = thread
            self.size = size
        }
    }

    /// To answer here: quick ones on the closed screen, the rest on the
    /// open one. In the inbox's order, so the two never disagree about
    /// what's most urgent.
    public var asks: [Item] = []
    /// For the laptop: the ones he sent there, most recently sent first,
    /// then the ones too big for a phone, newest first.
    public var forLaptop: [Item] = []
    /// Working, with nothing to answer: newest first.
    public var working: [PhoneThread] = []

    public init(asks: [Item] = [], forLaptop: [Item] = [], working: [PhoneThread] = []) {
        self.asks = asks
        self.forLaptop = forLaptop
        self.working = working
    }

    public static func build(_ threads: some Sequence<PhoneThread>, now: Date) -> DecisionQueue {
        var queue = DecisionQueue()
        for thread in threads where thread.archivedAt == nil && !InboxSections.isSnoozed(thread, now: now) {
            guard let size = AskSize.of(thread) else {
                if thread.isBusy || thread.working != nil { queue.working.append(thread) }
                continue
            }
            let item = Item(thread: thread, size: size)
            if thread.forLaptopAt != nil || size == .deep { queue.forLaptop.append(item) } else { queue.asks.append(item) }
        }
        queue.asks.sort {
            let (a, b) = (InboxSections.urgency($0.thread), InboxSections.urgency($1.thread))
            return a != b ? a < b : InboxSections.newestFirst($0.thread, $1.thread)
        }
        queue.forLaptop.sort {
            switch ($0.thread.forLaptopAt, $1.thread.forLaptopAt) {
            case let (a?, b?) where a != b: return a > b
            case (.some, nil): return true
            case (nil, .some): return false
            default: return InboxSections.newestFirst($0.thread, $1.thread)
            }
        }
        queue.working.sort(by: InboxSections.newestFirst)
        return queue
    }

    /// The ask in front: the one he was on if it's still waiting, so a
    /// queue that reorders under him doesn't swap the card; else the first.
    public func front(keeping threadId: String?) -> Item? {
        asks.first { $0.id == threadId } ?? asks.first
    }

    /// The asks peeking from below the one in front, in order, wrapping
    /// round so the last one still shows what's next.
    public func upNext(after threadId: String, limit: Int = 2) -> [Item] {
        guard let at = asks.firstIndex(where: { $0.id == threadId }), asks.count > 1 else { return [] }
        return (1..<asks.count).prefix(limit).map { asks[(at + $0) % asks.count] }
    }

    /// The one to show once `threadId` is answered or sent to the laptop:
    /// the next after it, else the one before, nil when it was the last.
    public func next(after threadId: String) -> Item? {
        guard let at = asks.firstIndex(where: { $0.id == threadId }) else { return asks.first }
        if at + 1 < asks.count { return asks[at + 1] }
        return at > 0 ? asks[at - 1] : nil
    }
}
