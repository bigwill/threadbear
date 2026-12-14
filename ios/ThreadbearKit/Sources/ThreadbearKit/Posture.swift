import Foundation

/// How the phone is held, which picks the screen
/// (docs/iphone-duo-design/README.md): an ordinary iPhone is `plain` and
/// keeps today's screens; a Duo is `closed` on its outer screen (the queue
/// of asks, one at a time), and `laptop` or `flat` opened (the answer pad,
/// either side of the fold or stacked).
///
/// On a Duo the hinge says shut or open, and the fold's own frame says how
/// it's held open (iOS 27.1: `UIHingeInteraction`, `reservedRegions(kind:
/// .division)`; the app reads them in `PostureReader`). Apple gives no
/// "laptop" state: it's a fold in the way that's wider than it is tall.
/// `-ThreadbearPosture <name>` names one instead, which is how every screen
/// is shot without a Duo.
public enum Posture: String, Sendable, CaseIterable {
    case plain, closed, laptop, flat

    /// `-ThreadbearPosture closed` among the launch arguments; plain with
    /// none, or with a name this build doesn't know.
    public init(launchArguments args: [String]) {
        guard let i = args.firstIndex(of: "-ThreadbearPosture"), i + 1 < args.count,
              let named = Posture(rawValue: args[i + 1]) else { self = .plain; return }
        self = named
    }

    /// The posture the launch flag names, nil with none or one this build
    /// doesn't know: then the hardware says.
    public static func named(launchArguments args: [String]) -> Posture? {
        guard let i = args.firstIndex(of: "-ThreadbearPosture"), i + 1 < args.count else { return nil }
        return Posture(rawValue: args[i + 1])
    }

    /// What the hinge says of itself (`UIHinge.Status`).
    public enum Hinge: Sendable { case closed, partlyOpen, fullyOpen, unknown }

    /// The fold while it's in the way of the screen: its frame's size.
    public struct Fold: Sendable, Equatable {
        public var width: Double
        public var height: Double
        public init(width: Double, height: Double) {
            self.width = width
            self.height = height
        }
    }

    /// From the hardware. No hinge is an ordinary iPhone. A Duo shut shows
    /// its outer screen. Open, it's `laptop` while the fold is in the way
    /// and runs side to side, else `flat` (held as a book, or laid flat,
    /// when nothing is reserved for the fold).
    public init(hinge: Hinge?, fold: Fold?) {
        guard let hinge else { self = .plain; return }
        if hinge == .closed { self = .closed; return }
        if let fold, fold.width > fold.height, fold.width > 0 { self = .laptop } else { self = .flat }
    }

    /// The Duo's own screens, in place of the inbox.
    public var showsQueue: Bool { self != .plain }
}
