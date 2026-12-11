import Foundation
import Testing
@testable import ThreadbearKit

/// How the phone sorts what's waiting: the agent's own size first, the
/// rules for an ask without one (docs/iphone-duo-design/README.md).
@Suite struct AskSizeTests {
    @Test func theAgentsWordWins() {
        #expect(AskSize.of(PhoneAsk(action: "Read the plan and say go.", size: "quick")) == .quick)
        #expect(AskSize.of(PhoneAsk(action: "Merge it?", options: ["Merge", "Not yet"], size: "deep")) == .deep)
        // A size this build doesn't know falls back to the rules.
        #expect(AskSize.of(PhoneAsk(action: "Merge it?", options: ["Merge", "Not yet"], size: "huge")) == .quick)
    }

    @Test func anAskWithoutOne() {
        #expect(AskSize.of(PhoneAsk(action: "Merge it?", options: ["Merge", "Not yet"])) == .quick)
        // The reply it wants back is something to tap too.
        #expect(AskSize.of(PhoneAsk(action: "Add the key in Settings.", reply: "done")) == .quick)
        // His own words, too many answers, or a lot to read.
        #expect(AskSize.of(PhoneAsk(action: "What should the page be called?")) == .more)
        #expect(AskSize.of(PhoneAsk(action: "Which one?", options: ["a", "b", "c", "d", "e"])) == .more)
        #expect(AskSize.of(PhoneAsk(action: "Merge it?", why: String(repeating: "word ", count: 80), options: ["Merge", "Not yet"])) == .more)
    }

    @Test func aCardOfAsks() {
        let quick = PhoneAsk(action: "Merge it?", options: ["Merge", "Not yet"])
        #expect(AskSize.of(card: [quick]) == .quick)
        // Two to answer is never one tap.
        #expect(AskSize.of(card: [quick, quick]) == .more)
        #expect(AskSize.of(card: [quick, PhoneAsk(action: "Review the design.", size: "deep")]) == .deep)
        // A ticked ask is done with.
        #expect(AskSize.of(card: [quick, PhoneAsk(action: "Review the design.", ticked: true, size: "deep")]) == .quick)
        #expect(AskSize.of(card: []) == nil)
        #expect(AskSize.of(card: [PhoneAsk(action: "Done already.", ticked: true)]) == nil)
    }

    @Test func whatAThreadIsStuckOn() {
        #expect(AskSize.of(PendingApproval.approval(id: "a", name: "Bash", title: "Run the tests", options: [.allow, .deny], inputSummary: "npm test")) == .quick)
        #expect(AskSize.of(PendingApproval.approval(id: "a", name: "ExitPlanMode", title: "Plan", options: [.allow, .deny], inputSummary: nil, planSeq: 12)) == .deep)
        let pick = Question(question: "One go or batches?", options: [.init(label: "One go"), .init(label: "Batches")])
        #expect(AskSize.of(PendingApproval.question(id: "q", questions: [pick])) == .quick)
        #expect(AskSize.of(PendingApproval.question(id: "q", questions: [pick, pick])) == .more)
        #expect(AskSize.of(PendingApproval.question(id: "q", questions: [Question(question: "Which screens?", multiSelect: true, options: pick.options)])) == .more)
        #expect(AskSize.of(PendingApproval.secret(id: "s", label: "API key", reason: "To deploy", placeholder: nil, key: "k")) == .more)
        #expect(AskSize.of(PendingApproval.other(id: "o", kind: "new")) == .deep)
    }

    @Test func order() {
        #expect(AskSize.quick < .more)
        #expect(AskSize.more < .deep)
        #expect([AskSize.deep, .quick, .more].max() == .deep)
    }
}
