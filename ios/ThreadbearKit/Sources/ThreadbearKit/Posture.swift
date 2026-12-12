import Foundation

/// How the phone is held, which picks the screen
/// (docs/iphone-duo-design/README.md): an ordinary iPhone is `plain` and
/// keeps today's screens; a Duo is `closed` on its outer screen (the queue
/// of asks, one at a time), and `laptop` or `flat` opened (the answer pad,
/// either side of the fold or stacked).
///
/// Nothing reads the hardware yet: the fold's APIs need the iOS 27.1 SDK,
/// and the outer screen is only compact width, as any iPhone is. Until then
/// `-ThreadbearPosture <name>` sets it, which is also how every screen is
/// shot without a Duo.
public enum Posture: String, Sendable, CaseIterable {
    case plain, closed, laptop, flat

    /// `-ThreadbearPosture closed` among the launch arguments; plain with
    /// none, or with a name this build doesn't know.
    public init(launchArguments args: [String]) {
        guard let i = args.firstIndex(of: "-ThreadbearPosture"), i + 1 < args.count,
              let named = Posture(rawValue: args[i + 1]) else { self = .plain; return }
        self = named
    }

    /// The Duo's own screens, in place of the inbox.
    public var showsQueue: Bool { self != .plain }
}
