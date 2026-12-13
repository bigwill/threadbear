import Foundation

/// The queue as the Lock Screen activity and the Home Screen widgets show
/// it (docs/iphone-duo-design/README.md, "Lock Screen Live Activity and
/// Home Screen widgets"): how much is waiting, the ask in front with its
/// answers when a tap can answer it, and laptop work as a count. Small and
/// plain so it fits an activity's state (ActivityKit refuses over 4 KB)
/// and the app group's defaults, where the widgets read it.
public struct QueueGlance: Codable, Hashable, Sendable {
    public enum Tone: String, Codable, Sendable { case go, plain, stop }

    public struct Answer: Codable, Hashable, Sendable, Identifiable {
        /// The key's place on the pad (`AnswerPad.Key.id`).
        public var id: Int
        public var label: String
        public var tone: Tone

        public init(id: Int, label: String, tone: Tone = .plain) {
            self.id = id
            self.label = label
            self.tone = tone
        }
    }

    public struct Ask: Codable, Hashable, Sendable {
        public var threadId: String
        /// Which ask this was drawn for, so a button pressed after the
        /// thread has moved on answers nothing (`stillAsking`).
        public var askId: String
        public var title: String
        public var place: String
        /// `AskSize`'s raw value.
        public var size: String
        public var prompt: String
        public var code: String?
        /// Empty when a tap can't answer it: it says to open the app.
        public var answers: [Answer]

        public init(threadId: String, askId: String, title: String, place: String, size: String, prompt: String, code: String? = nil, answers: [Answer] = []) {
            self.threadId = threadId
            self.askId = askId
            self.title = title
            self.place = place
            self.size = size
            self.prompt = prompt
            self.code = code
            self.answers = answers
        }

        public var says: String { answers.isEmpty ? "Open Threadbear to answer" : "A quick one" }

        /// Names this ask among those still open (`QueueGlance.still`).
        public var key: String { "\(threadId)|\(askId)" }
    }

    public var waiting = 0
    public var forLaptop = 0
    public var working = 0
    public var front: Ask?
    /// The titles of the next ones waiting.
    public var next: [String] = []
    /// From the backend's push, which carries counts and no words: the asks
    /// still open, each as `Ask.key`, so the ask the app last drew can stay
    /// while it's one of them (`filled`). Nil in a glance the app made.
    public var still: [String]?

    public init(waiting: Int = 0, forLaptop: Int = 0, working: Int = 0, front: Ask? = nil, next: [String] = [], still: [String]? = nil) {
        self.waiting = waiting
        self.forLaptop = forLaptop
        self.working = working
        self.front = front
        self.next = next
        self.still = still
    }

    private enum Keys: String, CodingKey { case waiting, forLaptop, working, front, next, still }

    /// Whatever's missing is nothing: a push sends the counts and `still`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        waiting = (try? c.decodeIfPresent(Int.self, forKey: .waiting)) ?? 0
        forLaptop = (try? c.decodeIfPresent(Int.self, forKey: .forLaptop)) ?? 0
        working = (try? c.decodeIfPresent(Int.self, forKey: .working)) ?? 0
        front = try? c.decodeIfPresent(Ask.self, forKey: .front)
        next = (try? c.decodeIfPresent([String].self, forKey: .next)) ?? []
        still = try? c.decodeIfPresent([String].self, forKey: .still)
    }

    /// A pushed glance with the ask the app last drew put back, when the
    /// push says that ask is still open. The counts stay the push's.
    public func filled(from last: QueueGlance) -> QueueGlance {
        guard front == nil, let still, let kept = last.front, still.contains(kept.key) else { return self }
        var out = self
        out.front = kept
        return out
    }

    /// The asks still open in a queue, as the backend's push names them.
    public static func still(_ queue: DecisionQueue) -> [String] {
        queue.asks.map { "\($0.thread.threadId)|\(askId($0.thread) ?? "")" }
    }

    /// Nothing to show at all: the activity ends.
    public var isEmpty: Bool { waiting == 0 && forLaptop == 0 && working == 0 }

    public var headline: String { waiting == 0 ? "Nothing needs you" : "\(waiting) waiting on you" }

    /// The line under the headline, as the closed screen's.
    public var tally: String {
        var parts: [String] = []
        if forLaptop > 0 { parts.append("\(forLaptop) for your laptop") }
        if working > 0 { parts.append("\(working) working") }
        return parts.joined(separator: " · ")
    }

    /// The most answers a Lock Screen row has room for.
    public static let mostAnswers = 3

    public static func of(_ queue: DecisionQueue, front frontId: String? = nil,
                          title: (PhoneThread) -> String, place: (PhoneThread) -> String) -> QueueGlance {
        var glance = QueueGlance(waiting: queue.asks.count, forLaptop: queue.forLaptop.count, working: queue.working.count)
        guard let item = queue.front(keeping: frontId) else { return glance }
        let thread = item.thread
        let pad = AnswerPad.of(thread)
        let step = pad.steps.first
        let tappable = item.size == .quick && pad.sendsOnTap && (step?.keys.count ?? 0) <= mostAnswers
        let prompt: String = switch pad.steps.count {
        case 0: thread.preview
        case 1: step?.prompt ?? ""
        default: "\(pad.steps.count) questions"
        }
        glance.front = Ask(
            threadId: thread.threadId, askId: askId(thread) ?? "", title: cut(title(thread), to: 80), place: cut(place(thread), to: 60),
            size: item.size.rawValue, prompt: cut(prompt, to: 140), code: pad.steps.count == 1 ? step?.code.map { cut($0, to: 120) } : nil,
            answers: tappable ? (step?.keys ?? []).map { Answer(id: $0.id, label: cut($0.label, to: 24), tone: tone($0.tone)) } : [])
        glance.next = queue.upNext(after: thread.threadId).map { cut(title($0.thread), to: 60) }
        return glance
    }

    /// What names the ask a thread is on: its card's id, or its card of
    /// asks by sequence.
    public static func askId(_ thread: PhoneThread) -> String? {
        if let pending = thread.pendingApproval { return pending.id }
        if let asks = thread.asks, !asks.isEmpty, let seq = thread.asksSeq { return "asks:\(Int(seq))" }
        return nil
    }

    /// Whether the thread is still on the ask a button was drawn for.
    public static func stillAsking(_ thread: PhoneThread, askId: String) -> Bool {
        !askId.isEmpty && Self.askId(thread) == askId
    }

    private static func tone(_ tone: AnswerPad.Tone) -> Tone {
        switch tone {
        case .go: .go
        case .plain: .plain
        case .stop: .stop
        }
    }

    private static func cut(_ text: String, to limit: Int) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > limit ? String(line.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…" : line
    }
}
