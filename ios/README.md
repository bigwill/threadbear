# Threadbear for iPhone

The phone side of Threadbear: the inbox, a thread's last messages, replies
(typed, with photos taken or chosen), approvals, questions and secrets
(sealed to the runner's key before they leave the phone, so the mirror only
carries ciphertext: `ThreadbearKit/.../Secrets.swift`), Hibernate and the Den, new
threads, sharing a thread by link (`ShareThreadSheet.swift`, `ThreadSharing`) and push. It reads the Convex mirror the runner writes
(`docs/convex-backend.md`, `convex/phone.ts`) and never talks to the runner
directly, so it works with the Mac asleep: whatever you send waits in
`commands` until the runner is back.

- `ThreadbearKit/`: the rows, the inbox order (same rules as the Mac
  sidebar), the Convex transport, a `FakeBackend` with sample data. `swift
  test` runs on the Mac, and `./check.sh` runs it whenever `ios/` changed.
- `ThreadbearWidgets/` is the widget extension: the Home Screen and Lock
  Screen widget (`QueueWidget.swift`) and the Lock Screen activity with its
  Dynamic Island (`QueueLiveActivity.swift`). Both draw a `QueueGlance`
  (`ThreadbearKit`, `QueueGlanceTests`): how much is waiting, the ask in
  front with up to three answers when a tap can answer it, and what's for
  the laptop and working as counts. The app keeps them current
  (`Threadbear/QueueGlancing.swift`): it leaves the glance in the app
  group's defaults for the widgets and starts the activity when something
  is waiting, updates it, and ends it when nothing is waiting or working.
  `Glance/` holds what both targets compile: the store, the activity's
  type and `QueueAnswerIntent`, the answer buttons' intent, which the
  system runs in the app and only on an unlocked phone. With the app
  closed the widgets show what it last saw, and the activity's counts are
  kept current by the backend's push (`phone:registerActivity` with the
  activity's token; docs/convex-backend.md, "The queue on the Lock
  Screen"), which carries numbers and ids only: the view puts back the ask
  the app last drew while the push says it's still open
  (`QueueGlance.filled`). `-ThreadbearGlancePush kept|moved` (debug builds)
  plays such a push five seconds after launch, as the simulator takes none. To see
  them in the simulator, launch with `-ThreadbearFake`, go Home, and lock
  it; the widget is "Waiting on you" in the gallery.
- On an iPhone Duo the hinge and the fold pick the screen
  (`Threadbear/PostureReader.swift`, `ThreadbearKit/Posture.swift`,
  docs/iphone-duo-design/README.md): shut, the queue of asks
  (`ClosedQueueView`); open, the answer pad (`AnswerPadView`), its two
  parts placed by `ArrangementView`. Any other iPhone keeps the inbox.
  These need Xcode 27.1 or later to build. `-ThreadbearPosture
  closed|laptop|flat` names a posture on any simulator, and with
  `-ThreadbearArrange` the pad uses the system's arrangement there too. A
  Duo simulator needs its own runtime: `xcrun simctl create "<name>"
  com.apple.CoreSimulator.SimDeviceType.iPhone-Duo
  com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4`, then
  `SIM_NAME="<name>" scripts/sim.sh boot`. It starts shut, with only the
  outer screen lit (`simctl io <id> screenshot --display=1`); opening it is
  a button in Device Hub.
- Every mic tap goes through `Threadbear/MicTap.swift`, which waits for the
  mic's format to settle (a tap too early crashed dictation);
  `MicTapTests` fails on an `installTap` anywhere else.
- The rows look like the Mac sidebar's (`Threadbear/Look.swift`): the
  project's tile with its picture (from `phone:projects`, backend API 5,
  fetched once and kept in `ProjectPictures`), its symbol or first
  letter, a second tile's edge behind it for a thread in two projects, the
  unread dot or done tick in the gutter, the status in the Mac's colours
  (accent while working, orange for Needs you, red for Failed) and the
  same section headings. The accent is the system blue the Mac's accent
  is.
- The mic on new threads and replies (`Threadbear/Dictation.swift`,
  `DictateButton.swift`) uses Apple's speech
  recognition or Whisper, asked on the first tap (Settings › Dictation
  after). Whisper is whisper.cpp's prebuilt framework (`WhisperBinary/`,
  the release Voice Type on the Mac runs) with large-v3-turbo q8_0, an
  874 MB background download into Application Support
  (`Threadbear/Whisper/`), on the GPU. It records while listening and types
  it all out on stop; Apple's fills in until the download's done. Whisper gets a
  word list as its prompt, as Voice Type does ("Convex, Claude."):
  `DictationWords` has defaults, Settings › Dictation › Words edits them,
  and `-ThreadbearAddWords "A, B"` at launch adds some. What Whisper makes
  up over a pause before the mic's tapped off ("Thank you.", "Okay.") is
  dropped, as Voice Type does (`ThreadbearKit/.../MadeUpWords.swift`). Debug builds take `-WhisperTestWAV
  <path>` to transcribe a file at launch and print it (the simulator runs
  it on the CPU, as its Metal can't map the model: about 50 s a clip).
- `Threadbear/`: the SwiftUI app. iOS 18, so the XS Max runs it too.
- `scripts/sim-shots.sh [dir] [--dark]`: screenshots on sample data in the
  simulator (`-ThreadbearFake`, `-ThreadbearOpen <threadId>`,
  `-ThreadbearCompose <text>`, `-ThreadbearSearch <text>`, `-ThreadbearLong` for a very long thread, "long", `-ThreadbearSecret` for one waiting on a secret card, "secret", `-ThreadbearCode` for replies with sql, ts, bash, diff, python, yaml and untagged code blocks, coloured by language (`CodeHighlighter`), "code", `-ThreadbearShortInbox` for one row in the inbox and one of each put away, `-ThreadbearEmptyInbox` for none, `-ThreadbearFinishSoon` for the running thread's turn to end after 14 s, `-ThreadbearNewReply <text> -ThreadbearNewTurn <seconds>` for what a new thread's first turn says and how long it works (for filming one), `-ThreadbearRunnersAwake` with `-ThreadbearRunners` for the MacBook Pro online too, `-ThreadbearClip <text>` to play starting a thread with it (New thread, the words typing in, Start), printing `CLIP <step> <time>` for each step, `-ThreadbearManyThreads` for a long inbox with more starred and running too, `-ThreadbearScrollTo <threadId>` to start with the inbox scrolled to that row (with `-foldedSections "(hibernating,archived)"` for Running open: the headings sticking), `-ThreadbearSlowAnswers` for answers to cards to take 3 s to land, `-ThreadbearRefuseAnswers` for them then to be refused, `-ThreadbearShare` with `-ThreadbearOpen` for that thread shared and its share sheet open, "share", `-ThreadbearProject <projectId>` for a project's sheet open, "project", `-ThreadbearForLaptop <threadId,...>` for those threads sent to the laptop, `-ThreadbearPosture closed` for the iPhone Duo's closed screen, its queue of asks, and `-ThreadbearPosture laptop` for it opened, the answer pad, with `-ThreadbearQueueFront <threadId>` for that ask in front, `-ThreadbearQuestions` for a thread asking three questions, "questions", and `-ThreadbearEmptyInbox` for nothing waiting), on a 6.9" iPhone, so they're App Store sized.
- `scripts/sim.sh [boot|stop]`: this worktree's own simulator, for
  `sim-shots.sh` and any repro of your own. It prints the id; use that
  rather than picking a simulator from `simctl list`, which may be another
  thread's (on 1 Nov one thread installed over another's repro and shut it
  down, and nothing said so), and `stop` it when you're done. It refuses to
  boot a third.
- `appstore/` and `scripts/appstore-*`: the App Store listing and release,
  in `appstore/RELEASE.md`.
- `scripts/install-phone.sh`: build, install over wifi, launch. After
  landing an `ios/` change, an agent in Mike's copy tries to install it on
  his phone itself, without asking, so he always has the latest. It's the
  only way his phone gets builds: no TestFlight (Mike, 22 Nov: a nightly
  TestFlight build replaced an agent's install and confused things):
  `taskpolicy -b ios/scripts/install-phone.sh` from the landed commit. It
  takes ten minutes or more, so run it in the background, and don't
  `tb land` or rebase while it builds: files changing under the compile
  broke the first try. Say in the reply that it's installed, or why it
  couldn't be (the phone off the wifi, asleep, or needing a restart for
  "cryptexd"). "Unable to launch ... could not be unlocked" at the end is
  fine: it's installed, just not opened. That's his own phone only:
  uploading to App Store Connect still needs him to ask.
- `scripts/make-icon.swift`: the icon, from the same mascot as the Mac's.

## The demo

"Look around with sample threads", at the bottom of the pair screen, runs
the app on `FakeBackend`'s made-up threads, on the phone only. It's how App
Review sees the app working without a token into anyone's deployment, so
the sample data must never name Mike's own projects or machines
(`sampleDataHasNothingPersonal`). The menu and Settings have "Leave the
demo", back to pairing. It isn't remembered across launches.

## Under your own Apple account

The team, bundle id and App Group are build settings
(`Config/Identity.xcconfig`, Mike's by default). To build and ship it as
your own, put yours in `Config/Identity.local.xcconfig`, which git ignores:

    THREADBEAR_TEAM = ABCDE12345
    THREADBEAR_BUNDLE_ID = com.example.threadbear
    THREADBEAR_APP_GROUP = group.com.example.threadbear

Then, once: sign Xcode in to that account (Xcode > Settings > Accounts),
register the App Group for the app and its two extensions in the developer
account if automatic signing doesn't, and make the app in App Store Connect
under that bundle id. `UPLOAD=1 scripts/appstore-upload.sh` archives,
signs and uploads a TestFlight build with Xcode's account (or an App Store
Connect API key, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `KEY_DIR`). Crash reports
and their debug symbols only go to Sentry from Mike's bundle id. For
notifications and the Lock Screen activity's pushes, the Convex deployment
the phone pairs with needs your own Apple push key, with `APNS_TOPIC` set
to your bundle id: Mike's relay only reaches his app.

## Signing from the background

A build an agent runs isn't in your desktop session, so the login keychain
stays locked to it and signing fails with `errSecInternalComponent`. The
build scripts sign instead with a keychain of their own when there is one
(`scripts/signing-keychain.sh`): `~/Library/Keychains/threadbear-signing.keychain-db`,
unlocked with the password in `~/.config/threadbear/signing-keychain-pass`.
Make it once, in Terminal yourself, so no password passes through an agent:

    mkdir -p ~/.config/threadbear && chmod 700 ~/.config/threadbear
    openssl rand -base64 24 > ~/.config/threadbear/signing-keychain-pass && chmod 600 ~/.config/threadbear/signing-keychain-pass
    security create-keychain -p "$(cat ~/.config/threadbear/signing-keychain-pass)" threadbear-signing.keychain-db
    security set-keychain-settings threadbear-signing.keychain-db

Export the Apple Development certificate Xcode made from Keychain Access
(login, My Certificates, Export, as a .p12), then:

    security import ~/Desktop/dev.p12 -k threadbear-signing.keychain-db -T /usr/bin/codesign -T /usr/bin/security
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$(cat ~/.config/threadbear/signing-keychain-pass)" threadbear-signing.keychain-db
    security list-keychains -d user -s login.keychain-db threadbear-signing.keychain-db
    rm ~/Desktop/dev.p12

It holds only that development certificate: whatever can read the password
file can sign as you with it, nothing more. The App Store copy is signed by
Apple's cloud signing at export, with no key on the Mac.

## Pairing

The phone carries a phone token (`convex/tokens.ts`), never the runner key.
The Mac app pairs it: Settings › Phone & browser › "Show the code" shows
the pairing QR code, which holds no token (Daybreak finding 127, 15 Nov
2026). It's `TBPAIR1_` and the base64url of
`url=<https://….convex.cloud>&code=<tbp_…>&key=<runnerId>:<key>`: not a
link, so no app can claim it, with a code that works once for ten minutes.
Scan the code (`PairView`) reads it and trades the code for a token with
`tokens:claim` (docs/protocol/moves.md "Devices"). The `key` is the runner's
secret-box key, without which the phone pairs but won't answer secret
cards (docs/protocol/threads.md, "Trusting the key"). The same tab lists paired
phones with Revoke.

By hand, `swift ios/scripts/pair-qr.swift` makes a code with `npx convex
run tokens:issueCode` and draws it the same way, never printing it or
leaving the image on disk. Scan it with the app's Scan the code, or paste
it ("Paste a pairing code"). The app never takes an older
`threadbear://pair?url=…&token=…` link, from anywhere: any app can register
the threadbear scheme, so that token may have reached another app first.
Never route a pairing token through the Mac clipboard. The app checks the token with `phone:me` before
keeping it, in the Keychain keyed by deployment. Debug builds also take
`http://127.0.0.1:3210`, the local `npx convex dev` backend, for the
simulator.

## Push

`phone:registerDevice` with the APNs token. Builds from `install-phone.sh`
are development-signed, so they're `sandbox`; App Store builds (Release,
`THREADBEAR_APS_ENVIRONMENT = production`) are `production`. In 1.0 the
pushes come straight from the paired deployment with Mike's key
(`convex/push.ts`); the relay in docs/setup-and-updates.md 2.4 is later. Tapping a notification opens
its `threadId`.
