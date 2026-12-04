import Foundation

/// Bubbles: which optional tabs the root tab bar shows. The Calls tab is Telegram's own setting
/// (`CallListSettings.showTab`); the Contacts tab is Bubbles' own and lives here, on the device.
public enum BubblesTabSettings {
    public static let didChangeNotification = Notification.Name("BubblesTabSettingsDidChange")

    private static let showContactsTabKey = "bubbles.showContactsTab"

    public static var showContactsTab: Bool {
        get {
            return UserDefaults.standard.object(forKey: showContactsTabKey) as? Bool ?? true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: showContactsTabKey)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }
}
