import SwiftUI
import WidgetKit

/// The Home Screen and Lock Screen widgets and the Lock Screen activity
/// (docs/iphone-duo-design/README.md, "Lock Screen Live Activity and Home
/// Screen widgets"). All three draw the queue the app last left in the app
/// group (`GlanceStore`), or the activity's own state.
@main
struct ThreadbearWidgets: WidgetBundle {
    var body: some Widget {
        QueueWidget()
        QueueLiveActivity()
    }
}
