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

    private static func flag(_ key: String, default value: Bool) -> Bool {
        return UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }

    private static func setFlag(_ key: String, _ value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    /// The "+" menu's items in the order the user dragged them into, by name; empty until then.
    public static var attachMenuOrder: [String] {
        get { return UserDefaults.standard.stringArray(forKey: "bubbles.attachMenuOrder") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "bubbles.attachMenuOrder") }
    }

    /// How much the screen behind a message's context menu (long press) is blurred, 0...1. At 0 the screen
    /// only dims, 1 is Telegram's full blur; a light blur by default.
    public static var contextMenuBlur: Double {
        get { return min(1.0, max(0.0, UserDefaults.standard.object(forKey: "bubbles.contextMenuBlur") as? Double ?? 0.3)) }
        set {
            UserDefaults.standard.set(min(1.0, max(0.0, newValue)), forKey: "bubbles.contextMenuBlur")
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// Voice messages from media: the mic button gets a third mode (after voice and video) whose press offers a
    /// video from the gallery or a file, sent as a voice message with its sound. Off by default.
    public static var mediaVoice: Bool {
        get { return flag("bubbles.mediaVoice", default: false) }
        set { setFlag("bubbles.mediaVoice", newValue) }
    }

    /// A double tap on your own message opens it for editing instead of adding the default reaction. Off by default.
    public static var doubleTapEdit: Bool {
        get { return flag("bubbles.doubleTapEdit", default: false) }
        set { setFlag("bubbles.doubleTapEdit", newValue) }
    }

    /// A row of formatting buttons (bold, italic, …, link) under the chat's text field while it is focused, as in
    /// Ghostgram. Off by default.
    public static var formattingToolbar: Bool {
        get { return flag("bubbles.formattingToolbar", default: false) }
        set { setFlag("bubbles.formattingToolbar", newValue) }
    }

    /// Message times show seconds (12:03:45), in the bubble and in the swipe-left time column. Off by default.
    /// The key is read directly by modules that do not link this one.
    public static var messageSeconds: Bool {
        get { return flag("bubbles.messageSeconds", default: false) }
        set { setFlag("bubbles.messageSeconds", newValue) }
    }

    /// A button beside received photos and videos that saves them to the photo library, as in Messages. On by default.
    /// The key is read directly by modules that do not link this one.
    public static var saveMediaButton: Bool {
        get { return flag("bubbles.saveMediaButton", default: true) }
        set { setFlag("bubbles.saveMediaButton", newValue) }
    }

    /// In group chats the avatar beside incoming bubbles is smaller (28 pt) and stands level with the bubble's bottom,
    /// as in Messages. Off by default. The key is read directly by modules that do not link this one.
    /// Bubbles lag on a spring while the chat scrolls, as in Messages. On by default.
    public static var springyBubbles: Bool {
        get { return flag("bubbles.springyBubbles", default: true) }
        set { setFlag("bubbles.springyBubbles", newValue) }
    }

    public static var compactGroupAvatars: Bool {
        get { return flag("bubbles.compactGroupAvatars", default: false) }
        set { setFlag("bubbles.compactGroupAvatars", newValue) }
    }

    /// Whether a swipe to the right on the chat list opens the story camera (Telegram's story swipe). Off by default;
    /// pulling the list down shows the stories row either way.
    public static var storySwipe: Bool {
        get { return flag("bubbles.storySwipe", default: false) }
        set { setFlag("bubbles.storySwipe", newValue) }
    }

    /// A zoom slider under the round video while it records. Off by default.
    public static var roundVideoZoomSlider: Bool {
        get { return flag("bubbles.roundVideoZoomSlider", default: false) }
        set { setFlag("bubbles.roundVideoZoomSlider", newValue) }
    }

    /// Whether a round video starts with a Memoji in place of the camera's picture. Off by default.
    public static var startRoundVideosWithMemoji: Bool {
        get { return flag("bubbles.startRoundVideosWithMemoji", default: false) }
        set { setFlag("bubbles.startRoundVideosWithMemoji", newValue) }
    }

    /// The live camera tile in the attachment gallery. On by default; off shows a plain camera button instead.
    public static var attachCameraPreview: Bool {
        get { return flag("bubbles.attachCameraPreview", default: true) }
        set { setFlag("bubbles.attachCameraPreview", newValue) }
    }

    /// Telegram's News tab, where the server turns it on. On by default; off hides it (and brings Contacts back).
    public static var showNewsTab: Bool {
        get { return flag("bubbles.showNewsTab", default: true) }
        set { setFlag("bubbles.showNewsTab", newValue) }
    }

    /// Hides the account's own phone number where the app shows it to its owner: the Settings header, the own
    /// profile and Settings' Phone Number row (for screenshots and screen sharing). Others see it per Telegram's
    /// privacy setting, which this does not change. Off by default.
    public static var hideMyPhoneNumber: Bool {
        get { return flag("bubbles.hideMyPhoneNumber", default: false) }
        set { setFlag("bubbles.hideMyPhoneNumber", newValue) }
    }

    /// Voice messages are transcribed on the device as soon as they show in a chat, without tapping Transcribe (only
    /// where the device's path runs: no Premium or server needed). Off by default.
    public static var autoTranscribeVoice: Bool {
        get { return flag("bubbles.autoTranscribeVoice", default: false) }
        set { setFlag("bubbles.autoTranscribeVoice", newValue) }
    }

    /// Whole-chat translation (the bar over a chat in another language) without Premium, done on the device by
    /// Apple's translator (iOS 18 and later). On by default.
    public static var freeChatTranslation: Bool {
        get { return flag("bubbles.freeChatTranslation", default: true) }
        set { setFlag("bubbles.freeChatTranslation", newValue) }
    }

    /// Voice and round video messages are recorded with the device's own microphone while headphones are connected. Off
    /// by default. `TelegramAudio`, which does not depend on this module, reads the same key
    /// (`bubblesRecordsWithDeviceMicrophone`).
    public static var recordWithDeviceMicrophone: Bool {
        get { return flag("bubbles.recordWithDeviceMicrophone", default: false) }
        set { setFlag("bubbles.recordWithDeviceMicrophone", newValue) }
    }

    /// The system's Messages sounds for a message sent and received in the app, instead of Telegram's. On by default.
    public static var messagesSounds: Bool {
        get { return flag("bubbles.messagesSounds", default: true) }
        set { setFlag("bubbles.messagesSounds", newValue) }
    }

    /// A person's status ("online", "last seen…") always shows under the name in the chat's header. Off by default: it shows
    /// while the header is held, and the green dot on the avatar says who is online.
    public static var alwaysShowStatus: Bool {
        get { return flag("bubbles.alwaysShowStatus", default: false) }
        set { setFlag("bubbles.alwaysShowStatus", newValue) }
    }

    /// The GCONNECT badges beside people's names, as in Ghostgram (`BubblesNickBadge`). On by default; off, nothing is
    /// requested from their server.
    public static var showNickBadges: Bool {
        get { return flag("bubbles.showNickBadges", default: true) }
        set { setFlag("bubbles.showNickBadges", newValue) }
    }

    /// Hides the bar a chat shows when a connected business bot manages it (its name, pause and settings). The bot keeps
    /// answering; the bar only goes from the chat. Off by default.
    public static var hideManagingBotBar: Bool {
        get { return flag("bubbles.hideManagingBotBar", default: false) }
        set { setFlag("bubbles.hideManagingBotBar", newValue) }
    }

    /// The sticker button inside the empty message field. Off by default: Messages has only the microphone there, and
    /// stickers open from the "+" menu. While typing, the emoji button stays.
    public static var stickerButtonInField: Bool {
        get { return flag("bubbles.stickerButtonInField", default: false) }
        set { setFlag("bubbles.stickerButtonInField", newValue) }
    }

    /// Telegram's own gestures: a swipe across the middle of the chat list switches folders (a row's actions open from
    /// the screen's edges), and in a chat a swipe left replies, a swipe right goes back and the times show on a swipe
    /// from the right edge. Off by default: Messages' gestures.
    public static var classicGestures: Bool {
        get { return flag("bubbles.classicGestures", default: false) }
        set { setFlag("bubbles.classicGestures", newValue) }
    }

    /// Telegram's search field over the chats, shown when the list is pulled down, beside the one in the tab bar. Off by
    /// default.
    public static var showTopSearch: Bool {
        get { return flag("bubbles.showTopSearch", default: false) }
        set { setFlag("bubbles.showTopSearch", newValue) }
    }

    /// The account's own card ("My Card") at the top of the chat list, where the search field over the chats would be.
    /// Off by default.
    public static var showMyCard: Bool {
        get { return flag("bubbles.showMyCard", default: false) }
        set { setFlag("bubbles.showMyCard", newValue) }
    }

    /// In groups, with bubbles, the sender's name stands above the bubble, as in Messages, instead of inside it.
    /// On by default.
    public static var namesAboveBubbles: Bool {
        get { return flag("bubbles.namesAboveBubbles", default: true) }
        set { setFlag("bubbles.namesAboveBubbles", newValue) }
    }

    public enum InputPlaceholder: String, CaseIterable {
        case message
        case iMessage
    }

    /// What the empty message field says in private chats and ordinary groups: "Message" (in the app's language, the
    /// default) or "iMessage". Fields with a meaning of their own (a comment, a broadcast, a paid message) keep theirs.
    public static var inputPlaceholder: InputPlaceholder {
        get { return UserDefaults.standard.string(forKey: "bubbles.inputPlaceholder").flatMap(InputPlaceholder.init(rawValue:)) ?? .message }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "bubbles.inputPlaceholder")
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// The sent/read checkmarks beside the time in the chat list. On by default; off leaves only the time, as in
    /// Messages (a message still sending or failed keeps its clock or warning).
    public static var chatListChecks: Bool {
        get { return flag("bubbles.chatListChecks", default: true) }
        set { setFlag("bubbles.chatListChecks", newValue) }
    }

    /// Snow falling in chats, in season (`BubblesWinter`). Off by default.
    public static var winterSnow: Bool {
        get { return flag("bubbles.winterSnow", default: false) }
        set { setFlag("bubbles.winterSnow", newValue) }
    }

    /// The snowy app icon was picked, in season (`BubblesWinter`). Off by default.
    public static var winterIcon: Bool {
        get { return flag("bubbles.winterIcon", default: false) }
        set { setFlag("bubbles.winterIcon", newValue) }
    }

    /// Settings always open with the profile's header (the large photo with the gifts around it) instead of the account's
    /// card. Off by default: the header opens when the page is pulled down.
    public static var settingsProfileHeader: Bool {
        get { return flag("bubbles.settingsProfileHeader", default: false) }
        set { setFlag("bubbles.settingsProfileHeader", newValue) }
    }

    /// The chats offered when the app icon is held on the Home Screen, as in Messages: up to three peer ids, in order.
    /// Empty (the default) offers the frequent contacts instead.
    public static var homeScreenPeerIds: [Int64] {
        get {
            let values = UserDefaults.standard.array(forKey: "bubbles.homeScreenPeerIds") as? [NSNumber] ?? []
            return Array(values.map { $0.int64Value }.prefix(3))
        }
        set {
            UserDefaults.standard.set(Array(newValue.prefix(3)).map { NSNumber(value: $0) }, forKey: "bubbles.homeScreenPeerIds")
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// Whether chats are translated on the device without Premium now: the switch, on a system with Apple's
    /// translator.
    public static var translatesChatsOnDevice: Bool {
        if #available(iOS 18.0, *) {
            return freeChatTranslation
        }
        return false
    }
}
