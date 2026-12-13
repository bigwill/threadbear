import Foundation
import Testing
@testable import ThreadbearKit

/// What the Lock Screen activity and the widgets show of the queue
/// (docs/iphone-duo-design/README.md, "Lock Screen Live Activity and Home
/// Screen widgets").
@Suite struct QueueGlanceTests {
    private func thread(_ id: String, pending: PendingApproval? = nil, asks: [PhoneAsk]? = nil, asksSeq: Double? = nil,
                        forLaptopAt: Date? = nil, ago: TimeInterval = 60) -> PhoneThread {
        PhoneThread(threadId: id, title: "Title \(id)", needsYou: true, lastActivityAt: Date(timeIntervalSince1970: 1_000_000 - ago),
                    pendingApproval: pending, asks: asks, asksSeq: asksSeq, needs: "you", forLaptopAt: forLaptopAt)
    }

    private func glance(_ threads: [PhoneThread]) -> QueueGlance {
        QueueGlance.of(DecisionQueue.build(threads, now: Date(timeIntervalSince1970: 1_000_000)), title: { $0.title }, place: { _ in "Garden" })
    }

    private let push = PendingApproval.approval(id: "ap", name: "Bash", title: "Run a command", options: [.allow, .allowAlways, .deny],
                                                inputSummary: "git push", reason: "It pushes.")

    @Test func aQuickApprovalGetsItsAnswers() {
        let g = glance([thread("a", pending: push)])
        #expect(g.waiting == 1)
        #expect(g.headline == "1 waiting on you")
        #expect(g.front?.threadId == "a")
        #expect(g.front?.askId == "ap")
        #expect(g.front?.title == "Title a")
        #expect(g.front?.place == "Garden")
        #expect(g.front?.prompt == "Run a command")
        #expect(g.front?.code == "git push")
        #expect(g.front?.answers.map(\.label) == ["Allow", "Always", "Deny"])
        #expect(g.front?.answers.map(\.tone) == [.go, .plain, .stop])
        #expect(g.front?.says == "A quick one")
    }

    @Test func oneAskWithAFewChoicesGetsThem() {
        let asks = [PhoneAsk(action: "Ship it?", options: ["Ship it", "Not yet"], suggested: 0)]
        let g = glance([thread("a", asks: asks, asksSeq: 7)])
        #expect(g.front?.askId == "asks:7")
        #expect(g.front?.prompt == "Ship it?")
        #expect(g.front?.answers.map(\.label) == ["Ship it", "Not yet"])
        #expect(g.front?.answers.map(\.id) == [0, 1])
    }

    @Test func aBiggerAskSaysToOpenThePhone() {
        let questions = [
            Question(question: "Where?", options: [.init(label: "Database"), .init(label: "Phone")]),
            Question(question: "Which days?", multiSelect: true, options: [.init(label: "Mon"), .init(label: "Tue")]),
        ]
        let g = glance([thread("a", pending: .question(id: "q", questions: questions))])
        #expect(g.front?.answers.isEmpty == true)
        #expect(g.front?.prompt == "2 questions")
        #expect(g.front?.says == "Open Threadbear to answer")
    }

    @Test func tooManyChoicesForALockScreenGetNoButtons() {
        let asks = [PhoneAsk(action: "Which?", options: ["A", "B", "C", "D"])]
        let g = glance([thread("a", asks: asks, asksSeq: 1)])
        #expect(g.front?.answers.isEmpty == true)
        #expect(g.front?.says == "Open Threadbear to answer")
    }

    @Test func laptopWorkIsOnlyACount() {
        let g = glance([
            thread("a", pending: push, ago: 10),
            thread("b", pending: push, forLaptopAt: Date(timeIntervalSince1970: 999_000)),
            thread("c", asks: [PhoneAsk(action: "Go?", options: ["Yes", "No"])], asksSeq: 1, ago: 500),
        ])
        #expect(g.waiting == 2)
        #expect(g.forLaptop == 1)
        #expect(g.tally == "1 for your laptop")
        #expect(g.next == ["Title c"])
        #expect(g.front?.threadId == "a")
    }

    @Test func nothingWaiting() {
        let g = glance([thread("b", pending: push, forLaptopAt: Date(timeIntervalSince1970: 999_000))])
        #expect(g.front == nil)
        #expect(g.headline == "Nothing needs you")
        #expect(g.isEmpty == false)
        #expect(glance([]).isEmpty)
    }

    @Test func longTextIsCutToFitAnActivitysState() throws {
        let long = String(repeating: "word ", count: 400)
        let g = glance([thread("a", pending: .approval(id: "ap", name: "Bash", title: long, options: [.allow, .deny], inputSummary: long, reason: long))])
        #expect((g.front?.prompt.count ?? 0) <= 141)
        #expect((g.front?.code?.count ?? 0) <= 121)
        // ActivityKit refuses a state over 4 KB.
        #expect(try JSONEncoder().encode(g).count < 2000)
        #expect(try JSONDecoder().decode(QueueGlance.self, from: JSONEncoder().encode(g)) == g)
    }

    @Test func anAnswerIsOnlyTakenForTheAskItWasDrawnFor() {
        let a = thread("a", pending: push)
        let g = glance([a])
        #expect(QueueGlance.stillAsking(a, askId: g.front!.askId))
        #expect(!QueueGlance.stillAsking(thread("a", pending: .approval(id: "other", name: "Bash", title: "Run", options: [.allow], inputSummary: nil, reason: nil)), askId: "ap"))
        #expect(!QueueGlance.stillAsking(thread("a"), askId: "ap"))
        let asked = thread("a", asks: [PhoneAsk(action: "Go?", options: ["Yes", "No"])], asksSeq: 3)
        #expect(QueueGlance.stillAsking(asked, askId: "asks:3"))
        #expect(!QueueGlance.stillAsking(asked, askId: "asks:2"))
    }

    // MARK: The backend's push

    @Test func aPushHasOnlyCountsAndWhichAsksAreStillOpen() throws {
        let pushed = try JSONDecoder().decode(QueueGlance.self, from: Data(#"{"waiting":2,"forLaptop":1,"working":0,"still":["a|ap","c|asks:7"]}"#.utf8))
        #expect(pushed.waiting == 2)
        #expect(pushed.forLaptop == 1)
        #expect(pushed.front == nil)
        #expect(pushed.next.isEmpty)
        #expect(pushed.headline == "2 waiting on you")
        // Numbers a newer backend sends as something else don't lose the rest.
        #expect(try JSONDecoder().decode(QueueGlance.self, from: Data(#"{"waiting":"lots","working":3}"#.utf8)).working == 3)
    }

    @Test func theAskLastDrawnStaysWhileThePushSaysItsStillOpen() throws {
        let drawn = glance([thread("a", pending: push)])
        let front = try #require(drawn.front)
        let stillThere = QueueGlance(waiting: 3, working: 1, still: ["z|other", front.key]).filled(from: drawn)
        #expect(stillThere.front == front)
        #expect(stillThere.waiting == 3, "the counts are the push's")
        let answered = QueueGlance(waiting: 1, still: ["z|other"]).filled(from: drawn)
        #expect(answered.front == nil)
        // The app's own glance is never changed by an older one.
        #expect(QueueGlance(waiting: 1).filled(from: drawn).front == nil)
        #expect(drawn.filled(from: QueueGlance()).front == front)
    }

    /// The phone and the backend count the same rows the same way
    /// (convex/glance.ts), or the numbers jump when the app opens.
    @Test func theSharedCases() throws {
        struct Cases: Decodable {
            struct Case: Decodable {
                struct Input: Decodable { var threads: [PhoneThread] }
                struct Expect: Decodable { var waiting: Int; var forLaptop: Int; var working: Int; var still: [String] }
                var name: String
                var input: Input
                var expect: Expect
            }
            var now: String
            var cases: [Case]
        }
        // ios/ThreadbearKit/Tests/ThreadbearKitTests/ -> the repo.
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = try JSONDecoder().decode(Cases.self, from: Data(contentsOf: repo.appendingPathComponent("shared/cases/queue-counts.json")))
        let now = try #require(ISO8601DateFormatter.withFractions.date(from: file.now))
        #expect(file.cases.count >= 15)
        for c in file.cases {
            let queue = DecisionQueue.build(c.input.threads, now: now)
            let g = QueueGlance.of(queue, title: { $0.title }, place: { _ in "" })
            #expect(g.waiting == c.expect.waiting, "\(c.name): waiting")
            #expect(g.forLaptop == c.expect.forLaptop, "\(c.name): for laptop")
            #expect(g.working == c.expect.working, "\(c.name): working")
            #expect(Set(QueueGlance.still(queue)) == Set(c.expect.still), "\(c.name): still")
        }
    }
}

private extension ISO8601DateFormatter {
    static var withFractions: ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }
}
