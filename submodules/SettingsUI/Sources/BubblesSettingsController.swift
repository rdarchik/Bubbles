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

    init(updateShowContacts: @escaping (Bool) -> Void, updateShowCalls: @escaping (Bool) -> Void) {
        self.updateShowContacts = updateShowContacts
        self.updateShowCalls = updateShowCalls
    }
}

private enum BubblesSettingsSection: Int32 {
    case tabs
}

private struct BubblesSettingsStrings {
    let tabsHeader: String
    let contacts: String
    let calls: String
    let tabsFooter: String

    init(languageCode: String) {
        if languageCode.hasPrefix("ru") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакты"
            self.calls = "Звонки"
            self.tabsFooter = "Чаты и Настройки есть всегда. Остальные вкладки открываются кнопкой справа от поиска."
        } else if languageCode.hasPrefix("uk") {
            self.tabsHeader = "ВКЛАДКИ"
            self.contacts = "Контакти"
            self.calls = "Дзвінки"
            self.tabsFooter = "Чати та Налаштування є завжди. Інші вкладки відкриваються кнопкою праворуч від пошуку."
        } else {
            self.tabsHeader = "TABS"
            self.contacts = "Contacts"
            self.calls = "Calls"
            self.tabsFooter = "Chats and Settings are always there. The other tabs open from the button beside Search."
        }
    }
}

private enum BubblesSettingsEntry: ItemListNodeEntry {
    case tabsHeader(String)
    case contacts(String, Bool)
    case calls(String, Bool)
    case tabsFooter(String)

    var section: ItemListSectionId {
        return BubblesSettingsSection.tabs.rawValue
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
        case let .tabsFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

public func bubblesSettingsController(context: AccountContext) -> ViewController {
    let showContacts = ValuePromise<Bool>(BubblesTabSettings.showContactsTab, ignoreRepeated: true)

    let arguments = BubblesSettingsControllerArguments(
        updateShowContacts: { value in
            BubblesTabSettings.showContactsTab = value
            showContacts.set(value)
        },
        updateShowCalls: { value in
            let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { settings in
                return settings.withUpdatedShowTab(value)
            }).start()
        }
    )

    let showCalls = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.callListSettings])
    |> map { sharedData -> Bool in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.callListSettings]?.get(CallListSettings.self)?.showTab ?? CallListSettings.defaultSettings.showTab
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, showContacts.get(), showCalls)
    |> map { presentationData, showContacts, showCalls -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = BubblesSettingsStrings(languageCode: presentationData.strings.baseLanguageCode)
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("Bubbles"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let entries: [BubblesSettingsEntry] = [
            .tabsHeader(strings.tabsHeader),
            .contacts(strings.contacts, showContacts),
            .calls(strings.calls, showCalls),
            .tabsFooter(strings.tabsFooter)
        ]
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    return ItemListController(context: context, state: signal)
}
