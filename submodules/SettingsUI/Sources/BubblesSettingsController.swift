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

/// Bubbles' own settings (Settings ▸ Bubbles): the logo, a search and the categories, each with a screen of its own.
private final class BubblesSettingsControllerArguments {
    let setMenuBlur: (Double) -> Void
    let updateShowCalls: (Bool) -> Void
    let toggle: (BubblesSettingsToggle, Bool) -> Void
    let setDownloadBoost: (BubblesTransferBoost.DownloadMode) -> Void
    let updateSearch: (String) -> Void
    let endSearchEditing: () -> Void
    let openLink: (String) -> Void
    let openCategory: (BubblesSettingsCategory) -> Void
    let openScreen: (BubblesSettingsScreen) -> Void

    init(setMenuBlur: @escaping (Double) -> Void, updateShowCalls: @escaping (Bool) -> Void, toggle: @escaping (BubblesSettingsToggle, Bool) -> Void, setDownloadBoost: @escaping (BubblesTransferBoost.DownloadMode) -> Void, updateSearch: @escaping (String) -> Void, endSearchEditing: @escaping () -> Void, openLink: @escaping (String) -> Void, openCategory: @escaping (BubblesSettingsCategory) -> Void, openScreen: @escaping (BubblesSettingsScreen) -> Void) {
        self.setMenuBlur = setMenuBlur
        self.updateShowCalls = updateShowCalls
        self.toggle = toggle
        self.setDownloadBoost = setDownloadBoost
        self.updateSearch = updateSearch
        self.endSearchEditing = endSearchEditing
        self.openLink = openLink
        self.openCategory = openCategory
        self.openScreen = openScreen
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
        }
    }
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

/// The screens Settings ▸ Bubbles leads to.
enum BubblesSettingsCategory: Int32, CaseIterable {
    case privacy
    case messages
    case media
    case appearance
    case chats
    case notifications
    case winter

    static var visible: [BubblesSettingsCategory] {
        return self.allCases.filter { $0 != .winter || BubblesWinter.isSeason }
    }

    func title(_ lang: String) -> String {
        switch self {
        case .privacy:
            return bubblesL(lang, "Приватность", "Приватність", "Privacy")
        case .messages:
            return bubblesL(lang, "Сообщения", "Повідомлення", "Messages")
        case .media:
            return bubblesL(lang, "Медиа и голосовые", "Медіа та голосові", "Media and Voice")
        case .appearance:
            return bubblesL(lang, "Оформление", "Оформлення", "Appearance")
        case .chats:
            return bubblesL(lang, "Список чатов", "Список чатів", "Chat List")
        case .notifications:
            return bubblesL(lang, "Уведомления", "Сповіщення", "Notifications")
        case .winter:
            return bubblesL(lang, "Зима", "Зима", "Winter")
        }
    }

    func subtitle(_ lang: String) -> String {
        switch self {
        case .privacy:
            return bubblesL(lang, "Номер телефона и скрытые чаты", "Номер телефону та приховані чати", "Phone number and hidden chats")
        case .messages:
            return bubblesL(lang, "Поле ввода, реакции, звуки и перевод", "Поле введення, реакції, звуки та переклад", "Input field, reactions, sounds and translation")
        case .media:
            return bubblesL(lang, "Кружки, голосовые, фото и загрузки", "Кружечки, голосові, фото та завантаження", "Video and voice messages, photos and downloads")
        case .appearance:
            return bubblesL(lang, "Пузыри, имена, меню и профиль", "Бульбашки, імена, меню та профіль", "Bubbles, names, menus and profile")
        case .chats:
            return bubblesL(lang, "Вкладки, папки, поиск и жесты", "Вкладки, папки, пошук і жести", "Tabs, folders, search and gestures")
        case .notifications:
            return bubblesL(lang, "Уведомления через Bark", "Сповіщення через Bark", "Notifications via Bark")
        case .winter:
            return bubblesL(lang, "Снег, иконка и обои до 10 января", "Сніг, іконка та шпалери до 10 січня", "Snow, icon and wallpapers until 10 January")
        }
    }

    private var symbolName: String {
        switch self {
        case .privacy:
            return "hand.raised"
        case .messages:
            return "message"
        case .media:
            return "photo"
        case .appearance:
            return "slider.horizontal.3"
        case .chats:
            return "list.bullet"
        case .notifications:
            return "bell"
        case .winter:
            return "snowflake"
        }
    }

    /// The outline symbol in the text's colour, centred on a canvas of one size for all rows.
    func icon(color: UIColor) -> UIImage? {
        let configuration = UIImage.SymbolConfiguration(pointSize: 21.0, weight: .regular)
        guard let symbol = UIImage(systemName: self.symbolName, withConfiguration: configuration)?.withTintColor(color, renderingMode: .alwaysOriginal) else {
            return nil
        }
        let size = CGSize(width: 30.0, height: 30.0)
        return UIGraphicsImageRenderer(size: size).image { _ in
            symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) * 0.5, y: (size.height - symbol.size.height) * 0.5))
        }
    }
}

/// Rows that open a screen of their own.
private enum BubblesSettingsScreen: Int32 {
    case hiddenChats
    case browser
    case winterWallpapers
    case notifications
    case reactions
    case homeScreen
    case inlineApps
    case about
}

private enum BubblesSettingsRow: Equatable {
    case toggle(BubblesSettingsToggle, String, Bool)
    case calls(String, Bool)
    case downloadBoost(BubblesTransferBoost.DownloadMode, String, Bool)
    case screen(BubblesSettingsScreen, String, String)
    case inputPlaceholder(String, String, String)
    case menuBlur(String, String, String, Double, BubblesBlurPreviewTexts)

    /// What the search matches.
    var title: String {
        switch self {
        case let .toggle(_, title, _), let .calls(title, _), let .downloadBoost(_, title, _), let .screen(_, title, _), let .inputPlaceholder(title, _, _), let .menuBlur(title, _, _, _, _):
            return title
        }
    }

    /// The same on a category's screen and in the search results, and never shared by rows of different kinds.
    var id: String {
        switch self {
        case let .toggle(toggle, _, _):
            return "toggle.\(toggle.rawValue)"
        case .calls:
            return "calls"
        case let .downloadBoost(mode, _, _):
            return "downloadBoost.\(mode)"
        case let .screen(screen, _, _):
            return "screen.\(screen.rawValue)"
        case .inputPlaceholder:
            return "inputPlaceholder"
        case .menuBlur:
            return "menuBlur"
        }
    }
}

/// A card of a category's screen with its header and the note under it.
private struct BubblesSettingsBlock {
    let header: String
    let rows: [BubblesSettingsRow]
    let footer: String?
}

private struct BubblesSettingsEntry: ItemListNodeEntry {
    enum Content: Equatable {
        case logo(String)
        case search(String, String)
        case category(BubblesSettingsCategory, String, String)
        case link(String, String, String)
        case header(String)
        case footer(String)
        case row(BubblesSettingsRow)
    }

    let order: Int32
    let section: ItemListSectionId
    let stableId: String
    let content: Content

    static func <(lhs: BubblesSettingsEntry, rhs: BubblesSettingsEntry) -> Bool {
        return lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesSettingsControllerArguments
        switch self.content {
        case let .logo(version):
            return BubblesSettingsLogoItem(presentationData: presentationData, title: "Bubbles", version: version, sectionId: self.section)
        case let .search(text, placeholder):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(), text: text, placeholder: placeholder, type: .regular(capitalization: false, autocorrection: false), returnKeyType: .search, clearType: .always, sectionId: self.section, textUpdated: { text in
                arguments.updateSearch(text)
            }, action: {
                arguments.endSearchEditing()
            })
        case let .category(category, title, subtitle):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, icon: category.icon(color: presentationData.theme.list.itemPrimaryTextColor), title: title, label: subtitle, labelStyle: .multilineDetailText, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                arguments.openCategory(category)
            })
        case let .link(title, label, url):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: {
                arguments.openLink(url)
            })
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .row(row):
            return self.item(row: row, presentationData: presentationData, arguments: arguments)
        }
    }

    private func item(row: BubblesSettingsRow, presentationData: ItemListPresentationData, arguments: BubblesSettingsControllerArguments) -> ListViewItem {
        switch row {
        case let .toggle(toggle, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(toggle, value)
            })
        case let .calls(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowCalls(value)
            })
        case let .downloadBoost(mode, title, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: title, style: .left, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.setDownloadBoost(mode)
            })
        case let .screen(screen, title, label):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openScreen(screen)
            })
        case let .inputPlaceholder(title, value, messageTitle):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .optionArrows, action: nil, menu: {
                return UIMenu(children: BubblesTabSettings.InputPlaceholder.allCases.map { option in
                    return UIAction(title: option == .iMessage ? "iMessage" : messageTitle, state: option == BubblesTabSettings.inputPlaceholder ? .on : .off, handler: { _ in
                        BubblesTabSettings.inputPlaceholder = option
                    })
                })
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

/// The cards of a category, in order.
private func bubblesSettingsBlocks(_ category: BubblesSettingsCategory, languageCode lang: String, showCalls: Bool, hiddenChatCount: Int) -> [BubblesSettingsBlock] {
    func toggle(_ toggle: BubblesSettingsToggle, _ ru: String, _ uk: String, _ en: String) -> BubblesSettingsRow {
        return .toggle(toggle, bubblesL(lang, ru, uk, en), toggle.value)
    }

    switch category {
    case .privacy:
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "НОМЕР ТЕЛЕФОНА", "НОМЕР ТЕЛЕФОНУ", "PHONE NUMBER"), rows: [
                toggle(.hidePhoneNumber, "Скрыть мой номер", "Приховати мій номер", "Hide My Phone Number")
            ], footer: bubblesL(lang,
                "Номер не показывается в Настройках и в вашем профиле — удобно для скриншотов. Кто видит номер у других, решает настройка Конфиденциальность ▸ Номер телефона.",
                "Номер не показується в Налаштуваннях і у вашому профілі — зручно для скриншотів. Хто бачить номер в інших, вирішує налаштування Конфіденційність ▸ Номер телефону.",
                "Your number is not shown in Settings and on your profile, handy for screenshots. Who else sees it is up to Privacy ▸ Phone Number.")),
            BubblesSettingsBlock(header: bubblesL(lang, "СКРЫТЫЕ ЧАТЫ", "ПРИХОВАНІ ЧАТИ", "HIDDEN CHATS"), rows: [
                .screen(.hiddenChats, bubblesL(lang, "Скрытые чаты", "Приховані чати", "Hidden Chats"), hiddenChatCount == 0 ? "" : "\(hiddenChatCount)")
            ], footer: bubblesL(lang,
                "Удержите чат в списке ▸ Закрыть с Face ID: сообщения скроются из списка, а открыть чат можно будет только через Face ID. «Скрыть чат» в том же меню убирает чат из списка: он будет здесь, за Face ID.",
                "Утримайте чат у списку ▸ Закрити з Face ID: повідомлення сховаються зі списку, а відкрити чат можна буде лише через Face ID. «Приховати чат» у тому ж меню прибирає чат зі списку: він буде тут, за Face ID.",
                "Hold a chat in the list ▸ Lock with Face ID: its messages hide from the list, and it opens only after Face ID. Hide Chat in the same menu takes a chat out of the list: it is kept here, behind Face ID."))
        ]
    case .messages:
        let messageTitle = bubblesL(lang, "Сообщение", "Повідомлення", "Message")
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "ПОЛЕ ВВОДА", "ПОЛЕ ВВЕДЕННЯ", "INPUT FIELD"), rows: [
                .inputPlaceholder(bubblesL(lang, "Подпись в поле ввода", "Підпис у полі вводу", "Message Field Text"), BubblesTabSettings.inputPlaceholder == .iMessage ? "iMessage" : messageTitle, messageTitle),
                toggle(.stickerButton, "Кнопка стикеров в поле", "Кнопка стікерів у полі", "Sticker Button in Field"),
                toggle(.formattingToolbar, "Панель форматирования", "Панель форматування", "Formatting Bar"),
                .screen(.inlineApps, bubblesL(lang, "Приложения в меню «+»", "Застосунки в меню «+»", "Apps in + Menu"), "\(BubblesInlineApps.list.count)")
            ], footer: bubblesL(lang,
                "Без кнопки стикеров в пустом поле только микрофон, как в Сообщениях, а стикеры открываются из меню «+». Панель форматирования — кнопки «жирный», «курсив», «ссылка» и другие под полем ввода, пока вы пишете.",
                "Без кнопки стікерів у порожньому полі лише мікрофон, як у Повідомленнях, а стікери відкриваються з меню «+». Панель форматування — кнопки «жирний», «курсив», «посилання» та інші під полем введення, поки ви пишете.",
                "Without the sticker button the empty field has only the microphone, as in Messages, and stickers open from the \"+\" menu. Formatting Bar: bold, italic, link and other buttons under the text field while you type.")),
            BubblesSettingsBlock(header: bubblesL(lang, "В ЧАТЕ", "У ЧАТІ", "IN CHATS"), rows: [
                .screen(.reactions, bubblesL(lang, "Реакции", "Реакції", "Reactions"), BubblesTapbackReactions.list.prefix(6).joined()),
                toggle(.doubleTapEdit, "Двойной тап — изменить", "Подвійний тап — змінити", "Double Tap to Edit"),
                toggle(.messageSeconds, "Секунды во времени", "Секунди в часі", "Seconds in Message Time"),
                toggle(.messagesSounds, "Звуки как в Сообщениях", "Звуки як у Повідомленнях", "Messages Sounds"),
                toggle(.hideBotBar, "Плашка бота в чатах", "Плашка бота в чатах", "Bot Bar in Chats"),
                .screen(.browser, bubblesL(lang, "Открывать ссылки в", "Відкривати посилання в", "Open Links In"), "")
            ], footer: bubblesL(lang,
                "Двойной тап по своему сообщению открывает его для изменения вместо реакции. Плашка бота — полоса над чатом, которую показывает подключённый к аккаунту бизнес-бот; без неё бот продолжает отвечать.",
                "Подвійний тап по своєму повідомленню відкриває його для зміни замість реакції. Плашка бота — смуга над чатом, яку показує підключений до акаунта бізнес-бот; без неї бот продовжує відповідати.",
                "Double Tap to Edit: a double tap on your own message opens it for editing instead of reacting. Bot Bar: the strip over a chat that a business bot connected to your account shows; without it the bot keeps answering.")),
            BubblesSettingsBlock(header: bubblesL(lang, "ПЕРЕВОД", "ПЕРЕКЛАД", "TRANSLATION"), rows: [
                toggle(.freeTranslation, "Перевод на устройстве", "Переклад на пристрої", "On-Device Translation")
            ], footer: bubblesL(lang,
                "Перевод чатов целиком и перевод перед отправкой (удержите кнопку отправки ▸ Перевести) без Premium — переводчиком Apple, прямо на устройстве. Нужна iOS 18 или новее.",
                "Переклад чатів повністю і переклад перед надсиланням (утримайте кнопку надсилання ▸ Перекласти) без Premium — перекладачем Apple, просто на пристрої. Потрібна iOS 18 або новіша.",
                "Translate whole chats, and your text before sending (hold the Send button ▸ Translate), without Premium, with Apple's translator on this device. Needs iOS 18 or later."))
        ]
    case .media:
        let mode = BubblesTransferBoost.downloadMode
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "КАМЕРА И ФОТО", "КАМЕРА ТА ФОТО", "CAMERA AND PHOTOS"), rows: [
                toggle(.roundZoom, "Зум при записи кружков", "Зум під час запису кружечків", "Zoom for Video Messages"),
                toggle(.cameraPreview, "Предпросмотр камеры", "Попередній перегляд камери", "Camera Preview"),
                toggle(.saveMediaButton, "Кнопка сохранения у фото", "Кнопка збереження біля фото", "Save Button by Photos")
            ], footer: bubblesL(lang,
                "Зум — полоска под кружком во время записи. Без предпросмотра в меню вложений вместо живой камеры кнопка.",
                "Зум — смужка під кружечком під час запису. Без перегляду в меню вкладень замість живої камери кнопка.",
                "Zoom is a slider under the round video while it records. Without the preview, the attachment menu shows a camera button instead of the live camera.")),
            BubblesSettingsBlock(header: bubblesL(lang, "ГОЛОСОВЫЕ", "ГОЛОСОВІ", "VOICE MESSAGES"), rows: [
                toggle(.autoTranscribe, "Авторасшифровка", "Авторозшифровка", "Auto-Transcribe"),
                toggle(.deviceMicrophone, "Микрофон телефона", "Мікрофон телефону", "Use Device Microphone"),
                toggle(.mediaVoice, "Голосовые из медиа", "Голосові з медіа", "Voice from Media")
            ], footer: bubblesL(lang,
                "Голосовые сразу превращаются в текст, без нажатия на кнопку. Расшифровка идёт на устройстве и без Premium. Языки и модели — в Данные и память ▸ Расшифровка. Микрофон телефона: голосовые и кружки записываются с него, даже когда подключены наушники. Голосовые из медиа: у кнопки микрофона появляется третий режим — удержите её и выберите видео или аудио из галереи или файлов, его звук уйдёт голосовым.",
                "Голосові одразу перетворюються на текст, без натискання кнопки. Розшифровка йде на пристрої та без Premium. Мови й моделі — у Дані та пам'ять ▸ Розшифровка. Мікрофон телефону: голосові й кружечки записуються з нього, навіть коли підключені навушники. Голосові з медіа: у кнопки мікрофона з'являється третій режим — утримайте її та виберіть відео чи аудіо з галереї або файлів, його звук піде голосовим.",
                "Voice messages turn into text right away, without tapping the button. It runs on this device, no Premium needed. Languages and models are in Data and Storage ▸ Transcription. Use Device Microphone: voice and video messages are recorded with it even while headphones are connected. Voice from Media: the mic button gets a third mode; hold it and pick a video or audio from the gallery or files, and its sound is sent as a voice message.")),
            BubblesSettingsBlock(header: bubblesL(lang, "УСКОРЕНИЕ ЗАГРУЗКИ", "ПРИСКОРЕННЯ ЗАВАНТАЖЕННЯ", "DOWNLOAD BOOST"), rows: [
                .downloadBoost(.off, bubblesL(lang, "Выключено", "Вимкнено", "Off"), mode == .off),
                .downloadBoost(.medium, bubblesL(lang, "Среднее", "Середнє", "Medium"), mode == .medium),
                .downloadBoost(.maximum, bubblesL(lang, "Максимальное", "Максимальне", "Maximum"), mode == .maximum),
                toggle(.uploadBoost, "Ускорение отправки", "Прискорення надсилання", "Upload Boost")
            ], footer: bubblesL(lang,
                "Больше частей файла сразу и части крупнее — как Telegram делает для Premium. Сервер может ненадолго ограничить скорость (flood wait), тогда загрузка подождёт. Файлы меньше 1 МБ не ускоряются.",
                "Більше частин файлу одразу і частини більші — як Telegram робить для Premium. Сервер може ненадовго обмежити швидкість (flood wait), тоді завантаження зачекає. Файли менші за 1 МБ не прискорюються.",
                "More parts of a file at once, and larger ones, as Telegram does for Premium. The server may limit the speed for a while (flood wait); the transfer then waits. Files under 1 MB are not boosted."))
        ]
    case .appearance:
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "ПУЗЫРИ", "БУЛЬБАШКИ", "BUBBLES"), rows: [
                toggle(.namesAboveBubbles, "Имена над пузырями", "Імена над бульбашками", "Names Above Bubbles"),
                toggle(.compactGroupAvatars, "Аватарки как в Сообщениях", "Аватарки як у Повідомленнях", "Messages-Style Avatars"),
                toggle(.springyBubbles, "Пружинящие пузыри", "Пружні бульбашки", "Springy Bubbles")
            ], footer: bubblesL(lang,
                "Аватарки как в Сообщениях: в группах аватарка у пузырей меньше и стоит вровень с низом пузыря. Пружинящие пузыри: при прокрутке чата сообщения слегка отстают и пружинят, как в Сообщениях.",
                "Аватарки як у Повідомленнях: у групах аватарка біля бульбашок менша і стоїть урівень із низом бульбашки. Пружні бульбашки: під час прокручування чату повідомлення трохи відстають і пружинять, як у Повідомленнях.",
                "Messages-Style Avatars: in groups the avatar beside the bubbles is smaller and level with the bubble's bottom. Springy Bubbles: while a chat scrolls, its messages lag a little and spring back, as in Messages.")),
            BubblesSettingsBlock(header: bubblesL(lang, "ИМЕНА И ПРОФИЛЬ", "ІМЕНА ТА ПРОФІЛЬ", "NAMES AND PROFILE"), rows: [
                toggle(.alwaysShowStatus, "Всегда показывать статус", "Завжди показувати статус", "Always Show Status"),
                toggle(.nickBadges, "Значки у имён", "Значки біля імен", "Name Badges"),
                toggle(.settingsHeader, "Большое фото в Настройках", "Велике фото в Налаштуваннях", "Large Photo in Settings")
            ], footer: bubblesL(lang,
                "Статус («в сети», «был(а)…») виден, пока удерживаете имя или аватарку в чате, или всегда. Значки у имён — часть GCONNECT. Большое фото: Настройки всегда открываются с фото профиля и подарками вокруг него. Без этого они открываются с карточкой, а фото появляется, если потянуть страницу вниз.",
                "Статус («у мережі», «був(ла)…») видно, поки утримуєте ім'я або аватарку в чаті, або завжди. Значки біля імен — частина GCONNECT. Велике фото: Налаштування завжди відкриваються з фото профілю та подарунками навколо нього. Без цього вони відкриваються з карткою, а фото з'являється, якщо потягнути сторінку вниз.",
                "A person's status (online, last seen) shows while you hold the name or photo in a chat, or always. Name badges are part of GCONNECT. Large Photo: Settings always open with your profile photo and the gifts around it. Without it they open with a card, and the photo shows when you pull the page down.")),
            BubblesSettingsBlock(header: bubblesL(lang, "РАЗМЫТИЕ ЗА МЕНЮ", "РОЗМИТТЯ ЗА МЕНЮ", "MENU BACKGROUND BLUR"), rows: [
                .menuBlur(bubblesL(lang, "Размытие за меню", "Розмиття за меню", "Menu Background Blur"), bubblesL(lang, "Затемнение", "Затемнення", "Dim"), bubblesL(lang, "Размытие", "Розмиття", "Blur"), BubblesTabSettings.contextMenuBlur, BubblesBlurPreviewTexts(
                    background: [
                        bubblesL(lang, "Привет! Ты где?", "Привіт! Ти де?", "Hey! Where are you?"),
                        bubblesL(lang, "Уже еду 🚗", "Вже їду 🚗", "On my way 🚗"),
                        bubblesL(lang, "Захвати кофе ☕️", "Захопи каву ☕️", "Grab a coffee ☕️"),
                        bubblesL(lang, "Конечно", "Звісно", "Sure")
                    ],
                    held: bubblesL(lang, "Смотри, как выглядит меню", "Дивись, як виглядає меню", "This is how the menu looks"),
                    actions: [bubblesL(lang, "Ответить", "Відповісти", "Reply"), bubblesL(lang, "Копировать", "Копіювати", "Copy")]
                ))
            ], footer: bubblesL(lang,
                "Насколько размывается чат, когда вы удерживаете сообщение. Без размытия чат за меню только затемняется.",
                "Наскільки розмивається чат, коли ви утримуєте повідомлення. Без розмиття чат за меню лише затемнюється.",
                "How much the chat blurs while you hold a message. With no blur the chat behind the menu only dims."))
        ]
    case .chats:
        let homeScreenCount = BubblesTabSettings.homeScreenPeerIds.count
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "ВКЛАДКИ", "ВКЛАДКИ", "TABS"), rows: [
                toggle(.contacts, "Контакты", "Контакти", "Contacts"),
                .calls(bubblesL(lang, "Звонки", "Дзвінки", "Calls"), showCalls),
                toggle(.news, "Новости", "Новини", "News")
            ], footer: bubblesL(lang,
                "Чаты и Настройки есть всегда. Остальные вкладки открываются кнопкой справа от поиска. Новости появляются, только если их включил Telegram, и тогда заменяют Контакты.",
                "Чати та Налаштування є завжди. Інші вкладки відкриваються кнопкою праворуч від пошуку. Новини з'являються, лише якщо їх увімкнув Telegram, і тоді замінюють Контакти.",
                "Chats and Settings are always there. The other tabs open from the button beside Search. News appears only where Telegram turns it on, and then takes Contacts' place.")),
            BubblesSettingsBlock(header: bubblesL(lang, "СПИСОК", "СПИСОК", "LIST"), rows: [
                toggle(.folderTabs, "Папки над списком", "Папки над списком", "Folders Above Chats"),
                toggle(.topSearch, "Поиск над списком", "Пошук над списком", "Search Above Chats"),
                toggle(.myCard, "Моя карточка над чатами", "Моя картка над чатами", "My Card Above Chats"),
                toggle(.chatListChecks, "Галочки в списке чатов", "Галочки у списку чатів", "Checkmarks in Chat List"),
                .screen(.homeScreen, bubblesL(lang, "Контакты на иконке", "Контакти на іконці", "Home Screen Contacts"), homeScreenCount == 0 ? bubblesL(lang, "Частые", "Часті", "Frequent") : "\(homeScreenCount)")
            ], footer: bubblesL(lang,
                "Без папок над списком они переключаются кнопкой справа вверху, как в Сообщениях. Поиск над списком и моя карточка (ваш профиль, как в Контактах) появляются, если потянуть список вниз; нижний поиск есть всегда. Без галочек рядом с последним сообщением только время.",
                "Без папок над списком вони перемикаються кнопкою праворуч угорі, як у Повідомленнях. Пошук над списком і моя картка (ваш профіль, як у Контактах) з'являються, якщо потягнути список униз; нижній пошук є завжди. Без галочок біля останнього повідомлення лише час.",
                "Without folders above chats they switch from the button at the top right, as in Messages. Search Above Chats and My Card (your profile, as in Contacts) show when you pull the list down; the search at the bottom is always there. Without checkmarks only the time stands beside the last message.")),
            BubblesSettingsBlock(header: bubblesL(lang, "ЖЕСТЫ", "ЖЕСТИ", "GESTURES"), rows: [
                toggle(.classicGestures, "Жесты как в Telegram", "Жести як у Telegram", "Telegram Gestures"),
                toggle(.storySwipe, "Свайп историй", "Свайп історій", "Story Swipe")
            ], footer: bubblesL(lang,
                "Как в Telegram: папки листаются свайпом по середине списка, а действия с чатом открываются свайпом от края. В чате свайп влево — ответ, свайп вправо — назад, а время сообщений видно, если потянуть от правого края. Свайп историй: свайп вправо по списку чатов открывает камеру историй.",
                "Як у Telegram: папки гортаються свайпом по середині списку, а дії з чатом відкриваються свайпом від краю. У чаті свайп ліворуч — відповідь, свайп праворуч — назад, а час повідомлень видно, якщо потягнути від правого краю. Свайп історій: свайп праворуч по списку чатів відкриває камеру історій.",
                "Telegram Gestures: folders switch with a swipe across the middle of the list, and a chat's actions open with a swipe from the edge. In a chat, swipe left to reply and right to go back; message times show when you drag from the right edge. Story Swipe: swiping right on the chat list opens the story camera."))
        ]
    case .notifications:
        // The category opens the Bark screen itself; this row is what the search finds.
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "УВЕДОМЛЕНИЯ", "СПОВІЩЕННЯ", "NOTIFICATIONS"), rows: [
                .screen(.notifications, bubblesL(lang, "Уведомления через Bark", "Сповіщення через Bark", "Notifications via Bark"), BubblesPushRelay.configuration?.isComplete == true ? bubblesL(lang, "Вкл.", "Увімк.", "On") : bubblesL(lang, "Выкл.", "Вимк.", "Off"))
            ], footer: nil)
        ]
    case .winter:
        return [
            BubblesSettingsBlock(header: bubblesL(lang, "ЗИМА", "ЗИМА", "WINTER"), rows: [
                toggle(.winterSnow, "Снег в чатах", "Сніг у чатах", "Snow in Chats"),
                toggle(.winterIcon, "Снежная иконка", "Сніжна іконка", "Snowy App Icon"),
                .screen(.winterWallpapers, bubblesL(lang, "Зимние обои", "Зимові шпалери", "Winter Wallpapers"), "")
            ], footer: bubblesL(lang,
                "Только до 10 января, потом снег и иконка уберутся сами. Снег падает за сообщениями и собирается в сугробы на них и на поле ввода. Его нет в режиме энергосбережения и при «Уменьшении движения». Зимние обои — первые четыре в списке; выбранные останутся и после праздников.",
                "Лише до 10 січня, потім сніг та іконка приберуться самі. Сніг падає за повідомленнями і збирається в кучугури на них і на полі введення. Його немає в режимі енергозбереження та при «Зменшенні руху». Зимові шпалери — перші чотири у списку; вибрані залишаться й після свят.",
                "Until 10 January only; then the snow and the icon go away by themselves. Snow falls behind the messages and settles in drifts on them and on the input field. There is none in Low Power Mode or with Reduce Motion. The winter wallpapers are the first four in the list; one you set stays after the holidays."))
        ]
    }
}

/// Collects a screen's entries, added in order. An entry keeps its order whatever else is shown: the list deletes and
/// inserts again a row whose order changes, and the search field would lose the keyboard with its first letter.
private struct BubblesSettingsEntries {
    private(set) var list: [BubblesSettingsEntry] = []

    mutating func add(_ id: String, order: Int32, section: Int32, _ content: BubblesSettingsEntry.Content) {
        assert(self.list.last.map { $0.order < order } ?? true)
        self.list.append(BubblesSettingsEntry(order: order, section: section, stableId: id, content: content))
    }
}

/// The first screen: the logo, the search and the categories, or what the search found.
private func bubblesSettingsRootEntries(languageCode lang: String, query: String, showCalls: Bool, hiddenChatCount: Int) -> [BubblesSettingsEntry] {
    var entries = BubblesSettingsEntries()
    let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmedQuery.isEmpty {
        entries.add("logo", order: 0, section: 0, .logo("\(bubblesL(lang, "Версия", "Версія", "Version")) \(bubblesVersionString())"))
    }
    entries.add("search", order: 1, section: 1, .search(query, bubblesL(lang, "Поиск по настройкам", "Пошук у налаштуваннях", "Search Settings")))

    if trimmedQuery.isEmpty {
        entries.add("categories", order: 10, section: 2, .header(bubblesL(lang, "КАТЕГОРИИ", "КАТЕГОРІЇ", "CATEGORIES")))
        for category in BubblesSettingsCategory.visible {
            entries.add("category.\(category.rawValue)", order: 11 + category.rawValue, section: 2, .category(category, category.title(lang), category.subtitle(lang)))
        }
        entries.add("links", order: 50, section: 3, .header(bubblesL(lang, "ССЫЛКИ", "ПОСИЛАННЯ", "LINKS")))
        entries.add("link.channel", order: 51, section: 3, .link(bubblesL(lang, "Канал", "Канал", "Channel"), "@bubblesios", bubblesChannelLink))
        entries.add("link.developer", order: 52, section: 3, .link(bubblesL(lang, "Разработчик", "Розробник", "Developer"), "@rdarov", bubblesDeveloperLink))
        entries.add("about", order: 53, section: 3, .row(.screen(.about, bubblesL(lang, "О приложении", "Про застосунок", "About"), "")))
        return entries.list
    }

    var isEmpty = true
    for category in BubblesSettingsCategory.visible {
        let categoryMatches = category.title(lang).localizedStandardContains(trimmedQuery)
        let blocks = bubblesSettingsBlocks(category, languageCode: lang, showCalls: showCalls, hiddenChatCount: hiddenChatCount)
        let rows = blocks.flatMap { block -> [(row: BubblesSettingsRow, matches: Bool)] in
            let blockMatches = categoryMatches || block.header.localizedStandardContains(trimmedQuery)
            return block.rows.map { ($0, blockMatches || $0.title.localizedStandardContains(trimmedQuery)) }
        }
        if !rows.contains(where: { $0.matches }) {
            continue
        }
        isEmpty = false
        let section = 10 + category.rawValue
        let firstOrder = 1000 + category.rawValue * 100
        entries.add("results.\(category.rawValue)", order: firstOrder, section: section, .header(category.title(lang).uppercased()))
        for (index, item) in rows.enumerated() where item.matches {
            entries.add(item.row.id, order: firstOrder + 1 + Int32(index), section: section, .row(item.row))
        }
    }
    if isEmpty {
        entries.add("nothing", order: 100, section: 10, .footer(bubblesL(lang, "Ничего не найдено", "Нічого не знайдено", "No Results")))
    }
    return entries.list
}

private func bubblesSettingsCategoryEntries(_ category: BubblesSettingsCategory, languageCode lang: String, showCalls: Bool, hiddenChatCount: Int) -> [BubblesSettingsEntry] {
    var entries = BubblesSettingsEntries()
    for (index, block) in bubblesSettingsBlocks(category, languageCode: lang, showCalls: showCalls, hiddenChatCount: hiddenChatCount).enumerated() {
        let section = Int32(index)
        entries.add("header.\(index)", order: section * 100, section: section, .header(block.header))
        for (rowIndex, row) in block.rows.enumerated() {
            entries.add(row.id, order: section * 100 + 1 + Int32(rowIndex), section: section, .row(row))
        }
        if let footer = block.footer {
            entries.add("footer.\(index)", order: section * 100 + 99, section: section, .footer(footer))
        }
    }
    return entries.list
}

/// Settings ▸ Bubbles.
public func bubblesSettingsController(context: AccountContext) -> ViewController {
    return bubblesSettingsController(context: context, category: nil)
}

/// The first screen (`category` nil), or the screen of one category.
private func bubblesSettingsController(context: AccountContext, category: BubblesSettingsCategory?) -> ViewController {
    // Bumped on every change of a device switch, so the list reads the new values.
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var currentRevision = 0
    let query = ValuePromise<String>("", ignoreRepeated: true)
    var openLinkImpl: ((String) -> Void)?
    var openCategoryImpl: ((BubblesSettingsCategory) -> Void)?
    var openScreenImpl: ((BubblesSettingsScreen) -> Void)?
    var endSearchEditingImpl: (() -> Void)?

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
        updateSearch: { text in
            query.set(text)
        },
        endSearchEditing: {
            endSearchEditingImpl?()
        },
        openLink: { url in
            openLinkImpl?(url)
        },
        openCategory: { category in
            openCategoryImpl?(category)
        },
        openScreen: { screen in
            openScreenImpl?(screen)
        }
    )

    let showCalls = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
    |> map { sharedData -> Bool in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self)?.showTab ?? CallListSettings.defaultSettings.showTab
    }

    // What changes on other screens: hidden chats, reactions, Bark, the apps of the "+" menu, Home Screen contacts.
    let outsideChanges = Signal<Void, NoError> { subscriber in
        subscriber.putNext(Void())
        let names = [BubblesChatLock.didChangeNotification, BubblesTapbackReactions.didChangeNotification, BubblesPushRelay.didChangeNotification, BubblesInlineApps.didChangeNotification, BubblesTabSettings.didChangeNotification]
        let observers = names.map { name in
            return NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: { _ in
                subscriber.putNext(Void())
            })
        }
        return ActionDisposable {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, showCalls, query.get(), revision.get(), outsideChanges)
    |> map { presentationData, showCalls, query, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let hiddenChatCount = BubblesChatLock.hiddenPeerIds(accountPeerId: context.account.peerId.toInt64()).count
        let entries: [BubblesSettingsEntry]
        if let category {
            entries = bubblesSettingsCategoryEntries(category, languageCode: lang, showCalls: showCalls, hiddenChatCount: hiddenChatCount)
        } else {
            entries = bubblesSettingsRootEntries(languageCode: lang, query: query, showCalls: showCalls, hiddenChatCount: hiddenChatCount)
        }
        // The first screen has its name under the logo.
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(category?.title(lang) ?? ""), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: category != nil)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    endSearchEditingImpl = { [weak controller] in
        controller?.view.endEditing(true)
    }
    openLinkImpl = { [weak controller] url in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: presentationData, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    openCategoryImpl = { [weak controller] category in
        if case .notifications = category {
            controller?.push(bubblesPushRelayController(context: context))
        } else {
            controller?.push(bubblesSettingsController(context: context, category: category))
        }
    }
    openScreenImpl = { [weak controller] screen in
        controller?.view.endEditing(true)
        switch screen {
        case .hiddenChats:
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let reason = bubblesL(presentationData.strings.baseLanguageCode, "Открыть скрытые чаты", "Відкрити приховані чати", "Open hidden chats")
            BubblesChatLock.authenticate(reason: reason, peerId: nil, completion: { success in
                guard success, let controller else {
                    return
                }
                controller.push(bubblesHiddenChatsController(context: context))
            })
        case .browser:
            controller?.push(webBrowserSettingsController(context: context))
        case .winterWallpapers:
            controller?.push(ThemeColorsGridController(context: context))
        case .notifications:
            controller?.push(bubblesPushRelayController(context: context))
        case .reactions:
            controller?.push(bubblesReactionsController(context: context))
        case .homeScreen:
            controller?.push(bubblesHomeScreenContactsController(context: context))
        case .inlineApps:
            controller?.push(bubblesInlineAppsController(context: context))
        case .about:
            controller?.push(bubblesAboutController(context: context))
        }
    }
    return controller
}
