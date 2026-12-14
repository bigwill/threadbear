import SwiftUI
import ThreadbearKit

/// The Duo opened (docs/iphone-duo-design/README.md, "Open"): the top half
/// is the ask in its context, the bottom half the answer pad: large keys
/// that say what each does, a note by voice or the keyboard, For laptop,
/// Skip, and a rail of the waiting threads. Several questions go one at a
/// time. With nothing waiting the top has what's running and the bottom
/// what's for the laptop.
///
/// The same layout in every open pose, as the HIG asks: the fold only
/// decides where the two parts sit (`halves`).
struct AnswerPadView: View {
    @Environment(AppModel.self) private var model
    @State private var showingAll = false
    @State private var frontId: String? = QueueLaunch.front
    @State private var answered = QueueAnswers()
    /// The keys pressed, by step.
    @State private var pressed: [Int: Set<Int>] = [:]
    @State private var step = 0
    @State private var note = ""
    /// The keyboard level: the note's field is up.
    @State private var typing = false
    @FocusState private var noteFocused: Bool
    @State private var sending: String?
    @State private var dictation = Dictation()
    @State private var taps = 0
    @State private var sends = 0

    private var queue: DecisionQueue { model.decisionQueue(hiding: answered) }

    var body: some View {
        if showingAll {
            InboxOverQueue { showingAll = false }
        } else {
            let queue = queue
            let front = queue.front(keeping: frontId)
            halves(front: front, queue: queue)
            .background(Color(.systemBackground))
            .animation(.snappy(duration: 0.3), value: front?.id)
            .animation(.snappy(duration: 0.25), value: step)
            .sensoryFeedback(.selection, trigger: taps)
            .sensoryFeedback(.impact(weight: .light), trigger: sends)
            .onChange(of: front?.id) { startOver() }
            .onChange(of: noteFocused) { _, focused in
                if !focused, note.isEmpty { typing = false }
            }
            .onDisappear { dictation.stop() }
        }
    }

    /// The ask above and the pad below. On a Duo the system places them
    /// either side of the fold while it's in the way, and one above the
    /// other when it's flat (`ArrangementView`, iOS 27.1). With the posture
    /// named by a launch flag there's no fold to go by, so they're half the
    /// screen each with a line drawn where it would be.
    @ViewBuilder private func halves(front: DecisionQueue.Item?, queue: DecisionQueue) -> some View {
        if #available(iOS 27.1, *), !model.postureIsNamed {
            ArrangementView {
                above(front, queue: queue)
            } secondary: {
                below(front, queue: queue)
            }
            .arrangementViewStyle(.split)
        } else {
            GeometryReader { geo in
                // The keyboard takes the pad's room, not the ask's.
                let half = max(0, (geo.size.height - Self.fold) / 2)
                VStack(spacing: 0) {
                    above(front, queue: queue).frame(height: typing ? nil : half)
                    Rectangle().fill(Color(.separator).opacity(0.6)).frame(height: 1).padding(.vertical, (Self.fold - 1) / 2)
                    below(front, queue: queue).frame(height: typing ? nil : half)
                }
            }
        }
    }

    private func above(_ front: DecisionQueue.Item?, queue: DecisionQueue) -> some View {
        Group {
            if let front { context(front) } else { running(queue) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func below(_ front: DecisionQueue.Item?, queue: DecisionQueue) -> some View {
        Group {
            if let front { pad(front, queue: queue) } else { parked(queue) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Room left for the drawn fold between the halves.
    static let fold: CGFloat = 13

    private func startOver() {
        pressed = [:]
        step = 0
        note = ""
        typing = false
        dictation.stop()
    }

    // MARK: The top half: the ask in its context

    private func context(_ item: DecisionQueue.Item) -> some View {
        let thread = item.thread
        let pad = AnswerPad.of(thread)
        let at = min(step, max(0, pad.steps.count - 1))
        return ScrollView {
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
                    Text(thread.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(typing ? 2 : 8)
                }
                if pad.steps.indices.contains(at) {
                    stepView(pad.steps[at], at: at, of: pad.steps.count)
                        .id(at)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                } else if pad.kind == .words {
                    Text("It's waiting for your reply.").font(.title3.weight(.semibold))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .id(item.id)
    }

    private func stepView(_ step: AnswerPad.Step, at: Int, of count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if count > 1 {
                // Which of several, with the way back to an earlier one.
                HStack(spacing: 12) {
                    Text("\(at + 1) of \(count)").font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Button { taps += 1; self.step = max(0, at - 1) } label: { Image(systemName: "chevron.backward") }
                        .disabled(at == 0)
                        .accessibilityLabel("Earlier question")
                    Button { taps += 1; self.step = min(count - 1, at + 1) } label: { Image(systemName: "chevron.forward") }
                        .disabled(at == count - 1)
                        .accessibilityLabel("Later question")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.secondary)
            }
            MarkdownText(step.prompt)
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            if let detail = step.detail {
                Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let code = step.code {
                // Never cut short: Allow allows all of it (PendingCard says why).
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    // MARK: The bottom half: the pad

    private func pad(_ item: DecisionQueue.Item, queue: DecisionQueue) -> some View {
        let thread = item.thread
        let pad = AnswerPad.of(thread)
        let at = min(step, max(0, pad.steps.count - 1))
        let busy = busy(thread)
        return VStack(spacing: 10) {
            if pad.kind == .card, let pending = thread.pendingApproval {
                // A secret to type, or a kind this build doesn't know: its own card.
                ScrollView {
                    PendingCard(threadId: thread.threadId, runnerId: thread.runnerId, pending: pending) { _ in moveOn(from: thread) }
                        .id(pending.id)
                }
            } else {
                if pad.steps.indices.contains(at), !typing || pad.steps[at].keys.count <= 2 {
                    keys(pad.steps[at], at: at, pad: pad, thread: thread, busy: busy)
                        .id(at)
                }
                Spacer(minLength: 0)
                // A permission is yes or no: there's nowhere for a note to go.
                if case .approval = pad.kind {} else { noteRow(busy: busy, words: pad.kind == .words) }
            }
            HStack(spacing: 8) {
                ForLaptopBar(thread: thread) { moveOn(from: thread) }
                if queue.asks.count > 1 {
                    Button("Skip") {
                        taps += 1
                        frontId = queue.upNext(after: item.id).first?.id
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(.secondary)
                    .accessibilityHint("Shows the next one waiting")
                }
                if !pad.sendsOnTap, pad.kind != .card {
                    Button { send(thread, pad: pad) } label: {
                        Text("Send").padding(.horizontal, 6).spinning(busy, tint: .white)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!busy && !canSend(pad))
                    .allowsHitTesting(!busy)
                }
            }
            rail(queue, front: item.id)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    /// Large keys, each saying what it does: side by side when there are a
    /// few, two columns for more.
    private func keys(_ step: AnswerPad.Step, at: Int, pad: AnswerPad, thread: PhoneThread, busy: Bool) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: step.keys.count == 1 ? 1 : step.keys.count == 3 ? 3 : 2)
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(step.keys) { key in
                    let on = pressed[at]?.contains(key.id) == true
                    Button { press(key, at: at, step: step, pad: pad, thread: thread) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text(key.label).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                                if key.suggested, !on {
                                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(AsksCard.recommendedStar)
                                        .accessibilityLabel("Recommended")
                                }
                                Spacer(minLength: 0)
                                if on, busy, pad.sendsOnTap {
                                    ProgressView().controlSize(.small).tint(.white)
                                } else if step.multi {
                                    Image(systemName: on ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(on ? Color.white : Color.secondary)
                                }
                            }
                            if let note = key.note {
                                Text(note).font(.footnote).multilineTextAlignment(.leading)
                                    .foregroundStyle(on ? Color.white.opacity(0.85) : tint(key.tone, strong: false))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
                        .padding(12)
                        .foregroundStyle(on ? Color.white : tint(key.tone, strong: true))
                        .background(on ? Color.accentColor : fill(key.tone), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    // The pressed one keeps its colour while it's on its way; the rest fade.
                    .opacity(busy && !on ? 0.4 : 1)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityHint(key.note ?? "")
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .allowsHitTesting(!busy)
    }

    private func tint(_ tone: AnswerPad.Tone, strong: Bool) -> Color {
        switch tone {
        case .go: strong ? .white : .white.opacity(0.85)
        case .stop: strong ? Look.failed : Look.failed.opacity(0.8)
        case .plain: strong ? .primary : .secondary
        }
    }

    private func fill(_ tone: AnswerPad.Tone) -> Color {
        switch tone {
        case .go: .accentColor
        case .stop: Look.failed.opacity(0.16)
        case .plain: Color(.secondarySystemBackground)
        }
    }

    /// The note: by voice first, the keyboard a level down. What's said or
    /// typed goes with the answer.
    @ViewBuilder private func noteRow(busy: Bool, words: Bool) -> some View {
        HStack(spacing: 8) {
            if typing || !note.isEmpty || words {
                TextField(words ? "Your reply" : "Add a note", text: $note, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($noteFocused)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Text("Add a note").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            DictateButton(text: $note, dictation: dictation, idleTint: .secondary) {
                Label("Say it", systemImage: "mic").labelStyle(.titleAndIcon)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel(dictation.isListening ? "Stop dictating" : "Say a note")
            Button {
                taps += 1
                if noteFocused { noteFocused = false } else { typing = true; noteFocused = true }
            } label: {
                Image(systemName: noteFocused ? "keyboard.chevron.compact.down" : "keyboard")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.secondary)
            .accessibilityLabel(noteFocused ? "Hide the keyboard" : "Type a note")
        }
        .disabled(busy)
    }

    /// The waiting threads, to jump between, and the way to the inbox.
    private func rail(_ queue: DecisionQueue, front: String) -> some View {
        ScrollViewReader { proxy in
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(queue.asks) { item in
                    let here = item.id == front
                    Button {
                        taps += 1
                        frontId = item.id
                    } label: {
                        Text(model.title(of: item.thread))
                            .font(.footnote.weight(here ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: 170)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .foregroundStyle(here ? Color.primary : Color.secondary)
                            .background(Color(.secondarySystemBackground).opacity(here ? 1 : 0.5), in: Capsule())
                            .overlay(Capsule().strokeBorder(here ? Color.accentColor : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(model.title(of: item.thread)), \(ForLaptopBar.says(item.size))")
                    .accessibilityAddTraits(here ? .isSelected : [])
                    .id(item.id)
                }
                allThreads
            }
            .padding(.vertical, 2)
          }
          // The one in front is always in view.
          .onChange(of: front, initial: true) { proxy.scrollTo(front, anchor: .center) }
        }
    }

    private var allThreads: some View {
        Button { showingAll = true } label: {
            Label("All threads", systemImage: "tray")
                .font(.footnote)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(.secondary)
                .overlay(Capsule().strokeBorder(Color(.separator), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the inbox")
    }

    // MARK: Nothing waiting

    /// The top half: what's running, as live tiles.
    private func running(_ queue: DecisionQueue) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nothing needs you").font(.title3.weight(.semibold))
                if queue.working.isEmpty {
                    Text(model.loaded.contains(.inbox) ? "Nothing's running either." : "Loading")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 10)], spacing: 10) {
                        ForEach(queue.working) { thread in
                            Button { open(thread) } label: { tile(thread) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    private func tile(_ thread: PhoneThread) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini).tint(.accentColor)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(RowStatus.workingLabel(since: thread.lastActivityAt, now: context.date))
                        .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(Color.accentColor)
                }
                Spacer(minLength: 0)
            }
            Text(model.title(of: thread)).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
            Text(thread.working ?? "Working").font(.footnote).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                .contentTransition(.opacity)
                .animation(.default, value: thread.working)
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    /// The bottom half: what's for the laptop, listed and never asked about.
    private func parked(_ queue: DecisionQueue) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeading(title: "For your laptop", icon: "laptopcomputer")
                    if queue.forLaptop.isEmpty {
                        Text("Nothing's parked there.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(queue.forLaptop) { item in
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
                                    taps += 1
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
                }
            }
            HStack { allThreads; Spacer() }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    // MARK: Answering

    private func place(_ thread: PhoneThread) -> String {
        var parts = [thread.placeText]
        if let runner = model.runnerName(thread.runnerId) { parts.append(runner) }
        return parts.joined(separator: " · ")
    }

    private func open(_ thread: PhoneThread) {
        model.openThreadId = thread.threadId
        showingAll = true
    }

    /// Its answer is on its way: nothing more to press.
    private func busy(_ thread: PhoneThread) -> Bool {
        if sending == thread.threadId { return true }
        return thread.pendingApproval.map { model.cardAnswer($0.id) != nil } ?? false
    }

    private func canSend(_ pad: AnswerPad) -> Bool {
        let said = !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        switch pad.kind {
        case .words: return said
        case .asks: return !pad.picks(pressed).isEmpty
        case .questions: return !pad.chosen(pressed).isEmpty || said
        case .approval, .card: return false
        }
    }

    private func press(_ key: AnswerPad.Key, at: Int, step: AnswerPad.Step, pad: AnswerPad, thread: PhoneThread) {
        taps += 1
        if step.multi {
            var set = pressed[at] ?? []
            if set.contains(key.id) { set.remove(key.id) } else { set.insert(key.id) }
            pressed[at] = set
            return
        }
        let was = pressed[at] == [key.id]
        pressed[at] = was && !pad.sendsOnTap ? [] : [key.id]
        if pad.sendsOnTap {
            send(thread, pad: pad)
        } else if !was, let next = pad.nextUnanswered(after: at, pressed: pressed) {
            // On to the next one still open; with none left, Send is next.
            self.step = next
        }
    }

    /// The ask leaves the queue for the next one, which slides in.
    private func moveOn(from thread: PhoneThread) {
        frontId = queue.next(after: thread.threadId)?.id
    }

    private func send(_ thread: PhoneThread, pad: AnswerPad) {
        guard !busy(thread) else { return }
        sends += 1
        dictation.stop()
        let id = thread.threadId
        let said = note.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (pad.kind, thread.pendingApproval) {
        case let (.approval(approvalId), .approval(_, _, _, options, _, _, _)):
            guard let at = pressed[0]?.first, options.indices.contains(at) else { return }
            let decision = options[at]
            model.answerCard(approvalId, choice: decision.rawValue, send: { backend in
                try await backend.respond(threadId: id, approvalId: approvalId, decision: decision)
            }, sent: { _ in moveOn(from: thread) })
        case let (.questions(approvalId), .question(_, questions)):
            let answers = Answers.build(questions, chosen: pad.chosen(pressed), typed: said)
            guard !answers.isEmpty else { return }
            let summary = Answers.summary(questions, answers: answers)
            model.answerCard(approvalId, choice: "send", send: { backend in
                try await backend.answer(threadId: id, approvalId: approvalId, answers: answers, summary: summary)
            }, sent: { _ in moveOn(from: thread) })
        case (.asks, _), (.words, _):
            let asks = thread.asks ?? []
            let picks = pad.picks(pressed)
            let answers = AskAnswer.answers(asks: asks, picks: picks).map(\.answer)
            let message = answers.isEmpty ? said : AskAnswer.message(asks: asks, picks: picks, extra: said)
            guard !message.isEmpty else { return }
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
                    pressed = [:]
                }
            }
        default:
            break
        }
    }
}
