import Foundation
import Testing
@testable import ThreadbearKit

/// The closed phone's queue: what's to answer here, what's for the laptop,
/// what's working (docs/iphone-duo-design/README.md).
@Suite struct DecisionQueueTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let merge = PhoneAsk(action: "Merge it?", options: ["Merge", "Not yet"])

    private func asking(_ id: String, _ asks: [PhoneAsk], ago: TimeInterval = 0, forLaptop: Date? = nil) -> PhoneThread {
        PhoneThread(threadId: id, title: id, needsYou: true, lastActivityAt: now.addingTimeInterval(-ago), asks: asks, needs: "you", forLaptopAt: forLaptop)
    }
    private func approval(_ id: String, ago: TimeInterval = 0) -> PhoneThread {
        PhoneThread(threadId: id, title: id, status: .waiting, needsYou: true, lastActivityAt: now.addingTimeInterval(-ago),
                    pendingApproval: .approval(id: "ap-\(id)", name: "Bash", title: "Run the tests", options: [.allow, .deny], inputSummary: "npm test"))
    }
    private func running(_ id: String, ago: TimeInterval = 0) -> PhoneThread {
        PhoneThread(threadId: id, title: id, status: .running, lastActivityAt: now.addingTimeInterval(-ago))
    }

    @Test func sortsIntoThree() {
        let queue = DecisionQueue.build([
            running("run"),
            asking("quick", [merge]),
            asking("more", [merge, merge]),
            asking("deep", [PhoneAsk(action: "Read the plan.", size: "deep")]),
            asking("sent", [merge], forLaptop: now),
            PhoneThread(threadId: "done", title: "done", lastActivityAt: now),
        ], now: now)
        #expect(Set(queue.asks.map(\.id)) == ["quick", "more"])
        #expect(queue.asks.first { $0.id == "quick" }?.size == .quick)
        #expect(queue.asks.first { $0.id == "more" }?.size == .more)
        // The one he sent comes before the one that's just big.
        #expect(queue.forLaptop.map(\.id) == ["sent", "deep"])
        #expect(queue.working.map(\.id) == ["run"])
    }

    @Test func mostUrgentFirstAsTheInbox() {
        // Stuck on an answer comes before a turn that ended wanting him.
        let queue = DecisionQueue.build([asking("card", [merge]), approval("stuck", ago: 600)], now: now)
        #expect(queue.asks.map(\.id) == ["stuck", "card"])
    }

    @Test func putAwayThreadsAreInNone() {
        var asleep = asking("asleep", [merge])
        asleep.snoozedUntil = now.addingTimeInterval(3600)
        var archived = asking("archived", [merge])
        archived.archivedAt = now
        let queue = DecisionQueue.build([asleep, archived], now: now)
        #expect(queue == DecisionQueue())
    }

    @Test func movingThroughIt() {
        let queue = DecisionQueue.build([asking("a", [merge]), asking("b", [merge], ago: 10), asking("c", [merge], ago: 20)], now: now)
        #expect(queue.asks.map(\.id) == ["a", "b", "c"])
        #expect(queue.front(keeping: nil)?.id == "a")
        #expect(queue.front(keeping: "b")?.id == "b")
        // The one he was on is gone: the first.
        #expect(queue.front(keeping: "zzz")?.id == "a")
        #expect(queue.upNext(after: "a").map(\.id) == ["b", "c"])
        #expect(queue.upNext(after: "c").map(\.id) == ["a", "b"])
        #expect(queue.upNext(after: "b", limit: 1).map(\.id) == ["c"])
        #expect(queue.next(after: "a")?.id == "b")
        #expect(queue.next(after: "c")?.id == "b")
        let one = DecisionQueue.build([asking("a", [merge])], now: now)
        #expect(one.upNext(after: "a").isEmpty)
        #expect(one.next(after: "a") == nil)
    }
}
