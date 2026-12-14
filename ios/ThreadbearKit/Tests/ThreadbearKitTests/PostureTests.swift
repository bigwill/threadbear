import Testing
@testable import ThreadbearKit

/// The posture: read from the hinge and the fold on a Duo, or named by
/// `-ThreadbearPosture` (docs/iphone-duo-design/README.md).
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

    @Test func aPhoneWithNoHingeIsPlain() {
        #expect(Posture(hinge: nil, fold: nil) == .plain)
        // A fold with no hinge to go with it isn't a Duo's.
        #expect(Posture(hinge: nil, fold: Posture.Fold(width: 600, height: 20)) == .plain)
    }

    @Test func aDuoShutIsClosedWhateverElseItSays() {
        #expect(Posture(hinge: .closed, fold: nil) == .closed)
        #expect(Posture(hinge: .closed, fold: Posture.Fold(width: 600, height: 20)) == .closed)
    }

    @Test func aDuoOpenIsLaptopOnlyAcrossAFoldWiderThanTall() {
        #expect(Posture(hinge: .partlyOpen, fold: Posture.Fold(width: 669, height: 24)) == .laptop)
        // Held like a book, the fold runs top to bottom.
        #expect(Posture(hinge: .partlyOpen, fold: Posture.Fold(width: 24, height: 951)) == .flat)
        // Flat on a table the fold isn't in the way, so nothing is reserved.
        #expect(Posture(hinge: .fullyOpen, fold: nil) == .flat)
        #expect(Posture(hinge: .unknown, fold: nil) == .flat)
        #expect(Posture(hinge: .partlyOpen, fold: Posture.Fold(width: 0, height: 0)) == .flat)
    }

    @Test func theLaunchFlagWinsOverTheHardware() {
        let named = Posture.named(launchArguments: ["app", "-ThreadbearPosture", "closed"])
        #expect(named == .closed)
        #expect(Posture.named(launchArguments: ["app"]) == nil)
        #expect(Posture.named(launchArguments: ["app", "-ThreadbearPosture", "sideways"]) == nil)
    }
}
