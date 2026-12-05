import Foundation

/// Bubbles: the reactions a message's long-press row leads with, in the user's order (Settings ▸ Bubbles ▸ Reactions).
/// Builtin Telegram reactions, stored without U+FE0F as Telegram stores `MessageReaction.Reaction.builtin`. Kept on this
/// device. The idea and the editor follow Ghostgram's "custom recent reactions".
public enum BubblesTapbackReactions {
    public static let didChangeNotification = Notification.Name("BubblesTapbackReactionsDidChange")

    /// Messages' tapbacks as the nearest Telegram reactions: heart, thumbs up and down, haha, emphasis, question.
    public static let defaultList: [String] = ["❤", "👍", "👎", "🤣", "🤯", "🤔"]

    public static let maxCount = 12

    private static let key = "bubbles.tapbackReactions"

    public static func normalized(_ value: String) -> String {
        return value.replacingOccurrences(of: "\u{FE0F}", with: "")
    }

    public static var list: [String] {
        get {
            guard let stored = UserDefaults.standard.array(forKey: key) as? [String] else {
                return defaultList
            }
            return stored
        }
        set {
            var result: [String] = []
            for value in newValue {
                let value = normalized(value)
                if !value.isEmpty && !result.contains(value) && result.count < maxCount {
                    result.append(value)
                }
            }
            UserDefaults.standard.set(result, forKey: key)
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    public static var isDefault: Bool {
        return UserDefaults.standard.array(forKey: key) == nil
    }

    public static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }
}
