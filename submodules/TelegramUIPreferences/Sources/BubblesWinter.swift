import Foundation

/// Bubbles: the winter extras (snow in chats, the snowy app icon, winter gradients). All of them are opt-in and seasonal:
/// from 20 December to 10 January, by the device's date, every year. Outside the season nothing of it shows.
public enum BubblesWinter {
    /// The alternate icon's name: `Telegram-iOS/BubblesWinter.icon`.
    public static let iconName = "BubblesWinter"

    public static var isSeason: Bool {
        #if DEBUG
        // For checking the other half of the year: BUBBLES_WINTER=0 or 1.
        if let value = ProcessInfo.processInfo.environment["BUBBLES_WINTER"] {
            return value == "1"
        }
        #endif
        return self.isSeason(date: Date(), calendar: Calendar(identifier: .gregorian))
    }

    public static func isSeason(date: Date, calendar: Calendar) -> Bool {
        let components = calendar.dateComponents([.month, .day], from: date)
        guard let month = components.month, let day = components.day else {
            return false
        }
        return (month == 12 && day >= 20) || (month == 1 && day <= 10)
    }

    /// Whether chats show falling snow now: the switch, in season.
    public static var showsSnow: Bool {
        return BubblesTabSettings.winterSnow && self.isSeason
    }
}
