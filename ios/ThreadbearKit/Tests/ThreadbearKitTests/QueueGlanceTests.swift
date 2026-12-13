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
}
