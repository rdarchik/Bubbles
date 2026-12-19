import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext

/// Bubbles' own release number; the Telegram release it is built on comes from the bundle.
public let bubblesAppVersion = "1.6.1"

/// "1.7 (13.5)": Bubbles' release, then the Telegram release under it.
public func bubblesVersionString() -> String {
    let telegramVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
    return telegramVersion.isEmpty ? bubblesAppVersion : "\(bubblesAppVersion) (\(telegramVersion))"
}

private let bubblesAboutChannelLink = "https://t.me/bubblesios"
private let bubblesAboutDeveloperLink = "https://t.me/rdarov"
private let bubblesAboutTelegramSourceLink = "https://github.com/TelegramMessenger/Telegram-iOS"
private let bubblesAboutGhostgramLink = "https://t.me/ghostgram"

private func aboutL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    if languageCode.hasPrefix("ru") {
        return ru
    } else if languageCode.hasPrefix("uk") {
        return uk
    } else {
        return en
    }
}

private final class BubblesAboutArguments {
    let openLink: (String) -> Void

    init(openLink: @escaping (String) -> Void) {
        self.openLink = openLink
    }
}

private enum BubblesAboutSection: Int32 {
    case version
    case links
    case license
    case thanks
}

private enum BubblesAboutEntry: ItemListNodeEntry {
    case header(Int32, BubblesAboutSection, String)
    case footer(Int32, BubblesAboutSection, String)
    case version(Int32, String, String)
    case link(Int32, BubblesAboutSection, String, String, String)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _), let .footer(_, section, _), let .link(_, section, _, _, _):
            return section.rawValue
        case .version:
            return BubblesAboutSection.version.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case let .header(id, _, _), let .footer(id, _, _), let .version(id, _, _), let .link(id, _, _, _, _):
            return id
        }
    }

    static func <(lhs: BubblesAboutEntry, rhs: BubblesAboutEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesAboutArguments
        switch self {
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .version(_, title, value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: value, sectionId: self.section, style: .blocks, disclosureStyle: .none, action: nil)
        case let .link(_, _, title, label, url):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: label, sectionId: self.section, style: .blocks, action: {
                arguments.openLink(url)
            })
        }
    }
}

private func bubblesAboutEntries(languageCode lang: String) -> [BubblesAboutEntry] {
    var entries: [BubblesAboutEntry] = []
    var id: Int32 = 0
    func next() -> Int32 {
        id += 1
        return id
    }

    entries.append(.version(next(), aboutL(lang, "Версия", "Версія", "Version"), bubblesVersionString()))

    entries.append(.header(next(), .links, aboutL(lang, "ССЫЛКИ", "ПОСИЛАННЯ", "LINKS")))
    entries.append(.link(next(), .links, aboutL(lang, "Канал", "Канал", "Channel"), "@bubblesios", bubblesAboutChannelLink))
    entries.append(.link(next(), .links, aboutL(lang, "Разработчик", "Розробник", "Developer"), "@rdarov", bubblesAboutDeveloperLink))

    entries.append(.header(next(), .license, aboutL(lang, "ЛИЦЕНЗИЯ", "ЛІЦЕНЗІЯ", "LICENSE")))
    entries.append(.link(next(), .license, aboutL(lang, "Исходный код Telegram", "Вихідний код Telegram", "Telegram Source Code"), "", bubblesAboutTelegramSourceLink))
    entries.append(.footer(next(), .license, aboutL(lang,
        "Bubbles основан на Telegram для iOS и распространяется по лицензии GNU GPL версии 2.",
        "Bubbles заснований на Telegram для iOS і поширюється за ліцензією GNU GPL версії 2.",
        "Bubbles is based on Telegram for iOS and is distributed under the GNU GPL version 2.")))

    entries.append(.header(next(), .thanks, aboutL(lang, "БЛАГОДАРНОСТИ", "ПОДЯКИ", "THANKS")))
    entries.append(.link(next(), .thanks, "Ghostgram", "@ghostgram", bubblesAboutGhostgramLink))
    return entries
}

/// Settings ▸ Bubbles ▸ About: the version, the developer's links, the licence and thanks.
public func bubblesAboutController(context: AccountContext) -> ViewController {
    var openLinkImpl: ((String) -> Void)?
    let arguments = BubblesAboutArguments(openLink: { url in
        openLinkImpl?(url)
    })

    let signal = context.sharedContext.presentationData
    |> map { presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(aboutL(lang, "О приложении", "Про застосунок", "About")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: bubblesAboutEntries(languageCode: lang), style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    openLinkImpl = { [weak controller] url in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        context.sharedContext.openExternalUrl(context: context, urlContext: .generic, url: url, forceExternal: false, presentationData: presentationData, navigationController: controller?.navigationController as? NavigationController, dismissInput: {})
    }
    return controller
}
