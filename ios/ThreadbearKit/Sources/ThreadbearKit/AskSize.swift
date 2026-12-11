import Foundation

/// What answering takes, which the phone sorts by
/// (docs/iphone-duo-design/README.md, "The ladder"): quick is a tap on the
/// closed screen, more is the open phone's answer pad, deep is for the
/// laptop. The agent says it on each ask (`PhoneAsk.size`, backend API 138);
/// an ask without one, and a card that isn't from end_turn, is sorted by
/// the rules here.
public enum AskSize: String, Sendable, CaseIterable, Comparable {
    case quick, more, deep

    public static func < (a: AskSize, b: AskSize) -> Bool { a.rank < b.rank }
    private var rank: Int {
        switch self {
        case .quick: 0
        case .more: 1
        case .deep: 2
        }
    }

    /// More answers than this don't fit the closed screen as buttons.
    static let quickChoices = 4
    /// A longer ask than this wants reading room.
    static let quickCharacters = 280

    /// One ask: the agent's word, else quick when it's short and has a few
    /// answers to tap, and more when it wants his own words or some reading.
    public static func of(_ ask: PhoneAsk) -> AskSize {
        if let said = ask.size.flatMap(AskSize.init(rawValue:)) { return said }
        let choices = ask.choices.count
        guard choices >= 1, choices <= quickChoices else { return .more }
        return ask.paragraph.count <= quickCharacters ? .quick : .more
    }

    /// A card of asks: the biggest of those still open, and never quick
    /// with more than one to answer. Nil with none open.
    public static func of(card asks: [PhoneAsk]) -> AskSize? {
        let open = asks.filter { $0.ticked != true }
        guard let biggest = open.map(AskSize.of).max() else { return nil }
        return open.count > 1 ? max(biggest, .more) : biggest
    }

    /// What a thread is stuck on. A plan is deep, as it wants reading; a
    /// tool's permission is quick; one pick-one question with a few answers
    /// is quick and any other set of questions is more; a secret is typed,
    /// so more; a kind this build doesn't know is answered on the Mac.
    public static func of(_ approval: PendingApproval) -> AskSize {
        switch approval {
        case let .approval(_, _, _, _, _, planSeq, _):
            return planSeq == nil ? .quick : .deep
        case let .question(_, questions):
            guard questions.count == 1, let only = questions.first, !only.multiSelect,
                  (1...quickChoices).contains(only.options.count) else { return .more }
            return .quick
        case .secret:
            return .more
        case .other:
            return .deep
        }
    }

    /// A thread waiting on him, nil when it isn't: the approval or question
    /// it's stuck on first, then a design review (deep), then its card of
    /// asks. Needing him with nothing to tap is more: it wants his words.
    public static func of(_ thread: PhoneThread) -> AskSize? {
        if let approval = thread.pendingApproval { return of(approval) }
        if thread.reviewWaiting { return .deep }
        guard thread.waitingOnMike else { return nil }
        return of(card: thread.asks ?? []) ?? .more
    }
}
