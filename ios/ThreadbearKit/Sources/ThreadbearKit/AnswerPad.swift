import Foundation

/// What the open phone's answer pad shows for a waiting thread
/// (docs/iphone-duo-design/README.md, "Open"): its asks as steps taken one
/// at a time, each with large keys that say what they do. The same answers
/// the thread's own cards send, laid out for a thumb.
public struct AnswerPad: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// A tool's permission: one step, and a key answers.
        case approval(id: String)
        /// The agent's questions: a step each, sent together.
        case questions(id: String)
        /// A finished turn's card of asks: a step for each still open.
        case asks
        /// It wants his own words: no keys, the note is the answer.
        case words
        /// A secret, or a kind this build doesn't know: the thread's own
        /// card is shown instead of keys.
        case card
    }

    public enum Tone: Sendable, Equatable { case go, plain, stop }

    public struct Key: Sendable, Equatable, Identifiable {
        public var id: Int
        public var label: String
        /// What pressing it does, under the label.
        public var note: String?
        /// The agent's own pick.
        public var suggested = false
        public var tone = Tone.plain
    }

    public struct Step: Sendable, Equatable {
        /// Which question or ask it is, in the thread's own list.
        public var index: Int
        public var prompt: String
        /// Why it's asking, under the prompt.
        public var detail: String?
        /// A command it wants to run, shown whole.
        public var code: String?
        public var keys: [Key]
        /// Several keys can be on at once.
        public var multi = false
    }

    public var kind: Kind
    public var steps: [Step]

    public init(kind: Kind, steps: [Step]) {
        self.kind = kind
        self.steps = steps
    }

    /// One step with keys that aren't pick-many: the tap is the answer, as
    /// on the thread's own card. Otherwise he steps through and sends.
    public var sendsOnTap: Bool {
        guard steps.count == 1, let only = steps.first else { return false }
        return !only.multi && !only.keys.isEmpty
    }

    public static func of(_ thread: PhoneThread) -> AnswerPad {
        switch thread.pendingApproval {
        case let .approval(id, name, title, options, inputSummary, _, reason):
            let keys = options.enumerated().map { at, option in
                switch option {
                case .allow: Key(id: at, label: "Allow", note: "Just this once", tone: .go)
                case .allowAlways: Key(id: at, label: "Always", note: "Allow this from now on")
                case .deny: Key(id: at, label: "Deny", note: "It won't do this", tone: .stop)
                }
            }
            let code = inputSummary.flatMap { $0.isEmpty ? nil : $0 } ?? (name.isEmpty ? nil : name)
            return AnswerPad(kind: .approval(id: id), steps: [Step(index: 0, prompt: title, detail: reason.flatMap { $0.isEmpty ? nil : $0 }, code: code, keys: keys)])
        case let .question(id, questions):
            let steps = questions.enumerated().map { at, question in
                Step(index: at, prompt: question.question,
                     keys: question.options.enumerated().map { Key(id: $0, label: $1.label, note: $1.description) },
                     multi: question.multiSelect)
            }
            return AnswerPad(kind: .questions(id: id), steps: steps)
        case .secret, .other:
            return AnswerPad(kind: .card, steps: [])
        case nil:
            break
        }
        let open = (thread.asks ?? []).enumerated().filter { $0.element.ticked != true }
        guard !open.isEmpty else { return AnswerPad(kind: .words, steps: []) }
        let steps = open.map { at, ask in
            Step(index: at, prompt: ask.paragraph,
                 keys: ask.choices.enumerated().map { Key(id: $0, label: $1, note: ask.note($0), suggested: ask.suggestedIndex == $0) })
        }
        return AnswerPad(kind: .asks, steps: steps)
    }

    /// The keys pressed, by step (its place in `steps`), as the questions
    /// card's own answer wants them: by question, the labels chosen.
    public func chosen(_ pressed: [Int: Set<Int>]) -> [Int: Set<String>] {
        var out: [Int: Set<String>] = [:]
        for (at, step) in steps.enumerated() {
            let labels = step.keys.filter { pressed[at]?.contains($0.id) == true }.map(\.label)
            if !labels.isEmpty { out[step.index] = Set(labels) }
        }
        return out
    }

    /// The keys pressed, as the card of asks wants its picks: by ask, the
    /// one choice.
    public func picks(_ pressed: [Int: Set<Int>]) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for (at, step) in steps.enumerated() {
            if let choice = pressed[at]?.min() { out[step.index] = choice }
        }
        return out
    }

    /// The first step with nothing pressed after `at`, wrapping round; nil
    /// when every step with keys has an answer, so Send is next.
    public func nextUnanswered(after at: Int, pressed: [Int: Set<Int>]) -> Int? {
        guard !steps.isEmpty else { return nil }
        return (1...steps.count).map { (at + $0) % steps.count }
            .first { !steps[$0].keys.isEmpty && (pressed[$0] ?? []).isEmpty }
    }
}
