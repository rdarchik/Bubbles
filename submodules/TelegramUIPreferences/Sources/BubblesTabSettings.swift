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

    private static let showFolderTabsKey = "bubbles.showFolderTabs"

    /// Whether the chat list shows Telegram's folder tabs above the chats. Off by default: folders switch from the
    /// filter button's menu at the top right, as in Messages.
    public static var showFolderTabs: Bool {
        get {
            return UserDefaults.standard.object(forKey: showFolderTabsKey) as? Bool ?? false
        }
        set {
            UserDefaults.standard.set(newValue, forKey: showFolderTabsKey)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }
}
