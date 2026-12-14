import SwiftUI
import ThreadbearKit

/// Reads how a Duo is held, for `AppModel.posture`
/// (docs/iphone-duo-design/README.md, "What the SDK says"): the hinge for
/// shut or open, and the fold's reserved region for whether it's in the
/// way and which way it runs. Behind the whole app, drawing nothing. An
/// iPhone with no hinge, or iOS before 27.1, never hears from either and
/// stays plain.
///
/// Apple says not to lay out from the hinge's angle, and this doesn't: the
/// hinge only says which of the Duo's two screens is showing. Where things
/// go on the open screen is the fold's own frame (`ArrangementView` in
/// AnswerPadView).
struct PostureReader: View {
    @Environment(AppModel.self) private var model
    @State private var hinge: Posture.Hinge?
    @State private var fold: Posture.Fold?

    var body: some View {
        Group {
            if #available(iOS 27.1, *) {
                GeometryReader { proxy in
                    let seen = Self.fold(in: proxy)
                    Color.clear
                        .onChange(of: seen, initial: true) { _, now in fold = now }
                }
                .background(HingeWatcher { hinge = $0 })
            } else {
                Color.clear
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: Posture(hinge: hinge, fold: fold), initial: true) { _, posture in
            model.hardwarePosture = posture
        }
    }

    /// The fold, while it's in the way: an active division region.
    @available(iOS 27.1, *)
    private static func fold(in proxy: GeometryProxy) -> Posture.Fold? {
        guard let region = proxy.reservedRegions(kind: .division).first(where: \.isActive) else { return nil }
        return Posture.Fold(width: region.frame.width, height: region.frame.height)
    }
}

/// UIKit's hinge interaction, which is called with the hinge as it is when
/// added and on each change after, and with none on a phone that has none.
@available(iOS 27.1, *)
private struct HingeWatcher: UIViewRepresentable {
    var changed: (Posture.Hinge?) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.addInteraction(UIHingeInteraction { _, update in
            changed(update.hinge.map { hinge in
                switch hinge.status {
                case .closed: .closed
                case .partiallyOpen: .partlyOpen
                case .fullyOpen: .fullyOpen
                default: .unknown
                }
            })
        })
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
