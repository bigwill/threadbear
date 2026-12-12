import Testing
@testable import ThreadbearKit

/// `-ThreadbearPosture`, the only thing that sets the posture until the
/// fold's APIs can be built (docs/iphone-duo-design/README.md).
@Suite struct PostureTests {
    @Test func theLaunchFlagNamesIt() {
        #expect(Posture(launchArguments: ["app", "-ThreadbearPosture", "closed"]) == .closed)
        #expect(Posture(launchArguments: ["app", "-ThreadbearFake", "-ThreadbearPosture", "laptop"]) == .laptop)
    }

    @Test func anOrdinaryPhoneIsPlain() {
        #expect(Posture(launchArguments: ["app"]) == .plain)
        #expect(Posture(launchArguments: ["app", "-ThreadbearPosture"]) == .plain)
        #expect(Posture(launchArguments: ["app", "-ThreadbearPosture", "sideways"]) == .plain)
        #expect(!Posture.plain.showsQueue)
        #expect(Posture.closed.showsQueue)
    }
}
