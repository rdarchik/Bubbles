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

/// Bubbles' own settings (Settings ▸ Bubbles): for now which tabs the bar's tab button opens.
private final class BubblesSettingsControllerArguments {
    let updateShowContacts: (Bool) -> Void
    let updateShowCalls: (Bool) -> Void
    let updateShowFolderTabs: (Bool) -> Void

    init(updateShowContacts: @escaping (Bool) -> Void, updateShowCalls: @escaping (Bool) -> Void, updateShowFolderTabs: @escaping (Bool) -> Void) {
        self.updateShowContacts = updateShowContacts
        self.updateShowCalls = updateShowCalls
        self.updateShowFolderTabs = updateShowFolderTabs
    }
}

private enum BubblesSettingsSection: Int32 {
    case tabs
    case chats
}

private struct BubblesSettingsStrings {
    let tabsHeader: String
    let contacts: String
    let calls: String
    let tabsFooter: String
    let chatsHeader: String
    let folderTabs: String
    let chatsFooter: String

    init(languageCode: String) {
        if languageCode.hasPrefix("ru") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакты"
            self.calls = "Звонки"
            self.tabsFooter = "Чаты и Настройки есть всегда. Остальные вкладки открываются кнопкой справа от поиска."
            self.chatsHeader = "ЧАТЫ"
            self.folderTabs = "Папки над списком"
            self.chatsFooter = "Без этого папки переключаются кнопкой справа вверху, как в Сообщениях."
        } else if languageCode.hasPrefix("uk") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакти"
            self.calls = "Дзвінки"
            self.tabsFooter = "Чати та Налаштування є завжди. Інші вкладки відкриваються кнопкою праворуч від пошуку."
            self.chatsHeader = "ЧАТИ"
            self.folderTabs = "Папки над списком"
            self.chatsFooter = "Без цього папки перемикаються кнопкою праворуч угорі, як у Повідомленнях."
        } else {
            self.tabsHeader = "TABS"
            self.contacts = "Contacts"
            self.calls = "Calls"
            self.tabsFooter = "Chats and Settings are always there. The other tabs open from the button beside Search."
            self.chatsHeader = "CHATS"
            self.folderTabs = "Folders Above Chats"
            self.chatsFooter = "When off, folders switch from the button at the top right, as in Messages."
        }
    }
}

private enum BubblesSettingsEntry: ItemListNodeEntry {
    case tabsHeader(String)
    case contacts(String, Bool)
    case calls(String, Bool)
    case tabsFooter(String)
    case chatsHeader(String)
    case folderTabs(String, Bool)
    case chatsFooter(String)

    var section: ItemListSectionId {
        switch self {
        case .tabsHeader, .contacts, .calls, .tabsFooter:
            return BubblesSettingsSection.tabs.rawValue
        case .chatsHeader, .folderTabs, .chatsFooter:
            return BubblesSettingsSection.chats.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case .tabsHeader:
            return 0
        case .contacts:
            return 1
        case .calls:
            return 2
        case .tabsFooter:
            return 3
        case .chatsHeader:
            return 4
        case .folderTabs:
            return 5
        case .chatsFooter:
            return 6
        }
    }

    static func <(lhs: BubblesSettingsEntry, rhs: BubblesSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesSettingsControllerArguments
        switch self {
        case let .tabsHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .contacts(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowContacts(value)
            })
        case let .calls(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowCalls(value)
            })
        case let .tabsFooter(text), let .chatsFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .chatsHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .folderTabs(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowFolderTabs(value)
            })
        }
    }
}

public func bubblesSettingsController(context: AccountContext) -> ViewController {
    let showContacts = ValuePromise<Bool>(BubblesTabSettings.showContactsTab, ignoreRepeated: true)
    let showFolderTabs = ValuePromise<Bool>(BubblesTabSettings.showFolderTabs, ignoreRepeated: true)

    let arguments = BubblesSettingsControllerArguments(
        updateShowContacts: { value in
            BubblesTabSettings.showContactsTab = value
            showContacts.set(value)
        },
        updateShowCalls: { value in
            let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
                return settings.withUpdatedShowTab(value)
            }).start()
        },
        updateShowFolderTabs: { value in
            BubblesTabSettings.showFolderTabs = value
            showFolderTabs.set(value)
        }
    )

    let showCalls = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
    |> map { sharedData -> Bool in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self)?.showTab ?? CallListSettings.defaultSettings.showTab
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, showContacts.get(), showCalls, showFolderTabs.get())
    |> map { presentationData, showContacts, showCalls, showFolderTabs -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = BubblesSettingsStrings(languageCode: presentationData.strings.baseLanguageCode)
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("Bubbles"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let entries: [BubblesSettingsEntry] = [
            .tabsHeader(strings.tabsHeader),
            .contacts(strings.contacts, showContacts),
            .calls(strings.calls, showCalls),
            .tabsFooter(strings.tabsFooter),
            .chatsHeader(strings.chatsHeader),
            .folderTabs(strings.folderTabs, showFolderTabs),
            .chatsFooter(strings.chatsFooter)
        ]
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    return ItemListController(context: context, state: signal)
}
