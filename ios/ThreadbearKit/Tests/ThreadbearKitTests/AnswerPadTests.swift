import Foundation
import Testing
@testable import ThreadbearKit

/// The open phone's answer pad: a thread's asks as steps with keys
/// (docs/iphone-duo-design/README.md, "Open").
@Suite struct AnswerPadTests {
    private func thread(pending: PendingApproval? = nil, asks: [PhoneAsk]? = nil) -> PhoneThread {
        PhoneThread(threadId: "t", title: "T", needsYou: true, lastActivityAt: .now, pendingApproval: pending, asks: asks, needs: "you")
    }

    @Test func anApprovalIsOneStepWhoseKeysSayWhatTheyDo() {
        let pad = AnswerPad.of(thread(pending: .approval(id: "ap", name: "Bash", title: "Run a command", options: [.allow, .allowAlways, .deny],
                                                         inputSummary: "git push", reason: "It pushes to the shared remote.")))
        #expect(pad.kind == .approval(id: "ap"))
        #expect(pad.sendsOnTap)
        #expect(pad.steps.first?.code == "git push")
        #expect(pad.steps.first?.detail == "It pushes to the shared remote.")
        #expect(pad.steps.first?.keys.map(\.label) == ["Allow", "Always", "Deny"])
        #expect(pad.steps.first?.keys.map(\.tone) == [.go, .plain, .stop])
        #expect(pad.steps.first?.keys.allSatisfy { $0.note != nil } == true)
    }

    @Test func questionsGoOneAtATime() {
        let questions = [
            Question(question: "Where?", options: [.init(label: "Database", description: "Follows them"), .init(label: "Phone")]),
            Question(question: "Which days?", multiSelect: true, options: [.init(label: "Mon"), .init(label: "Tue"), .init(label: "Wed")]),
        ]
        let pad = AnswerPad.of(thread(pending: .question(id: "q", questions: questions)))
        #expect(pad.kind == .questions(id: "q"))
        #expect(!pad.sendsOnTap)
        #expect(pad.steps.map(\.multi) == [false, true])
        #expect(pad.steps[0].keys[0].note == "Follows them")
        #expect(pad.nextUnanswered(after: 0, pressed: [0: [1]]) == 1)
        #expect(pad.nextUnanswered(after: 1, pressed: [0: [1], 1: [0, 2]]) == nil)
        #expect(pad.chosen([0: [1], 1: [0, 2]]) == [0: ["Phone"], 1: ["Mon", "Wed"]])
        // One pick-one question is answered by the tap; one pick-many isn't.
        #expect(AnswerPad.of(thread(pending: .question(id: "q", questions: [questions[0]]))).sendsOnTap)
        #expect(!AnswerPad.of(thread(pending: .question(id: "q", questions: [questions[1]]))).sendsOnTap)
    }

    @Test func aCardOfAsksSkipsTheTickedOnes() {
        let asks = [
            PhoneAsk(action: "Done already", options: ["Ok"], ticked: true),
            PhoneAsk(action: "Ship it?", options: ["Ship it", "Not yet"], optionNotes: ["I deploy", "It waits"], suggested: 0),
            PhoneAsk(action: "Tell the team?", options: ["Yes", "No"]),
        ]
        let pad = AnswerPad.of(thread(asks: asks))
        #expect(pad.kind == .asks)
        #expect(pad.steps.map(\.index) == [1, 2])
        #expect(pad.steps[0].keys[0].suggested)
        #expect(pad.steps[0].keys[0].note == "I deploy")
        // Picks are by the ask's own place on the card, not the step's.
        #expect(pad.picks([0: [1], 1: [0]]) == [1: 1, 2: 0])
        #expect(pad.nextUnanswered(after: 1, pressed: [1: [0]]) == 0)
    }

    @Test func nothingToTap() {
        #expect(AnswerPad.of(thread()).kind == .words)
        #expect(AnswerPad.of(thread(pending: .secret(id: "s", label: "Token", reason: "To deploy", placeholder: nil, key: "k"))).kind == .card)
        #expect(AnswerPad.of(thread(pending: .other(id: "o", kind: "new"))).kind == .card)
        #expect(!AnswerPad.of(thread()).sendsOnTap)
    }
}
