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

/// Bubbles' own settings (Settings ▸ Bubbles): tabs, chat list, camera options and the developers' links.
private final class BubblesSettingsControllerArguments {
    let updateShowCalls: (Bool) -> Void
    let toggle: (BubblesSettingsToggle, Bool) -> Void
    let openLink: (String) -> Void

    init(updateShowCalls: @escaping (Bool) -> Void, toggle: @escaping (BubblesSettingsToggle, Bool) -> Void, openLink: @escaping (String) -> Void) {
        self.updateShowCalls = updateShowCalls
        self.toggle = toggle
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
        }
    }
}

private enum BubblesSettingsSection: Int32 {
    case tabs
    case chats
    case camera
    case developers
}

private struct BubblesSettingsStrings {
    let tabsHeader: String
    let contacts: String
    let calls: String
    let news: String
    let tabsFooter: String
    let chatsHeader: String
    let folderTabs: String
    let storySwipe: String
    let chatsFooter: String
    let cameraHeader: String
    let roundZoom: String
    let cameraPreview: String
    let cameraFooter: String
    let developersHeader: String
    let channel: String
    let chat: String

    init(languageCode: String) {
        if languageCode.hasPrefix("ru") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакты"
            self.calls = "Звонки"
            self.news = "Новости"
            self.tabsFooter = "Чаты и Настройки есть всегда. Остальные вкладки открываются кнопкой справа от поиска. Новости появляются, только если их включил Telegram, и тогда заменяют Контакты."
            self.chatsHeader = "ЧАТЫ"
            self.folderTabs = "Папки над списком"
            self.storySwipe = "Свайп историй"
            self.chatsFooter = "Без папок над списком они переключаются кнопкой справа вверху, как в Сообщениях. Свайп историй: свайп вправо по списку чатов открывает камеру историй. Сами истории появляются, если потянуть список вниз."
            self.cameraHeader = "КАМЕРА"
            self.roundZoom = "Зум при записи кружков"
            self.cameraPreview = "Предпросмотр камеры"
            self.cameraFooter = "Зум — полоска под кружком во время записи. Без предпросмотра в меню вложений вместо живой камеры кнопка."
            self.developersHeader = "DEVELOPER"
            self.channel = "Канал"
            self.chat = "Чат"
        } else if languageCode.hasPrefix("uk") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакти"
            self.calls = "Дзвінки"
            self.news = "Новини"
            self.tabsFooter = "Чати та Налаштування є завжди. Інші вкладки відкриваються кнопкою праворуч від пошуку. Новини з'являються, лише якщо їх увімкнув Telegram, і тоді замінюють Контакти."
            self.chatsHeader = "ЧАТИ"
            self.folderTabs = "Папки над списком"
            self.storySwipe = "Свайп історій"
            self.chatsFooter = "Без папок над списком вони перемикаються кнопкою праворуч угорі, як у Повідомленнях. Свайп історій: свайп праворуч по списку чатів відкриває камеру історій. Самі історії з'являються, якщо потягнути список униз."
            self.cameraHeader = "КАМЕРА"
            self.roundZoom = "Зум під час запису кружечків"
            self.cameraPreview = "Попередній перегляд камери"
            self.cameraFooter = "Зум — смужка під кружечком під час запису. Без перегляду в меню вкладень замість живої камери кнопка."
            self.developersHeader = "DEVELOPER"
            self.channel = "Канал"
            self.chat = "Чат"
        } else {
            self.tabsHeader = "TABS"
            self.contacts = "Contacts"
            self.calls = "Calls"
            self.news = "News"
            self.tabsFooter = "Chats and Settings are always there. The other tabs open from the button beside Search. News appears only where Telegram turns it on, and then takes Contacts' place."
            self.chatsHeader = "CHATS"
            self.folderTabs = "Folders Above Chats"
            self.storySwipe = "Story Swipe"
            self.chatsFooter = "Without folders above chats they switch from the button at the top right, as in Messages. Story Swipe: swiping right on the chat list opens the story camera. Stories themselves show when you pull the list down."
            self.cameraHeader = "CAMERA"
            self.roundZoom = "Zoom for Video Messages"
            self.cameraPreview = "Camera Preview"
            self.cameraFooter = "Zoom is a slider under the round video while it records. Without the preview, the attachment menu shows a camera button instead of the live camera."
            self.developersHeader = "DEVELOPER"
            self.channel = "Channel"
            self.chat = "Chat"
        }
    }
}

private let bubblesChannelLink = "https://t.me/cybernbr"
private let bubblesChatLink = "https://t.me/cyberneighborchat"

private enum BubblesSettingsEntry: ItemListNodeEntry {
    case header(Int32, BubblesSettingsSection, String)
    case footer(Int32, BubblesSettingsSection, String)
    case calls(String, Bool)
    case toggle(Int32, BubblesSettingsSection, BubblesSettingsToggle, String, Bool)
    case link(Int32, String, String, String)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _), let .footer(_, section, _), let .toggle(_, section, _, _, _):
            return section.rawValue
        case .calls:
            return BubblesSettingsSection.tabs.rawValue
        case .link:
            return BubblesSettingsSection.developers.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case let .header(id, _, _), let .footer(id, _, _), let .toggle(id, _, _, _, _), let .link(id, _, _, _):
            return id
        case .calls:
            return 2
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
        case let .calls(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowCalls(value)
            })
        case let .toggle(_, _, toggle, title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggle(toggle, value)
            })
        case let .link(_, title, label, url):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openLink(url)
            })
        }
    }
}

public func bubblesSettingsController(context: AccountContext) -> ViewController {
    // Bumped on every change of a device switch, so the list reads the new values.
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var currentRevision = 0
    var openLinkImpl: ((String) -> Void)?

    let arguments = BubblesSettingsControllerArguments(
        updateShowCalls: { value in
            let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
                return settings.withUpdatedShowTab(value)
            }).start()
        },
        toggle: { toggle, value in
            toggle.set(value)
            currentRevision += 1
            revision.set(currentRevision)
        },
        openLink: { url in
            openLinkImpl?(url)
        }
    )

    let showCalls = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
    |> map { sharedData -> Bool in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self)?.showTab ?? CallListSettings.defaultSettings.showTab
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, showCalls, revision.get())
    |> map { presentationData, showCalls, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = BubblesSettingsStrings(languageCode: presentationData.strings.baseLanguageCode)
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("Bubbles"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let entries: [BubblesSettingsEntry] = [
            .header(0, .tabs, strings.tabsHeader),
            .toggle(1, .tabs, .contacts, strings.contacts, BubblesSettingsToggle.contacts.value),
            .calls(strings.calls, showCalls),
            .toggle(3, .tabs, .news, strings.news, BubblesSettingsToggle.news.value),
            .footer(4, .tabs, strings.tabsFooter),
            .header(5, .chats, strings.chatsHeader),
            .toggle(6, .chats, .folderTabs, strings.folderTabs, BubblesSettingsToggle.folderTabs.value),
            .toggle(7, .chats, .storySwipe, strings.storySwipe, BubblesSettingsToggle.storySwipe.value),
            .footer(8, .chats, strings.chatsFooter),
            .header(9, .camera, strings.cameraHeader),
            .toggle(10, .camera, .roundZoom, strings.roundZoom, BubblesSettingsToggle.roundZoom.value),
            .toggle(11, .camera, .cameraPreview, strings.cameraPreview, BubblesSettingsToggle.cameraPreview.value),
            .footer(12, .camera, strings.cameraFooter),
            .header(13, .developers, strings.developersHeader),
            .link(14, strings.channel, "rdarchik", bubblesChannelLink),
            .link(15, strings.chat, "@cyberneighborchat", bubblesChatLink)
        ]
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    openLinkImpl = { [weak controller] url in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: presentationData, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    return controller
}
