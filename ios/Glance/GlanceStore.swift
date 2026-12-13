import Foundation
import ThreadbearKit

/// Where the app leaves the queue for the widgets to read: the app group's
/// defaults (the same group the notification extension shares).
nonisolated enum GlanceStore {
    private static let key = "queueGlance"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: PushKeyStore.accessGroup) }

    static func load() -> QueueGlance {
        guard let data = defaults?.data(forKey: key), let glance = try? JSONDecoder().decode(QueueGlance.self, from: data) else { return QueueGlance() }
        return glance
    }

    /// False when it's what was already there, so nothing is redrawn for it.
    @discardableResult static func save(_ glance: QueueGlance) -> Bool {
        guard glance != load(), let data = try? JSONEncoder().encode(glance) else { return false }
        defaults?.set(data, forKey: key)
        return true
    }
}
