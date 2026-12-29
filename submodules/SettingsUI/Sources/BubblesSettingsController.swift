import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext
import WallpaperGridScreen
import BubblesMemoji

/// Bubbles' own settings (Settings ▸ Bubbles): tabs, chat list, camera options and the About screen.
private final class BubblesSettingsControllerArguments {
    let updateShowCalls: (Bool) -> Void
    let toggle: (BubblesSettingsToggle, Bool) -> Void
    let setDownloadBoost: (BubblesTransferBoost.DownloadMode) -> Void
    let openLink: (String) -> Void
    let openHiddenChats: () -> Void
    let openBrowser: () -> Void
    let openWinterWallpapers: () -> Void
    let openNotifications: () -> Void
    let openReactions: () -> Void
    let openHomeScreen: () -> Void
    let openInlineApps: () -> Void
    let openAbout: () -> Void
    let setMenuBlur: (Double) -> Void

    init(setMenuBlur: @escaping (Double) -> Void, updateShowCalls: @escaping (Bool) -> Void, toggle: @escaping (BubblesSettingsToggle, Bool) -> Void, setDownloadBoost: @escaping (BubblesTransferBoost.DownloadMode) -> Void, openLink: @escaping (String) -> Void, openHiddenChats: @escaping () -> Void, openBrowser: @escaping () -> Void, openWinterWallpapers: @escaping () -> Void, openNotifications: @escaping () -> Void, openReactions: @escaping () -> Void, openHomeScreen: @escaping () -> Void, openInlineApps: @escaping () -> Void, openAbout: @escaping () -> Void) {
        self.setMenuBlur = setMenuBlur
        self.openHiddenChats = openHiddenChats
        self.openBrowser = openBrowser
        self.openWinterWallpapers = openWinterWallpapers
        self.openNotifications = openNotifications
        self.openReactions = openReactions
        self.openHomeScreen = openHomeScreen
        self.openInlineApps = openInlineApps
        self.openAbout = openAbout
        self.updateShowCalls = updateShowCalls
        self.toggle = toggle
        self.setDownloadBoost = setDownloadBoost
        self.openLink = openLink
    }
}

/// The switches Bubbles keeps on the device (`BubblesTabSettings`).
enum BubblesSettingsToggle: Int32 {
    case contacts
    case news
    case folderTabs
    case storySwipe
    case roundZoom
    case cameraPreview
    case hidePhoneNumber
    case uploadBoost
    case autoTranscribe
    case freeTranslation
    case deviceMicrophone
    case messagesSounds
    case alwaysShowStatus
    case nickBadges
    case classicGestures
    case topSearch
    case myCard
    case mediaVoice
    case doubleTapEdit
    case messageSeconds
    case formattingToolbar
    case compactGroupAvatars
    case springyBubbles
    case saveMediaButton
    case namesAboveBubbles
    case chatListChecks
    case hideBotBar
    case stickerButton
    case settingsHeader
    case winterSnow
    case winterIcon
    case startWithMemoji

    var value: Bool {
        switch self {
        case .contacts:
            return BubblesTabSettings.showContactsTab
        case .news:
            return BubblesTabSettings.showNewsTab
        case .folderTabs:
            return BubblesTabSettings.showFolderTabs
        case .storySwipe:
            return BubblesTabSettings.storySwipe
        case .roundZoom:
            return BubblesTabSettings.roundVideoZoomSlider
        case .cameraPreview:
            return BubblesTabSettings.attachCameraPreview
        case .hidePhoneNumber:
            return BubblesTabSettings.hideMyPhoneNumber
        case .uploadBoost:
            return BubblesTransferBoost.uploadBoost
        case .autoTranscribe:
            return BubblesTabSettings.autoTranscribeVoice
        case .freeTranslation:
            return BubblesTabSettings.freeChatTranslation
        case .deviceMicrophone:
            return BubblesTabSettings.recordWithDeviceMicrophone
        case .messagesSounds:
            return BubblesTabSettings.messagesSounds
        case .alwaysShowStatus:
            return BubblesTabSettings.alwaysShowStatus
        case .nickBadges:
            return BubblesTabSettings.showNickBadges
        case .classicGestures:
            return BubblesTabSettings.classicGestures
        case .hideBotBar:
            return !BubblesTabSettings.hideManagingBotBar
        case .stickerButton:
            return BubblesTabSettings.stickerButtonInField
        case .settingsHeader:
            return BubblesTabSettings.settingsProfileHeader
        case .topSearch:
            return BubblesTabSettings.showTopSearch
        case .myCard:
            return BubblesTabSettings.showMyCard
        case .mediaVoice:
            return BubblesTabSettings.mediaVoice
        case .doubleTapEdit:
            return BubblesTabSettings.doubleTapEdit
        case .messageSeconds:
            return BubblesTabSettings.messageSeconds
        case .formattingToolbar:
            return BubblesTabSettings.formattingToolbar
        case .compactGroupAvatars:
            return BubblesTabSettings.compactGroupAvatars
        case .springyBubbles:
            return BubblesTabSettings.springyBubbles
        case .saveMediaButton:
            return BubblesTabSettings.saveMediaButton
        case .namesAboveBubbles:
            return BubblesTabSettings.namesAboveBubbles
        case .chatListChecks:
            return BubblesTabSettings.chatListChecks
        case .winterSnow:
            return BubblesTabSettings.winterSnow
        case .winterIcon:
            return BubblesTabSettings.winterIcon
        case .startWithMemoji:
            return BubblesTabSettings.startRoundVideosWithMemoji
        }
    }

    func set(_ value: Bool) {
        switch self {
        case .contacts:
            BubblesTabSettings.showContactsTab = value
        case .news:
            BubblesTabSettings.showNewsTab = value
        case .folderTabs:
            BubblesTabSettings.showFolderTabs = value
        case .storySwipe:
            BubblesTabSettings.storySwipe = value
        case .roundZoom:
            BubblesTabSettings.roundVideoZoomSlider = value
        case .cameraPreview:
            BubblesTabSettings.attachCameraPreview = value
        case .hidePhoneNumber:
            BubblesTabSettings.hideMyPhoneNumber = value
        case .uploadBoost:
            BubblesTransferBoost.uploadBoost = value
        case .autoTranscribe:
            BubblesTabSettings.autoTranscribeVoice = value
        case .freeTranslation:
            BubblesTabSettings.freeChatTranslation = value
        case .deviceMicrophone:
            BubblesTabSettings.recordWithDeviceMicrophone = value
        case .messagesSounds:
            BubblesTabSettings.messagesSounds = value
        case .alwaysShowStatus:
            BubblesTabSettings.alwaysShowStatus = value
        case .nickBadges:
            BubblesTabSettings.showNickBadges = value
        case .classicGestures:
            BubblesTabSettings.classicGestures = value
        case .hideBotBar:
            BubblesTabSettings.hideManagingBotBar = !value
        case .stickerButton:
            BubblesTabSettings.stickerButtonInField = value
        case .settingsHeader:
            BubblesTabSettings.settingsProfileHeader = value
        case .topSearch:
            BubblesTabSettings.showTopSearch = value
        case .myCard:
            BubblesTabSettings.showMyCard = value
        case .mediaVoice:
            BubblesTabSettings.mediaVoice = value
        case .doubleTapEdit:
            BubblesTabSettings.doubleTapEdit = value
        case .messageSeconds:
            BubblesTabSettings.messageSeconds = value
        case .formattingToolbar:
            BubblesTabSettings.formattingToolbar = value
        case .compactGroupAvatars:
            BubblesTabSettings.compactGroupAvatars = value
        case .springyBubbles:
            BubblesTabSettings.springyBubbles = value
        case .saveMediaButton:
            BubblesTabSettings.saveMediaButton = value
        case .namesAboveBubbles:
            BubblesTabSettings.namesAboveBubbles = value
        case .chatListChecks:
            BubblesTabSettings.chatListChecks = value
        case .winterSnow:
            BubblesTabSettings.winterSnow = value
        case .winterIcon:
            BubblesTabSettings.winterIcon = value
        case .startWithMemoji:
            BubblesTabSettings.startRoundVideosWithMemoji = value
        }
    }
}

private enum BubblesSettingsSection: Int32 {
    case tabs
    case notifications
    case gestures
    case chats
    case menuBlur
    case camera
    case voice
    case translation
    case privacy
    case transfers
    case about
    case winter
}

/// Picks the string for the interface language: Russian, Ukrainian, otherwise English.
private func bubblesL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    if languageCode.hasPrefix("ru") {
        return ru
    } else if languageCode.hasPrefix("uk") {
        return uk
    } else {
        return en
    }
}


private enum BubblesSettingsEntry: ItemListNodeEntry {
    case header(Int32, BubblesSettingsSection, String)
    case footer(Int32, BubblesSettingsSection, String)
    case calls(Int32, String, Bool)
    case toggle(Int32, BubblesSettingsSection, BubblesSettingsToggle, String, Bool)
    case downloadBoost(Int32, BubblesTransferBoost.DownloadMode, String, Bool)
    case link(Int32, BubblesSettingsSection, String, String, String)
    case hiddenChats(Int32, String, String)
    case notifications(Int32, String, String)
    case browser(Int32, String)
    case inputPlaceholder(Int32, String, String, String)
    case winterWallpapers(Int32, String)
    case about(Int32, String, String)
    case reactions(Int32, String, String)
    case homeScreen(Int32, String, String)
    case inlineApps(Int32, String, String)
    case menuBlur(Int32, String, String, Double, BubblesBlurPreviewTexts)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _), let .footer(_, section, _), let .toggle(_, section, _, _, _):
            return section.rawValue
        case .calls:
            return BubblesSettingsSection.tabs.rawValue
        case .downloadBoost:
            return BubblesSettingsSection.transfers.rawValue
        case let .link(_, section, _, _, _):
            return section.rawValue
        case .hiddenChats:
            return BubblesSettingsSection.privacy.rawValue
        case .about:
            return BubblesSettingsSection.about.rawValue
        case .notifications:
            return BubblesSettingsSection.notifications.rawValue
        case .winterWallpapers:
            return BubblesSettingsSection.winter.rawValue
        case .browser, .inputPlaceholder, .reactions, .homeScreen, .inlineApps:
            return BubblesSettingsSection.chats.rawValue
        case .menuBlur:
            return BubblesSettingsSection.menuBlur.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case let .header(id, _, _), let .footer(id, _, _), let .toggle(id, _, _, _, _), let .link(id, _, _, _, _), let .calls(id, _, _), let .downloadBoost(id, _, _, _), let .hiddenChats(id, _, _), let .notifications(id, _, _), let .browser(id, _), let .inputPlaceholder(id, _, _, _), let .winterWallpapers(id, _), let .about(id, _, _), let .reactions(id, _, _), let .homeScreen(id, _, _), let .inlineApps(id, _, _), let .menuBlur(id, _, _, _, _):
            return id
        }
    }

    static func <(lhs: BubblesSettingsEntry, rhs: BubblesSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesSettingsControllerArguments
        switch self {
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .calls(_, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowCalls(value)
            })
        case let .toggle(_, _, toggle, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(toggle, value)
            })
        case let .downloadBoost(_, mode, title, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.setDownloadBoost(mode)
            })
        case let .link(_, _, title, label, url):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openLink(url)
            })
        case let .hiddenChats(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openHiddenChats()
            })
        case let .notifications(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openNotifications()
            })
        case let .homeScreen(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openHomeScreen()
            })
        case let .inlineApps(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openInlineApps()
            })
        case let .winterWallpapers(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: "", sectionId: self.section, style: .blocks, action: {
                arguments.openWinterWallpapers()
            })
        case let .inputPlaceholder(_, title, value, messageTitle):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .optionArrows, action: nil, menu: {
                return UIMenu(children: BubblesTabSettings.InputPlaceholder.allCases.map { option in
                    return UIAction(title: option == .iMessage ? "iMessage" : messageTitle, state: option == BubblesTabSettings.inputPlaceholder ? .on : .off, handler: { _ in
                        BubblesTabSettings.inputPlaceholder = option
                    })
                })
            })
        case let .browser(_, title):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: "", sectionId: self.section, style: .blocks, action: {
                arguments.openBrowser()
            })
        case let .about(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openAbout()
            })
        case let .reactions(_, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openReactions()
            })
        case let .menuBlur(_, minimumLabel, maximumLabel, value, preview):
            return BubblesSliderItem(theme: presentationData.theme, minimumLabel: minimumLabel, maximumLabel: maximumLabel, valueText: { value in
                return "\(Int((value * 100.0).rounded()))%"
            }, value: value, preview: preview, sectionId: self.section, updated: { value in
                arguments.setMenuBlur(value)
            })
        }
    }
}

/// The screen's rows, in order; ids are assigned by position.
private func bubblesSettingsEntries(languageCode lang: String, showCalls: Bool, hiddenChatCount: Int) -> [BubblesSettingsEntry] {
    var entries: [BubblesSettingsEntry] = []
    var id: Int32 = 0
    func next() -> Int32 {
        id += 1
        return id
    }
    func toggle(_ section: BubblesSettingsSection, _ toggle: BubblesSettingsToggle, _ title: String) {
        entries.append(.toggle(next(), section, toggle, title, toggle.value))
    }

    if BubblesWinter.isSeason {
        entries.append(.header(next(), .winter, bubblesL(lang, "ЗИМА", "ЗИМА", "WINTER")))
        toggle(.winter, .winterSnow, bubblesL(lang, "Снег в чатах", "Сніг у чатах", "Snow in Chats"))
        toggle(.winter, .winterIcon, bubblesL(lang, "Снежная иконка", "Сніжна іконка", "Snowy App Icon"))
        entries.append(.winterWallpapers(next(), bubblesL(lang, "Зимние обои", "Зимові шпалери", "Winter Wallpapers")))
        entries.append(.footer(next(), .winter, bubblesL(lang,
            "Только до 10 января, потом снег и иконка уберутся сами. Снег падает за сообщениями и собирается в сугробы на них и на поле ввода. Его нет в режиме энергосбережения и при «Уменьшении движения». Зимние обои — первые четыре в списке; выбранные останутся и после праздников.",
            "Лише до 10 січня, потім сніг та іконка приберуться самі. Сніг падає за повідомленнями і збирається в кучугури на них і на полі введення. Його немає в режимі енергозбереження та при «Зменшенні руху». Зимові шпалери — перші чотири у списку; вибрані залишаться й після свят.",
            "Until 10 January only; then the snow and the icon go away by themselves. Snow falls behind the messages and settles in drifts on them and on the input field. There is none in Low Power Mode or with Reduce Motion. The winter wallpapers are the first four in the list; one you set stays after the holidays.")))
    }

    entries.append(.header(next(), .tabs, bubblesL(lang, "ВКЛАДКИ", "ВКЛАДКИ", "TABS")))
    toggle(.tabs, .contacts, bubblesL(lang, "Контакты", "Контакти", "Contacts"))
    entries.append(.calls(next(), bubblesL(lang, "Звонки", "Дзвінки", "Calls"), showCalls))
    toggle(.tabs, .news, bubblesL(lang, "Новости", "Новини", "News"))
    toggle(.tabs, .settingsHeader, bubblesL(lang, "Большое фото в Настройках", "Велике фото в Налаштуваннях", "Large Photo in Settings"))
    entries.append(.footer(next(), .tabs, bubblesL(lang,
        "Чаты и Настройки есть всегда. Остальные вкладки открываются кнопкой справа от поиска. Новости появляются, только если их включил Telegram, и тогда заменяют Контакты. Большое фото: Настройки всегда открываются с фото профиля и подарками вокруг него. Без этого они открываются с карточкой, а фото появляется, если потянуть страницу вниз.",
        "Чати та Налаштування є завжди. Інші вкладки відкриваються кнопкою праворуч від пошуку. Новини з'являються, лише якщо їх увімкнув Telegram, і тоді замінюють Контакти. Велике фото: Налаштування завжди відкриваються з фото профілю та подарунками навколо нього. Без цього вони відкриваються з карткою, а фото з'являється, якщо потягнути сторінку вниз.",
        "Chats and Settings are always there. The other tabs open from the button beside Search. News appears only where Telegram turns it on, and then takes Contacts' place. Large Photo: Settings always open with your profile photo and the gifts around it. Without it they open with a card, and the photo shows when you pull the page down.")))

    entries.append(.header(next(), .notifications, bubblesL(lang, "УВЕДОМЛЕНИЯ", "СПОВІЩЕННЯ", "NOTIFICATIONS")))
    entries.append(.notifications(next(), bubblesL(lang, "Уведомления через Bark", "Сповіщення через Bark", "Notifications via Bark"), BubblesPushRelay.configuration?.isComplete == true ? bubblesL(lang, "Вкл.", "Увімк.", "On") : bubblesL(lang, "Выкл.", "Вимк.", "Off")))
    entries.append(.footer(next(), .notifications, bubblesL(lang,
        "Сборка не из App Store получает уведомления через бесплатное приложение Bark: установите его и вставьте ключ.",
        "Збірка не з App Store отримує сповіщення через безкоштовний застосунок Bark: встановіть його і вставте ключ.",
        "A build not from the App Store gets notifications through the free Bark app: install it and paste its key.")))

    entries.append(.header(next(), .gestures, bubblesL(lang, "УПРАВЛЕНИЕ", "КЕРУВАННЯ", "GESTURES")))
    toggle(.gestures, .classicGestures, bubblesL(lang, "Как в Telegram", "Як у Telegram", "Telegram Gestures"))
    entries.append(.footer(next(), .gestures, bubblesL(lang,
        "Папки листаются свайпом по середине списка, а действия с чатом открываются свайпом от края. В чате свайп влево — ответ, свайп вправо — назад, а время сообщений видно, если потянуть от правого края.",
        "Папки гортаються свайпом по середині списку, а дії з чатом відкриваються свайпом від краю. У чаті свайп ліворуч — відповідь, свайп праворуч — назад, а час повідомлень видно, якщо потягнути від правого краю.",
        "Folders switch with a swipe across the middle of the list, and a chat's actions open with a swipe from the edge. In a chat, swipe left to reply and right to go back; message times show when you drag from the right edge.")))

    entries.append(.header(next(), .chats, bubblesL(lang, "ЧАТЫ", "ЧАТИ", "CHATS")))
    toggle(.chats, .folderTabs, bubblesL(lang, "Папки над списком", "Папки над списком", "Folders Above Chats"))
    toggle(.chats, .topSearch, bubblesL(lang, "Поиск над списком", "Пошук над списком", "Search Above Chats"))
    toggle(.chats, .chatListChecks, bubblesL(lang, "Галочки в списке чатов", "Галочки у списку чатів", "Checkmarks in Chat List"))
    toggle(.chats, .myCard, bubblesL(lang, "Моя карточка над чатами", "Моя картка над чатами", "My Card Above Chats"))
    toggle(.chats, .storySwipe, bubblesL(lang, "Свайп историй", "Свайп історій", "Story Swipe"))
    toggle(.chats, .messagesSounds, bubblesL(lang, "Звуки как в Сообщениях", "Звуки як у Повідомленнях", "Messages Sounds"))
    toggle(.chats, .alwaysShowStatus, bubblesL(lang, "Всегда показывать статус", "Завжди показувати статус", "Always Show Status"))
    toggle(.chats, .nickBadges, bubblesL(lang, "Значки у имён", "Значки біля імен", "Name Badges"))
    toggle(.chats, .doubleTapEdit, bubblesL(lang, "Двойной тап — изменить", "Подвійний тап — змінити", "Double Tap to Edit"))
    toggle(.chats, .messageSeconds, bubblesL(lang, "Секунды во времени", "Секунди в часі", "Seconds in Message Time"))
    toggle(.chats, .formattingToolbar, bubblesL(lang, "Панель форматирования", "Панель форматування", "Formatting Bar"))
    toggle(.chats, .compactGroupAvatars, bubblesL(lang, "Аватарки как в Сообщениях", "Аватарки як у Повідомленнях", "Messages-Style Avatars"))
    toggle(.chats, .springyBubbles, bubblesL(lang, "Пружинящие пузыри", "Пружні бульбашки", "Springy Bubbles"))
    toggle(.chats, .saveMediaButton, bubblesL(lang, "Кнопка сохранения у фото", "Кнопка збереження біля фото", "Save Button by Photos"))
    toggle(.chats, .namesAboveBubbles, bubblesL(lang, "Имена над пузырями", "Імена над бульбашками", "Names Above Bubbles"))
    toggle(.chats, .hideBotBar, bubblesL(lang, "Плашка бота в чатах", "Плашка бота в чатах", "Bot Bar in Chats"))
    toggle(.chats, .stickerButton, bubblesL(lang, "Кнопка стикеров в поле", "Кнопка стікерів у полі", "Sticker Button in Field"))
    let messageTitle = bubblesL(lang, "Сообщение", "Повідомлення", "Message")
    entries.append(.inputPlaceholder(next(), bubblesL(lang, "Подпись в поле ввода", "Підпис у полі вводу", "Message Field Text"), BubblesTabSettings.inputPlaceholder == .iMessage ? "iMessage" : messageTitle, messageTitle))
    entries.append(.inlineApps(next(), bubblesL(lang, "Приложения в меню «+»", "Застосунки в меню «+»", "Apps in + Menu"), "\(BubblesInlineApps.list.count)"))
    entries.append(.browser(next(), bubblesL(lang, "Открывать ссылки в", "Відкривати посилання в", "Open Links In")))
    entries.append(.reactions(next(), bubblesL(lang, "Реакции", "Реакції", "Reactions"), BubblesTapbackReactions.list.prefix(6).joined()))
    let homeScreenCount = BubblesTabSettings.homeScreenPeerIds.count
    entries.append(.homeScreen(next(), bubblesL(lang, "Контакты на иконке", "Контакти на іконці", "Home Screen Contacts"), homeScreenCount == 0 ? bubblesL(lang, "Частые", "Часті", "Frequent") : "\(homeScreenCount)"))
    entries.append(.footer(next(), .chats, bubblesL(lang,
        "Без папок над списком они переключаются кнопкой справа вверху, как в Сообщениях. Поиск над списком появляется, если потянуть список вниз; нижний поиск есть всегда. Без галочек в списке чатов рядом с последним сообщением только время, как в Сообщениях. Моя карточка — ваш профиль над чатами, как в Контактах: появляется, если потянуть список вниз. Свайп историй: свайп вправо по списку чатов открывает камеру историй. Сами истории появляются, если потянуть список вниз. Статус («в сети», «был(а)…») виден, пока удерживаете имя или аватарку в чате, или всегда. Значки у имён — часть GCONNECT. Двойной тап по своему сообщению открывает его для изменения вместо реакции. Панель форматирования — кнопки «жирный», «курсив», «ссылка» и другие под полем ввода, пока вы пишете. Аватарки как в Сообщениях: в группах аватарка у пузырей меньше и стоит вровень с низом пузыря. Пружинящие пузыри: при прокрутке чата сообщения слегка отстают и пружинят, как в Сообщениях. Плашка бота — полоса над чатом, которую показывает подключённый к аккаунту бизнес-бот; без неё бот продолжает отвечать. Кнопка стикеров в поле ввода: без неё в пустом поле только микрофон, как в Сообщениях, а стикеры открываются из меню «+».",
        "Без папок над списком вони перемикаються кнопкою праворуч угорі, як у Повідомленнях. Пошук над списком з'являється, якщо потягнути список униз; нижній пошук є завжди. Без галочок у списку чатів біля останнього повідомлення лише час, як у Повідомленнях. Моя картка — ваш профіль над чатами, як у Контактах: з'являється, якщо потягнути список униз. Свайп історій: свайп праворуч по списку чатів відкриває камеру історій. Самі історії з'являються, якщо потягнути список униз. Статус («у мережі», «був(ла)…») видно, поки утримуєте ім'я або аватарку в чаті, або завжди. Значки біля імен — частина GCONNECT. Подвійний тап по своєму повідомленню відкриває його для зміни замість реакції. Панель форматування — кнопки «жирний», «курсив», «посилання» та інші під полем введення, поки ви пишете. Аватарки як у Повідомленнях: у групах аватарка біля бульбашок менша і стоїть урівень із низом бульбашки. Пружні бульбашки: під час прокручування чату повідомлення трохи відстають і пружинять, як у Повідомленнях. Плашка бота — смуга над чатом, яку показує підключений до акаунта бізнес-бот; без неї бот продовжує відповідати. Кнопка стікерів у полі введення: без неї в порожньому полі лише мікрофон, як у Повідомленнях, а стікери відкриваються з меню «+».",
        "Without folders above chats they switch from the button at the top right, as in Messages. Search Above Chats shows when you pull the list down; the one at the bottom is always there. Without checkmarks in the chat list only the time stands beside the last message, as in Messages. My Card shows your profile above the chats, as Contacts does, when you pull the list down. Story Swipe: swiping right on the chat list opens the story camera. Stories themselves show when you pull the list down. A person's status (online, last seen) shows while you hold the name or photo in a chat, or always. Name badges are part of GCONNECT. Double Tap to Edit: a double tap on your own message opens it for editing instead of reacting. Formatting Bar: bold, italic, link and other buttons under the text field while you type. Messages-Style Avatars: in groups the avatar beside the bubbles is smaller and level with the bubble's bottom. Springy Bubbles: while a chat scrolls, its messages lag a little and spring back, as in Messages. Bot Bar: the strip over a chat that a business bot connected to your account shows; without it the bot keeps answering. Sticker Button in Field: without it the empty field has only the microphone, as in Messages, and stickers open from the \"+\" menu.")))

    entries.append(.header(next(), .menuBlur, bubblesL(lang, "РАЗМЫТИЕ ЗА МЕНЮ", "РОЗМИТТЯ ЗА МЕНЮ", "MENU BACKGROUND BLUR")))
    entries.append(.menuBlur(next(), bubblesL(lang, "Затемнение", "Затемнення", "Dim"), bubblesL(lang, "Размытие", "Розмиття", "Blur"), BubblesTabSettings.contextMenuBlur, BubblesBlurPreviewTexts(
        background: [
            bubblesL(lang, "Привет! Ты где?", "Привіт! Ти де?", "Hey! Where are you?"),
            bubblesL(lang, "Уже еду 🚗", "Вже їду 🚗", "On my way 🚗"),
            bubblesL(lang, "Захвати кофе ☕️", "Захопи каву ☕️", "Grab a coffee ☕️"),
            bubblesL(lang, "Конечно", "Звісно", "Sure")
        ],
        held: bubblesL(lang, "Смотри, как выглядит меню", "Дивись, як виглядає меню", "This is how the menu looks"),
        actions: [bubblesL(lang, "Ответить", "Відповісти", "Reply"), bubblesL(lang, "Копировать", "Копіювати", "Copy")]
    )))
    entries.append(.footer(next(), .menuBlur, bubblesL(lang,
        "Насколько размывается чат, когда вы удерживаете сообщение. Без размытия чат за меню только затемняется.",
        "Наскільки розмивається чат, коли ви утримуєте повідомлення. Без розмиття чат за меню лише затемнюється.",
        "How much the chat blurs while you hold a message. With no blur the chat behind the menu only dims.")))

    entries.append(.header(next(), .camera, bubblesL(lang, "КАМЕРА", "КАМЕРА", "CAMERA")))
    toggle(.camera, .roundZoom, bubblesL(lang, "Зум при записи кружков", "Зум під час запису кружечків", "Zoom for Video Messages"))
    if BubblesMemojiCameraView.isSupported {
        toggle(.camera, .startWithMemoji, bubblesL(lang, "Начинать кружки с Memoji", "Починати кружечки з Memoji", "Start Video Messages with Memoji"))
    }
    toggle(.camera, .cameraPreview, bubblesL(lang, "Предпросмотр камеры", "Попередній перегляд камери", "Camera Preview"))
    entries.append(.footer(next(), .camera, bubblesL(lang,
        "Зум — полоска под кружком во время записи. Memoji можно включить и выключить и во время записи, кнопкой сбоку. Без предпросмотра в меню вложений вместо живой камеры кнопка.",
        "Зум — смужка під кружечком під час запису. Memoji можна увімкнути й вимкнути і під час запису, кнопкою збоку. Без перегляду в меню вкладень замість живої камери кнопка.",
        "Zoom is a slider under the round video while it records. A Memoji can also be turned on and off while recording, with the button at the side. Without the preview, the attachment menu shows a camera button instead of the live camera.")))

    entries.append(.header(next(), .voice, bubblesL(lang, "ГОЛОСОВЫЕ", "ГОЛОСОВІ", "VOICE MESSAGES")))
    toggle(.voice, .autoTranscribe, bubblesL(lang, "Авторасшифровка", "Авторозшифровка", "Auto-Transcribe"))
    toggle(.voice, .deviceMicrophone, bubblesL(lang, "Микрофон телефона", "Мікрофон телефону", "Use Device Microphone"))
    toggle(.voice, .mediaVoice, bubblesL(lang, "Голосовые из медиа", "Голосові з медіа", "Voice from Media"))
    entries.append(.footer(next(), .voice, bubblesL(lang,
        "Голосовые сразу превращаются в текст, без нажатия на кнопку. Расшифровка идёт на устройстве и без Premium. Языки и модели — в Данные и память ▸ Расшифровка. Микрофон телефона: голосовые и кружки записываются с него, даже когда подключены наушники. Голосовые из медиа: у кнопки микрофона появляется третий режим — удержите её и выберите видео или аудио из галереи или файлов, его звук уйдёт голосовым.",
        "Голосові одразу перетворюються на текст, без натискання кнопки. Розшифровка йде на пристрої та без Premium. Мови й моделі — у Дані та пам'ять ▸ Розшифровка. Мікрофон телефону: голосові й кружечки записуються з нього, навіть коли підключені навушники. Голосові з медіа: у кнопки мікрофона з'являється третій режим — утримайте її та виберіть відео чи аудіо з галереї або файлів, його звук піде голосовим.",
        "Voice messages turn into text right away, without tapping the button. It runs on this device, no Premium needed. Languages and models are in Data and Storage ▸ Transcription. Use Device Microphone: voice and video messages are recorded with it even while headphones are connected. Voice from Media: the mic button gets a third mode; hold it and pick a video or audio from the gallery or files, and its sound is sent as a voice message.")))

    entries.append(.header(next(), .translation, bubblesL(lang, "ПЕРЕВОД", "ПЕРЕКЛАД", "TRANSLATION")))
    toggle(.translation, .freeTranslation, bubblesL(lang, "Перевод на устройстве", "Переклад на пристрої", "On-Device Translation"))
    entries.append(.footer(next(), .translation, bubblesL(lang,
        "Перевод чатов целиком и перевод перед отправкой (удержите кнопку отправки ▸ Перевести) без Premium — переводчиком Apple, прямо на устройстве. Нужна iOS 18 или новее.",
        "Переклад чатів повністю і переклад перед надсиланням (утримайте кнопку надсилання ▸ Перекласти) без Premium — перекладачем Apple, просто на пристрої. Потрібна iOS 18 або новіша.",
        "Translate whole chats, and your text before sending (hold the Send button ▸ Translate), without Premium, with Apple's translator on this device. Needs iOS 18 or later.")))

    entries.append(.header(next(), .privacy, bubblesL(lang, "КОНФИДЕНЦИАЛЬНОСТЬ", "КОНФІДЕНЦІЙНІСТЬ", "PRIVACY")))
    toggle(.privacy, .hidePhoneNumber, bubblesL(lang, "Скрыть мой номер", "Приховати мій номер", "Hide My Phone Number"))
    entries.append(.hiddenChats(next(), bubblesL(lang, "Скрытые чаты", "Приховані чати", "Hidden Chats"), hiddenChatCount == 0 ? "" : "\(hiddenChatCount)"))
    entries.append(.footer(next(), .privacy, bubblesL(lang,
        "Номер не показывается в Настройках и в вашем профиле — удобно для скриншотов. Кто видит номер у других, решает настройка Конфиденциальность ▸ Номер телефона. Чтобы закрыть чат Face ID, удержите его в списке чатов ▸ Закрыть с Face ID: сообщения скроются из списка, а открыть чат можно будет только через Face ID. «Скрыть чат» в том же меню убирает чат из списка: он будет в «Скрытых чатах» выше, за Face ID.",
        "Номер не показується в Налаштуваннях і у вашому профілі — зручно для скриншотів. Хто бачить номер в інших, вирішує налаштування Конфіденційність ▸ Номер телефону. Щоб закрити чат Face ID, утримайте його у списку чатів ▸ Закрити з Face ID: повідомлення сховаються зі списку, а відкрити чат можна буде лише через Face ID. «Приховати чат» у тому ж меню прибирає чат зі списку: він буде у «Прихованих чатах» вище, за Face ID.",
        "Your number is not shown in Settings and on your profile, handy for screenshots. Who else sees it is up to Privacy ▸ Phone Number. To lock a chat with Face ID, hold it in the chat list ▸ Lock with Face ID: its messages hide from the list, and it opens only after Face ID. Hide Chat in the same menu takes a chat out of the list: Hidden Chats above, after Face ID, lists them.")))

    entries.append(.header(next(), .transfers, bubblesL(lang, "УСКОРЕНИЕ ЗАГРУЗКИ", "ПРИСКОРЕННЯ ЗАВАНТАЖЕННЯ", "DOWNLOAD BOOST")))
    let mode = BubblesTransferBoost.downloadMode
    entries.append(.downloadBoost(next(), .off, bubblesL(lang, "Выключено", "Вимкнено", "Off"), mode == .off))
    entries.append(.downloadBoost(next(), .medium, bubblesL(lang, "Среднее", "Середнє", "Medium"), mode == .medium))
    entries.append(.downloadBoost(next(), .maximum, bubblesL(lang, "Максимальное", "Максимальне", "Maximum"), mode == .maximum))
    toggle(.transfers, .uploadBoost, bubblesL(lang, "Ускорение отправки", "Прискорення надсилання", "Upload Boost"))
    entries.append(.footer(next(), .transfers, bubblesL(lang,
        "Больше частей файла сразу и части крупнее — как Telegram делает для Premium. Сервер может ненадолго ограничить скорость (flood wait), тогда загрузка подождёт. Файлы меньше 1 МБ не ускоряются.",
        "Більше частин файлу одразу і частини більші — як Telegram робить для Premium. Сервер може ненадовго обмежити швидкість (flood wait), тоді завантаження зачекає. Файли менші за 1 МБ не прискорюються.",
        "More parts of a file at once, and larger ones, as Telegram does for Premium. The server may limit the speed for a while (flood wait); the transfer then waits. Files under 1 MB are not boosted.")))

    entries.append(.about(next(), bubblesL(lang, "О приложении", "Про застосунок", "About"), bubblesVersionString()))
    return entries
}

public func bubblesSettingsController(context: AccountContext) -> ViewController {
    // Bumped on every change of a device switch, so the list reads the new values.
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var currentRevision = 0
    var openLinkImpl: ((String) -> Void)?
    var openHiddenChatsImpl: (() -> Void)?
    var openBrowserImpl: (() -> Void)?
    var openWinterWallpapersImpl: (() -> Void)?
    var openNotificationsImpl: (() -> Void)?
    var openReactionsImpl: (() -> Void)?
    var openHomeScreenImpl: (() -> Void)?
    var openInlineAppsImpl: (() -> Void)?
    var openAboutImpl: (() -> Void)?

    let arguments = BubblesSettingsControllerArguments(
        setMenuBlur: { value in
            // The slider row keeps its own state while dragged, so the list is not re-rendered on every change.
            BubblesTabSettings.contextMenuBlur = value
        },
        updateShowCalls: { value in
            let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
                return settings.withUpdatedShowTab(value)
            }).start()
        },
        toggle: { toggle, value in
            toggle.set(value)
            currentRevision += 1
            revision.set(currentRevision)
            if case .winterIcon = toggle {
                context.sharedContext.applicationBindings.requestSetAlternateIconName(value ? BubblesWinter.iconName : nil, { success in
                    if !success {
                        // The switch tells which icon is on the Home Screen.
                        Queue.mainQueue().async {
                            BubblesTabSettings.winterIcon = !value
                        }
                    }
                })
            }
        },
        setDownloadBoost: { mode in
            BubblesTransferBoost.downloadMode = mode
            currentRevision += 1
            revision.set(currentRevision)
        },
        openLink: { url in
            openLinkImpl?(url)
        },
        openHiddenChats: {
            openHiddenChatsImpl?()
        },
        openBrowser: {
            openBrowserImpl?()
        },
        openWinterWallpapers: {
            openWinterWallpapersImpl?()
        },
        openNotifications: {
            openNotificationsImpl?()
        },
        openReactions: {
            openReactionsImpl?()
        },
        openHomeScreen: {
            openHomeScreenImpl?()
        },
        openInlineApps: {
            openInlineAppsImpl?()
        },
        openAbout: {
            openAboutImpl?()
        }
    )

    let showCalls = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
    |> map { sharedData -> Bool in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self)?.showTab ?? CallListSettings.defaultSettings.showTab
    }

    // Hidden chats change from their own screen and the chat list's menu.
    let lockChanges = Signal<Void, NoError> { subscriber in
        subscriber.putNext(Void())
        let observer = NotificationCenter.default.addObserver(forName: BubblesChatLock.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        let reactionsObserver = NotificationCenter.default.addObserver(forName: BubblesTapbackReactions.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        let pushObserver = NotificationCenter.default.addObserver(forName: BubblesPushRelay.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        // Changed on their own screen, or by dragging in the menu.
        let appsObserver = NotificationCenter.default.addObserver(forName: BubblesInlineApps.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        // The Home Screen contacts change on their own screen.
        let settingsObserver = NotificationCenter.default.addObserver(forName: BubblesTabSettings.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(settingsObserver)
            NotificationCenter.default.removeObserver(observer)
            NotificationCenter.default.removeObserver(reactionsObserver)
            NotificationCenter.default.removeObserver(pushObserver)
            NotificationCenter.default.removeObserver(appsObserver)
        }
    }
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, showCalls, revision.get(), lockChanges)
    |> map { presentationData, showCalls, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("Bubbles"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let entries = bubblesSettingsEntries(languageCode: presentationData.strings.baseLanguageCode, showCalls: showCalls, hiddenChatCount: BubblesChatLock.hiddenPeerIds(accountPeerId: context.account.peerId.toInt64()).count)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    openLinkImpl = { [weak controller] url in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: presentationData, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    openWinterWallpapersImpl = { [weak controller] in
        controller?.push(ThemeColorsGridController(context: context))
    }
    openBrowserImpl = { [weak controller] in
        controller?.push(webBrowserSettingsController(context: context))
    }
    openNotificationsImpl = { [weak controller] in
        controller?.push(bubblesPushRelayController(context: context))
    }
    openReactionsImpl = { [weak controller] in
        controller?.push(bubblesReactionsController(context: context))
    }
    openHomeScreenImpl = { [weak controller] in
        controller?.push(bubblesHomeScreenContactsController(context: context))
    }
    openInlineAppsImpl = { [weak controller] in
        controller?.push(bubblesInlineAppsController(context: context))
    }
    openAboutImpl = { [weak controller] in
        controller?.push(bubblesAboutController(context: context))
    }
    openHiddenChatsImpl = { [weak controller] in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let reason = bubblesL(presentationData.strings.baseLanguageCode, "Открыть скрытые чаты", "Відкрити приховані чати", "Open hidden chats")
        BubblesChatLock.authenticate(reason: reason, peerId: nil, completion: { success in
            guard success, let controller else {
                return
            }
            controller.push(bubblesHiddenChatsController(context: context))
        })
    }
    return controller
}
