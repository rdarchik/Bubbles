import Foundation

/// Bubbles: the apps of the "+" menu, inline bots (`@pic cat`) that stand under the menu's own items until the user
/// moves them. The list is edited in Settings ▸ Bubbles ▸ Chats, the order also by dragging in the menu itself.
public struct BubblesInlineApp: Equatable {
    /// The bot's username, without "@", lowercase.
    public let username: String
    /// The bot's own name; nil for the preset apps, which are named in the app's language.
    public let title: String?

    public init(username: String, title: String?) {
        self.username = username.lowercased()
        self.title = title
    }

    private static let menuPrefix = "app:"

    /// How the app is called in the saved order of the menu.
    public var menuId: String {
        return BubblesInlineApp.menuPrefix + self.username
    }

    public func displayTitle(languageCode: String) -> String {
        if let title = self.title, !title.isEmpty {
            return title
        }
        switch self.username {
        case "pic":
            return BubblesChatLock.localized(languageCode, "Картинки", "Картинки", "Images")
        case "gif":
            return "GIF"
        case "youtube":
            return "YouTube"
        case "wiki":
            return BubblesChatLock.localized(languageCode, "Википедия", "Вікіпедія", "Wikipedia")
        case "music":
            return BubblesChatLock.localized(languageCode, "Классика", "Класика", "Classical")
        default:
            return "@" + self.username
        }
    }
}

public enum BubblesInlineApps {
    public static let didChangeNotification = Notification.Name("BubblesInlineAppsDidChange")
    public static let maxCount = 20

    private static let key = "bubbles.inlineApps"

    /// Checked to answer in any chat; each belongs to Telegram.
    public static let defaults: [BubblesInlineApp] = ["pic", "gif", "youtube", "wiki", "music"].map { BubblesInlineApp(username: $0, title: nil) }

    public static var list: [BubblesInlineApp] {
        get {
            guard let stored = UserDefaults.standard.array(forKey: key) as? [[String: String]] else {
                return defaults
            }
            return stored.compactMap { item in
                guard let username = item["username"], !username.isEmpty else {
                    return nil
                }
                return BubblesInlineApp(username: username, title: item["title"])
            }
        }
        set {
            UserDefaults.standard.set(newValue.map { app -> [String: String] in
                var item = ["username": app.username]
                item["title"] = app.title
                return item
            }, forKey: key)
            // The menu's saved order follows: apps gone from the list leave it, the others share out the apps' places.
            let ids = newValue.map(\.menuId)
            let known = Set(ids)
            let order = BubblesTabSettings.attachMenuOrder.filter { !$0.hasPrefix("app:") || known.contains($0) }
            let placed = Set(order)
            var remaining = ids.filter { placed.contains($0) }[...]
            BubblesTabSettings.attachMenuOrder = order.map { known.contains($0) ? (remaining.popFirst() ?? $0) : $0 }
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    public static var isDefault: Bool {
        return list == defaults
    }

    public static func reset() {
        list = defaults
    }

    /// "@Pic", "pic" and "https://t.me/pic" as "pic"; nil where there is no username.
    public static func username(from input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for prefix in ["https://", "http://", "t.me/", "telegram.me/", "@"] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        text = String(text.prefix(while: { $0 != "/" && $0 != "?" && $0 != " " }))
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_")
        guard text.count >= 3, text.count <= 32, text.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return text
    }
}
