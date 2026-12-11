# Threadbear on the iPhone Duo

Will, 11 Dec 2026, with a Duo on the way: "I imagine the outer screen view as
something kind of status-oriented and then I can open it up in laptop mode
with the inside screen split between the screen and keyboard in a useful
way."

Two rounds of mockups (https://claude.ai/artifact/CCcF1obLNy1oxruByr9kE2,
private to Will) turned that into something narrower. His words after round
one: "this is still very much about the experience of nudging agents
forward. A lot can happen from the outer screen, more can happen here
(perhaps a couple levels, including diving into the keyboard), and the most
is move to my laptop ... there should also be a clear way to defer to
laptop, don't bother me here. The real goal of this experience is to keep
decisions moving that are reasonable while you're on foot or in meetings.
Deeper stuff should surface on the laptop (although we should be surfacing
awareness of those tasks' existence here)." If he really wants to type, he
grabs the laptop: typing on the phone is possible, never the main thing.
His agents usually run on a remote runner, so nothing may assume a computer
is awake.

## The ladder

Every waiting ask has a size.

1. **quick**: answered on the closed outer screen in one tap. Approve or
   deny a command, pick one of a few short options, choose a next step.
2. **more**: answered on the open phone's answer pad. Several questions,
   pick-many, an option plus a note by voice, the keyboard if asked for.
3. **deep**: belongs on the laptop: a design review, a long plan, a big
   diff. The phone lists it under "For your laptop" and doesn't ask about it.

**The agent says the size** when it ends a turn (Will's choice, over rules on
the phone). An ask with no size (a session that keeps the old tool
definition, a card that doesn't come from `end_turn`) falls back to rules on
the phone: a tool approval or one single-pick question is quick; several
questions, pick-many or a secret is more; a plan or a design review is deep.
The fallback rules are the agent's call, not Will's.

**"For laptop"** is on every ask, and synced (Will's choice): it marks the
thread on every device, takes it out of the phone's queue, badge and pushes,
and shows on the desktop as sent from the phone. It clears when the agent
asks something new, when the ask is answered anywhere, or with "Bring back"
(the clearing rule is the agent's call).

## The screens

Codes are the mockup page's.

- **Closed (O5).** One ask at a time, with the next asks peeking from the
  bottom edge with their title and size. Swipe up or tap for the next;
  answering slides it in. A "more" ask shows its questions and "Open the
  phone to answer", with "Answer here" and "For laptop". With nothing
  waiting: what's working, with live lines, and what's parked for the
  laptop. "All threads" opens today's inbox. Passed over: O1 (too much given
  to the tallies), O3 (too tight), O4 (project tiles as tabs).
- **Open, laptop posture (P1 to P3).** The top half is the ask in its
  context. The bottom half is the answer pad: large option keys saying what
  each does, a note by voice, a Keyboard level, For laptop, Skip, and a rail
  of the waiting threads. Several questions go one at a time (P2). With
  nothing waiting (P3) the top half has live tiles for what's running and
  the bottom lists what's for the laptop, each with Bring back. Passed over
  from round one: L2 (the inbox below) and L3 (a keyboard always).
- **Lock Screen Live Activity and Home Screen widgets (S1, S2).** In scope.
  A quick ask gets its answer buttons, a bigger one says to open the phone,
  laptop work shows as a count.

No experiment flag (Will's choice). An ordinary iPhone keeps today's screens
and gets the For laptop button and the size on its cards.

Not in this: a keyboard-first laptop layout; the Duo opened flat as a tablet
(it gets the closed screen's queue, centred); changing the desktop sidebar's
order.

## Order of work

Each lands by itself.

0. This doc, and posture: `ThreadbearKit/Posture.swift` (`plain`, `closed`,
   `laptop`, `flat`), a `-ThreadbearPosture` launch flag so every screen can
   be shot without the hardware, landscape only in laptop posture.
1. Ask size, protocol first: `asks[].size` in docs/protocol/needs-you.md,
   the runner, the `end_turn` tool (inside the byte budget), Convex, and
   every client decoding it. `ThreadbearKit/AskSize.swift` holds the
   fallback rules.
2. For laptop: a thread field through the existing `threads.update`, the
   mark on the desktop and the website, the button on the phone's cards.
3. The closed screen's queue.
4. The answer pad.
5. The widget target, the Live Activity and its pushes.
6. The guide, the changelog, parity docs, stories.

## What the SDK says

Read from Apple's pages on 11 Dec 2026 (the specs page, the SwiftUI and
UIKit documentation, Tech Talks 111461 and 111466, the HIG's "Designing for
iPhone Duo", DTS forum thread 847644). It changed the plan in four places.

- **Sizes.** Outer 1398 x 2034 px, inner 1878 x 2670 px. Apple gives no
  point sizes; from its App Store screenshot sizes at 3x the outer is 466 x
  678 pt and the inner 669 x 951 pt, so a half in laptop pose is at most
  about 669 x 475 pt, less the fold. The mockups drew 626 x 445. Lay out
  from the container, never from these numbers.
- **Which screen.** The outer is compact width, the inner regular width and
  height. Moving between them is a size class change in the same process.
  So "closed" is compact width, and no posture check is needed for it.
- **The fold.** `GeometryProxy.reservedRegions(kind: .division)` (iOS 27.1)
  gives the fold's frame, active only while the phone is partly open. There
  is no laptop state: laptop is a division wider than it is tall, book is
  one taller than wide. `onHingeChange` and `DeviceHinge` give the angle,
  and Apple says on every page not to lay out from them. `ArrangementView`
  with `.split` puts two views either side of the fold.
- **Orientation.** The inner screen ignores the app's supported
  orientations, so the portrait lock stays as it is for the outer screen and
  nothing in the project file changes.
- **The HIG says not to design a layout per pose**, and to avoid big changes
  as the phone folds. The answer pad is the regular-width layout in every
  open pose; the fold only decides where its two parts sit (either side of
  it when partly open, context above the keys when flat). That replaces
  "flat gets the closed screen's queue" above.
- **Building.** The fold APIs need the iOS 27.1 SDK (Xcode 27.1) and sit
  behind `if #available(iOS 27.1, *)`, as the app still runs on iOS 18.
  Built with an older SDK the app is letterboxed on the inner screen.
- **The simulator** folds from Device Hub's buttons; no `simctl` command for
  it is documented, so `-ThreadbearPosture` stays the way to script shots.
  Most app extensions can't be run in the Duo simulator, so the widgets and
  the Live Activity are tried on an ordinary iPhone simulator.
- **Live Activities** on the outer screen sit in the Dynamic Island beside
  the camera, so the activity needs every presentation (compact, minimal,
  expanded, Lock Screen).

Not found on any Apple page: point sizes and insets, the fold's own height,
which widget families the outer screen shows.

## Where it stands

11 Dec 2026, on a Linux box with no Swift, Kotlin or GPUI build. The runner,
Convex and `desktop/core` are built and tested there; everything else below
is written and not compiled.

Done and tested:
- Step 1, ask size: `end_turn`'s `size`, the runner, Convex (API 138).
- Step 2, For laptop, as far as the desktop: `threads.update`'s
  `forLaptop`, `forLaptopAt` on the record, the summary, the thread's row
  and index row (API 139), `phone:update`'s `{ forLaptop }`, no push for a
  marked thread, the runner clearing it on a new turn or an approval asked
  or answered, and `RowLook.for_laptop` in `desktop/core`.

Written, not compiled or run:
- iOS kit: `AskSize.swift`, `DecisionQueue.swift`, `PhoneAsk.size`,
  `PhoneThread.forLaptopAt`, `ThreadChange.forLaptop`, `CommandKey.forLaptop`,
  the fake backend's case, and their tests (`AskSizeTests`,
  `DecisionQueueTests`, `WireRowsTests`). `AppModel`: `canSendToLaptop`, the
  optimistic value in `shown`, the case in `change`. Start with `swift test`
  in `ios/ThreadbearKit`, then build the app.
- Android kit: `size` and `forLaptopAt` decoded (`Models.kt`,
  `WireRowsTest.kt`). No button there yet.
- `desktop/gpui/src/sidebar.rs`: the laptop mark where the dot would be, with
  its tip, and `forLaptop` in the row dump. The spec is in
  `features/inbox.feature` with its steps and `mock.forLaptop`; not run.
- `./check.sh` has not been run on any of it.

Not started:
- No iPhone screen draws any of this yet: the For laptop button on
  `AsksCard` and `PendingCard`, the "For your laptop" group, step 3's queue
  screen and step 4's answer pad (`Posture`, the `-ThreadbearPosture` flag).
- The website's mark (`look.for_laptop` says Not yet for iOS, Android and
  web in `runner/src/draw-parity.ts`; flip each as it's drawn).
- A relayed `threads.update` with `forLaptop` (the desktop changing another
  runner's thread) is refused as unsupported: nothing on the desktop sets
  the mark yet, it only draws it.
- Steps 5 and 6.
