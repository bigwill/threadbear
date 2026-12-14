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

## On the real Duo

Will's TestFlight build, under his Humble Audio account
(ios/README.md, "Under your own Apple account"). Without a runner or a
backend of his own, the pair screen's "Look around with sample threads"
shows every Duo screen on sample threads; the widgets and the Lock Screen
activity stay empty in that demo, by design, so they want a real pairing.

What only the phone can say:
- Shut, the outer screen shows the queue by itself, and opening it moves
  to the answer pad, and back, without a restart.
- The laptop pose: the ask above the fold and the keys below it, nothing
  under the crease; the keyboard for a note takes the pad's half.
- Held as a book, and laid flat: the pad stacks, nothing cut off.
- The outer screen's width: the closed queue's cards, the peeks and the
  bigger ask's buttons, against the clock column on its right.
- The Lock Screen activity on the outer screen, and in the Dynamic Island,
  locked: what the ask's words and command show (they're marked private).
- An answer from the Lock Screen asking for Face ID first.
- With a pairing: the activity's counts changing with the app closed (the
  backend's Live Activity push), and the widget gallery's three Lock
  Screen sizes.

## Where it stands

From 11 Dec 2026 on Will's Mac. Xcode 27.2 since 14 Dec, with a Duo
simulator (its own runtime, `iOS-27-2-iPhone19-4`).

Done and tested:
- Step 1, ask size: `end_turn`'s `size`, the runner, Convex (API 138).
- Step 2, For laptop, as far as the desktop: `threads.update`'s
  `forLaptop`, `forLaptopAt` on the record, the summary, the thread's row
  and index row (API 139), `phone:update`'s `{ forLaptop }`, no push for a
  marked thread, the runner clearing it on a new turn or an approval asked
  or answered, and `RowLook.for_laptop` in `desktop/core`.
- iOS kit: `AskSize`, `DecisionQueue`, the wire fields and the fake
  backend's case. `swift test` in `ios/ThreadbearKit` passes (498 tests).
- The iPhone app builds, and draws step 2 on an ordinary iPhone:
  `ForLaptopBar` under `AsksCard` and `PendingCard` (the ask's size in
  words, For laptop, then "For your laptop" and Bring back), the row's
  laptop mark where the dot would be, and For Laptop / Bring Back in the
  row's menu. Shot on sample data with `-ThreadbearForLaptop <threadId>`.
- Step 0's posture and step 3, the closed screen: `ThreadbearKit/Posture.swift`
  and `-ThreadbearPosture closed`, which shows `ClosedQueueView` in place
  of the inbox. One ask in front with the thread's own card (a tap
  answers), the next two peeking from the bottom edge (tap or swipe up), a
  bigger ask with "Open the phone to answer" and Answer here, For laptop on
  each, and with nothing waiting what's working and what's for the laptop
  with Bring back. All threads puts the inbox over it. Built and shot on
  sample data (`-ThreadbearQueueFront <threadId>` picks the one in front).
  One question with one pick is drawn as buttons here, so the tap answers;
  the thread's own card wants Send answer after it, and its "Something
  else" box is a tap away on the title row. The round-two mockup page
  couldn't be opened from this Mac's account, so the layout follows this
  doc's words, not a side-by-side with O5.
- Step 4, the answer pad: `-ThreadbearPosture laptop` (or `flat`) shows
  `AnswerPadView`. The top half is the ask in its context; the bottom half
  has large keys saying what each does, a note by voice with the keyboard a
  level down, For laptop, Skip, Send when a tap alone doesn't answer, and a
  rail of the waiting threads ending in All threads. Several questions go
  one at a time with "1 of 3". A secret gets its own card in the pad. With
  nothing waiting: tiles for what's running above, what's for the laptop
  below. The steps and keys are `ThreadbearKit/AnswerPad.swift`
  (`AnswerPadTests`). Built and shot on sample data (`-ThreadbearQuestions`
  adds a thread with three questions); the halves are half the screen
  each, not the fold's own frame.
- Both Duo screens tapped through in the simulator on 13 Dec 2026, by a
  throwaway UI test project outside the repo (XCUITest launching the
  installed app with the flags above). Closed: Allow and Deny move on, a
  one-question tap, a peek tapped and swiped up, For laptop three times to
  the idle list and Bring back, All threads and back, the title row into
  the thread, Answer here through to Send answer. Pad: Allow, a rail chip,
  Skip round to the first, For laptop to idle and Bring back, three
  questions with a pick-many kept across the arrows then Send, Send off
  until something's picked, a note typed with the ask still in reach above
  the keyboard. Not tried: dictation, Always, an ask's links, and whether
  a typed note arrives with the answer (the sample backend doesn't show
  it).
- Step 5, as far as the phone itself: the `ThreadbearWidgets` target, with
  the Home Screen widget (small, medium, and the three Lock Screen sizes)
  and the Lock Screen activity in every presentation (Lock Screen, Dynamic
  Island compact, minimal and expanded). All draw `QueueGlance`
  (`QueueGlanceTests`): a quick ask with up to three answers gets them as
  buttons, anything else says "Open Threadbear to answer", laptop work and
  working threads are counts. A button runs `QueueAnswerIntent` in the app
  (`QueueGlancing.swift`), which answers only if the thread is still on
  that ask, and only on an unlocked phone (an answer can let an agent run
  a command; the agent's call). The activity starts when something is
  waiting and ends when nothing is waiting or working (the agent's call).
  Tried in the simulator on 13 Dec 2026 on sample data: the activity on
  the Lock Screen and in the island, Allow tapped there, both widgets
  placed on the Home Screen, Allow tapped on the medium one; each moved
  the queue on. A tap elsewhere opens the thread (`threadbear://thread/<id>`).
  What an ask says and its command are marked `privacySensitive`, for the
  system to blank on a locked phone; the simulator has no passcode, so
  that blanking has not been seen, and it needs a look on a real phone
  before this ships. The command isn't scrubbed for secrets either: it's
  the same text the thread's own card shows.
- Step 5's pushes, counts only (Will's choice, 13 Dec 2026: a Live
  Activity push can't be sealed to the phone's key). The phone registers
  its activity's push token (`phone:registerActivity`); a thread write that
  moves the counts books `push:glance`, at most one a minute; it sends
  `{ waiting, forLaptop, working, still }` straight to Apple or through
  the relay's new `/activity`, which writes the push itself from checked
  numbers and ids. `still` names the open asks by id so the Lock Screen
  keeps the ask the app last drew while it's still open
  (`QueueGlance.filled`) and blanks it when it isn't. The backend and the
  phone count the same way on `shared/cases/queue-counts.json` (17 cases).
  Tested: `runner/test/unit/glance.test.ts` (13), three more in
  `relay-clear.test.ts`, `QueueGlanceTests` (11), both type checks, and in
  the simulator a played push (`-ThreadbearGlancePush kept|moved`) kept the
  ask under a new count and dropped it when answered elsewhere.
  docs/convex-backend.md, "The queue on the Lock Screen".
- Reading the posture from the hardware (14 Dec 2026, Xcode 27.2):
  `PostureReader` behind the whole app takes the hinge from
  `UIHingeInteraction` (called with the hinge as it is, and with none on a
  phone that has none) and the fold from `reservedRegions(kind: .division)`,
  and `Posture(hinge:fold:)` turns them into plain, closed, laptop or flat
  (`PostureTests`). The launch flag still wins. On the Duo simulator, shut,
  the app showed the closed screen's queue with no flag. The answer pad's
  halves are an `ArrangementView` with `.split` when the posture is the
  hardware's, and the drawn half-and-half when a flag named it;
  `-ThreadbearArrange` with the flag uses the arrangement anyway, which on
  the shut Duo simulator drew the ask above the keys. The signatures were
  read from the 27.2 SDK's own interface files, not Apple's web pages.
- `desktop/`: `cargo fmt --check` and clippy with `-D warnings` pass with
  the sidebar's laptop mark.

Written, not run:
- Android kit: `size` and `forLaptopAt` decoded (`Models.kt`,
  `WireRowsTest.kt`). No button there yet.
- The desktop spec in `features/inbox.feature`, with its steps and
  `mock.forLaptop`.
- `./check.sh` has not been run on any of it.

Not started:
- The pad doesn't show an ask's links (See the preview), and a permission
  takes no note.
- The Duo opened has been seen in one pose only: the simulator opened by
  hand in Device Hub to the laptop pose (14 Dec 2026), where the app, with
  no flag, drew the answer pad with the ask above the fold and the keys
  below, and a scripted run answered three questions, a permission and a
  choice on it. Held as a book and laid flat are untried, and nothing can
  open or close the simulator's fold by script (`simctl` has no command
  for it, XCUITest has no hinge API), so each pose needs a person at
  Device Hub. On that simulator the inner screen is `--display=3` and the
  outer `--display=1`.
- The app now needs Xcode 27.1 or later to build (`ArrangementView` and
  the hinge aren't in older SDKs); it still runs on iOS 18. This Mac's
  default is still Xcode 26.5: builds here set `DEVELOPER_DIR` to 27.2.
- The outer screen keeps a column down its right side for the clock and
  status, so the closed screen is narrower than the mockups drew.
- An answer sent from the queue isn't followed until the runner takes it,
  as the thread's own screen does (`WaitingSends`): the ask just leaves.
  The same from the pad.
- The website's and Android's mark (`look.for_laptop` says Not yet for both
  in `runner/src/draw-parity.ts`; flip each as it's drawn).
- A relayed `threads.update` with `forLaptop` (the desktop changing another
  runner's thread) is refused as unsupported: nothing on the desktop sets
  the mark yet, it only draws it.
- Step 5's pushes are written but have never met Apple: no real Live
  Activity push has been sent or received (that takes an Apple key and a
  signed build on a phone), and `push:glance` itself, the part that talks
  to Apple or the relay, has no test. Mike's relay has to be deployed with
  `/activity` before a backend without its own key sends any. No push
  starts an activity: one starts with the app in front.
- Signing (14 Dec 2026): the team, bundle id and App Group are build
  settings (`ios/Config/Identity.xcconfig`), so a local file switches all
  three for the app and both extensions without touching what goes
  upstream; `ios/scripts/appstore-upload.sh` reads them and uploads with
  Xcode's signed-in account when there's no API key. A Release build for a
  device was checked unsigned: the three bundles carry the same version
  and build number, the group, and the widgets' own privacy manifest. No
  signed archive or upload has been made: that needs Will's account.
- Step 6, apart from the guide's two paragraphs on For laptop and the
  widgets (docs/guide.md, "Your phone and a browser"): the Duo's two
  screens aren't in the guide while only a launch flag shows them; no
  stories; the changelog is Mike's release thread's, not a fork's.
- The branch is 8 commits behind upstream's main; bring that in through
  docs/bringing-in-updates.md, not a plain merge.
