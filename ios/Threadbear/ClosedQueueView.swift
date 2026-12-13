import SwiftUI
import ThreadbearKit

/// The Duo's closed screen (docs/iphone-duo-design/README.md, "Closed"):
/// what's waiting on an answer, one ask at a time, with the next ones
/// peeking from the bottom edge. A quick ask is answered here in a tap; a
/// bigger one says to open the phone, with Answer here and For laptop. With
/// nothing waiting it shows what's working and what's parked for the
/// laptop. All threads opens today's inbox.
struct ClosedQueueView: View {
    @Environment(AppModel.self) private var model
    /// Today's inbox over the queue, from All threads or a thread opened here.
    @State private var showingAll = false
    /// The ask in front, kept while it's still waiting so a queue that
    /// reorders under him doesn't swap the card.
    @State private var frontId: String? = QueueLaunch.front
    /// Answered from here and not yet taken by the runner.
    @State private var answered = QueueAnswers()
    /// A bigger ask he chose to answer on this screen anyway.
    @State private var answeringHere: Set<String> = []
    @State private var picks: [Int: Int] = [:]
    @State private var note = ""
    @State private var sending: String?
    /// The key pressed on a one-question card, spinning while it's on its way.
    @State private var pressedKey: Int?
    @State private var moves = 0

    private var queue: DecisionQueue { model.decisionQueue(hiding: answered) }

    var body: some View {
        if showingAll {
            InboxOverQueue { showingAll = false }
        } else {
            let queue = queue
            let front = queue.front(keeping: frontId)
            VStack(spacing: 0) {
                header(queue)
                if let front {
                    ScrollView {
                        askPage(front)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                    }
                    .id(front.id)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .move(edge: .top).combined(with: .opacity)))
                    peeks(queue.upNext(after: front.id))
                } else if !model.loaded.contains(.inbox) {
                    Spacer()
                    ProgressView()
                    Spacer()
                } else {
                    idle(queue)
                }
            }
            .background(Color(.systemBackground))
            .animation(.snappy(duration: 0.3), value: front?.id)
            .sensoryFeedback(.selection, trigger: moves)
            .onChange(of: front?.id) {
                // A new ask in front starts with nothing picked.
                picks = [:]
                note = ""
                pressedKey = nil
            }
        }
    }

    // MARK: The top line

    private func header(_ queue: DecisionQueue) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(queue.asks.isEmpty ? "Nothing needs you" : queue.asks.count == 1 ? "1 waiting on you" : "\(queue.asks.count) waiting on you")
                    .font(.title3.weight(.semibold))
                let under = Self.tally(queue)
                if !under.isEmpty {
                    Text(under).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("All threads") { showingAll = true }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.secondary)
                .accessibilityHint("Opens the inbox")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// "2 for your laptop · 1 working", so the bigger work is known about
    /// here without being asked about.
    static func tally(_ queue: DecisionQueue) -> String {
        var parts: [String] = []
        if !queue.asks.isEmpty, !queue.forLaptop.isEmpty { parts.append("\(queue.forLaptop.count) for your laptop") }
        if !queue.asks.isEmpty, !queue.working.isEmpty { parts.append("\(queue.working.count) working") }
        return parts.joined(separator: " · ")
    }

    // MARK: The ask in front

    @ViewBuilder private func askPage(_ item: DecisionQueue.Item) -> some View {
        let thread = item.thread
        VStack(alignment: .leading, spacing: 14) {
            Button { open(thread) } label: {
                HStack(spacing: 10) {
                    ProjectTiles(projects: thread.projects ?? [], runnerId: thread.runnerId)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.title(of: thread)).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                        Text(place(thread)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the thread")
            if !thread.preview.isEmpty {
                // What it said last, so the ask has its context.
                Text(thread.preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
            }
            if item.size == .quick || answeringHere.contains(item.id) {
                card(thread)
            } else {
                bigger(item)
            }
            ForLaptopBar(thread: thread) { frontId = queue.next(after: item.id)?.id }
        }
    }

    /// The thread's own card, as its screen draws it: a tap answers.
    @ViewBuilder private func card(_ thread: PhoneThread) -> some View {
        if case let .question(id, questions) = thread.pendingApproval,
           case let pad = AnswerPad.of(thread), pad.sendsOnTap, let step = pad.steps.first {
            oneQuestion(step, id: id, questions: questions, thread: thread)
        } else if let pending = thread.pendingApproval {
            PendingCard(threadId: thread.threadId, runnerId: thread.runnerId, pending: pending) { _ in
                frontId = queue.next(after: thread.threadId)?.id
            }
            .id(pending.id)
        } else if let asks = thread.asks, !asks.isEmpty {
            AsksCard(asks: asks, picks: $picks, note: $note, busy: sending == thread.threadId) { send(thread) }
        } else {
            // It wants his own words: the thread has the box for them.
            Button { open(thread) } label: {
                Label("Reply in the thread", systemImage: "text.bubble").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    /// An ask too big for a tap: what it asks, and where to answer it.
    private func bigger(_ item: DecisionQueue.Item) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(Self.questions(item.thread).enumerated()), id: \.offset) { _, question in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "questionmark.circle").foregroundStyle(.secondary)
                    Text(question).multilineTextAlignment(.leading)
                }
            }
            Label("Open the phone to answer", systemImage: "rectangle.split.1x2")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Button {
                moves += 1
                if item.thread.pendingApproval != nil || !(item.thread.asks ?? []).isEmpty {
                    answeringHere.insert(item.id)
                } else {
                    open(item.thread)
                }
            } label: {
                Text("Answer here").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// What a bigger ask asks, a line each.
    static func questions(_ thread: PhoneThread) -> [String] {
        switch thread.pendingApproval {
        case let .question(_, questions): return questions.map(\.question)
        case let .secret(_, label, _, _, _): return [label]
        case let .approval(_, _, title, _, _, _, _): return [title]
        case .other: return []
        case nil: break
        }
        let open = (thread.asks ?? []).filter { $0.ticked != true }.map(\.paragraph)
        return open.isEmpty ? ["It's waiting for your reply."] : open
    }

    // MARK: What's next

    /// The next asks, from the bottom edge: a tap or a swipe up brings the
    /// first one in front.
    @ViewBuilder private func peeks(_ next: [DecisionQueue.Item]) -> some View {
        if !next.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(next.enumerated()), id: \.element.id) { depth, item in
                    Button { bring(item) } label: {
                        HStack(spacing: 8) {
                            Text(model.title(of: item.thread)).font(.subheadline.weight(.medium)).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(ForLaptopBar.says(item.size)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity)
                        .background(Color(.secondarySystemBackground).opacity(depth == 0 ? 1 : 0.6),
                                    in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous))
                        // Each one further back is narrower, as cards in a stack.
                        .padding(.horizontal, CGFloat(depth) * 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next: \(model.title(of: item.thread)), \(ForLaptopBar.says(item.size))")
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .gesture(DragGesture(minimumDistance: 16).onEnded { drag in
                if drag.translation.height < -24, let first = next.first { bring(first) }
            })
        }
    }

    private func bring(_ item: DecisionQueue.Item) {
        moves += 1
        frontId = item.id
    }

    // MARK: Nothing waiting

    private func idle(_ queue: DecisionQueue) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if queue.working.isEmpty, queue.forLaptop.isEmpty {
                    Text("Nothing's running either. Start something from All threads.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !queue.working.isEmpty {
                    group("Working", icon: "bolt") {
                        ForEach(queue.working) { thread in
                            Button { open(thread) } label: { workingRow(thread) }.buttonStyle(.plain)
                        }
                    }
                }
                if !queue.forLaptop.isEmpty {
                    group("For your laptop", icon: "laptopcomputer") {
                        ForEach(queue.forLaptop) { item in laptopRow(item) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private func group(_ title: String, icon: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: title, icon: icon)
            VStack(spacing: 8) { rows() }
        }
    }

    /// A running thread with its live line and how long it's been going.
    private func workingRow(_ thread: PhoneThread) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ProgressView().controlSize(.small).tint(.accentColor).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title(of: thread)).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(thread.working ?? "Working").font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    .contentTransition(.opacity)
                    .animation(.default, value: thread.working)
            }
            Spacer(minLength: 8)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(RowStatus.workingLabel(since: thread.lastActivityAt, now: context.date))
                    .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    /// One parked for the laptop: listed, never asked about. One he sent
    /// there comes back with Bring back.
    private func laptopRow(_ item: DecisionQueue.Item) -> some View {
        HStack(spacing: 10) {
            Button { open(item.thread) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.title(of: item.thread)).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(item.thread.forLaptopAt != nil ? "Sent from your phone" : ForLaptopBar.says(item.size))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if item.thread.forLaptopAt != nil {
                Button("Bring back") {
                    moves += 1
                    model.change(item.id, .forLaptop(false))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.secondary)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Doing things

    private func place(_ thread: PhoneThread) -> String {
        var parts = [thread.placeText]
        if let runner = model.runnerName(thread.runnerId) { parts.append(runner) }
        return parts.joined(separator: " · ")
    }

    /// One question with one pick: its choices as buttons, so the tap is the
    /// answer. The thread's own card would want Send answer after it.
    private func oneQuestion(_ step: AnswerPad.Step, id: String, questions: [Question], thread: PhoneThread) -> some View {
        let busy = model.cardAnswer(id) != nil
        return VStack(alignment: .leading, spacing: 8) {
            Text(step.prompt).font(.headline).fixedSize(horizontal: false, vertical: true)
            ForEach(step.keys) { key in
                let on = busy && pressedKey == key.id
                Button { answer(key, step: step, id: id, questions: questions, thread: thread) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(key.label).font(.body.weight(.semibold)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                        if let note = key.note {
                            Text(note).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .spinning(on)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
                .disabled(busy && !on)
                .accessibilityLabel(on ? "\(key.label), sending" : key.label)
                .accessibilityHint(key.note ?? "")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .allowsHitTesting(!busy)
    }

    private func answer(_ key: AnswerPad.Key, step: AnswerPad.Step, id: String, questions: [Question], thread: PhoneThread) {
        let answers = Answers.build(questions, chosen: [step.index: [key.label]], typed: "")
        guard !answers.isEmpty else { return }
        let summary = Answers.summary(questions, answers: answers)
        let threadId = thread.threadId
        pressedKey = key.id
        _ = model.answerCard(id, choice: "send", send: { backend in
            try await backend.answer(threadId: threadId, approvalId: id, answers: answers, summary: summary)
        }, sent: { _ in frontId = queue.next(after: threadId)?.id })
    }

    private func open(_ thread: PhoneThread) {
        model.openThreadId = thread.threadId
        showingAll = true
    }

    /// The picked answers as the thread's own card sends them: one message,
    /// each picked ask, then the note. The ask leaves the queue at once and
    /// comes back with why if it's refused.
    private func send(_ thread: PhoneThread) {
        guard sending == nil else { return }
        let asks = thread.asks ?? []
        let picked = picks
        let answers = AskAnswer.answers(asks: asks, picks: picked).map(\.answer)
        guard !answers.isEmpty else { return }
        let message = AskAnswer.message(asks: asks, picks: picked, extra: note.trimmingCharacters(in: .whitespacesAndNewlines))
        let id = thread.threadId
        sending = id
        Task {
            defer { sending = nil }
            do {
                try await model.sendFromQueue(message, answers: answers, to: id)
                let next = queue.next(after: id)?.id
                answered.sent(thread)
                frontId = next
            } catch {
                model.report(error)
                picks = [:]
            }
        }
    }
}
