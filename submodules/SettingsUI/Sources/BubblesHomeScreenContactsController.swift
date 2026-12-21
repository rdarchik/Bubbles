import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import ItemListPeerItem
import PresentationDataUtils
import AccountContext

/// Bubbles: the up to three chats the app icon offers when held on the Home Screen, as Messages offers its people
/// (`BubblesTabSettings.homeScreenPeerIds`). With none picked, the icon offers the frequent contacts.
private final class BubblesHomeScreenContactsArguments {
    let context: AccountContext
    let add: () -> Void
    let remove: (EnginePeer.Id) -> Void
    let setRevealed: (EnginePeer.Id?) -> Void

    init(context: AccountContext, add: @escaping () -> Void, remove: @escaping (EnginePeer.Id) -> Void, setRevealed: @escaping (EnginePeer.Id?) -> Void) {
        self.context = context
        self.add = add
        self.remove = remove
        self.setRevealed = setRevealed
    }
}

private enum BubblesHomeScreenContactsEntry: ItemListNodeEntry {
    case peer(Int32, EnginePeer, String, Bool)
    case add(String)
    case footer(String)

    var section: ItemListSectionId {
        return 0
    }

    var stableId: Int64 {
        switch self {
        case let .peer(_, peer, _, _):
            return peer.id.toInt64()
        case .add:
            return Int64.max - 1
        case .footer:
            return Int64.max
        }
    }

    private var order: Int32 {
        switch self {
        case let .peer(index, _, _, _):
            return index
        case .add:
            return Int32.max - 1
        case .footer:
            return Int32.max
        }
    }

    static func ==(lhs: BubblesHomeScreenContactsEntry, rhs: BubblesHomeScreenContactsEntry) -> Bool {
        switch lhs {
        case let .peer(lhsIndex, lhsPeer, lhsTitle, lhsRevealed):
            if case let .peer(rhsIndex, rhsPeer, rhsTitle, rhsRevealed) = rhs {
                return lhsIndex == rhsIndex && lhsPeer == rhsPeer && lhsTitle == rhsTitle && lhsRevealed == rhsRevealed
            }
            return false
        case let .add(text):
            if case .add(text) = rhs {
                return true
            }
            return false
        case let .footer(text):
            if case .footer(text) = rhs {
                return true
            }
            return false
        }
    }

    static func <(lhs: BubblesHomeScreenContactsEntry, rhs: BubblesHomeScreenContactsEntry) -> Bool {
        return lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesHomeScreenContactsArguments
        switch self {
        case let .peer(_, peer, removeTitle, revealed):
            return ItemListPeerItem(presentationData: presentationData, systemStyle: .glass, dateTimeFormat: PresentationDateTimeFormat(), nameDisplayOrder: .firstLast, context: arguments.context, peer: peer, aliasHandling: .threatSelfAsSaved, presence: nil, text: .none, label: .none, editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: revealed), revealOptions: ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .destructive, title: removeTitle, action: {
                arguments.remove(peer.id)
            })]), switchValue: nil, enabled: true, selectable: false, sectionId: self.section, action: nil, setPeerIdWithRevealedOptions: { peerId, _ in
                arguments.setRevealed(peerId)
            }, removePeer: { peerId in
                arguments.remove(peerId)
            }, hasTopStripe: false, noInsets: false)
        case let .add(text):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.add()
            })
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func bubblesHomeL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    return BubblesChatLock.localized(languageCode, ru, uk, en)
}

func bubblesHomeScreenContactsController(context: AccountContext) -> ViewController {
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var currentRevision = 0
    let revealedPeerId = ValuePromise<EnginePeer.Id?>(nil)
    var addImpl: (() -> Void)?

    let arguments = BubblesHomeScreenContactsArguments(context: context, add: {
        addImpl?()
    }, remove: { peerId in
        BubblesTabSettings.homeScreenPeerIds = BubblesTabSettings.homeScreenPeerIds.filter { $0 != peerId.toInt64() }
        revealedPeerId.set(nil)
        currentRevision += 1
        revision.set(currentRevision)
    }, setRevealed: { peerId in
        revealedPeerId.set(peerId)
    })

    let peers = revision.get()
    |> mapToSignal { _ -> Signal<[EnginePeer], NoError> in
        let ids = BubblesTabSettings.homeScreenPeerIds.map { EnginePeer.Id($0) }
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
        |> map { peerMap -> [EnginePeer] in
            return ids.compactMap { peerMap[$0] ?? nil }
        }
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, peers, revealedPeerId.get())
    |> map { presentationData, peers, revealedPeerId -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesHomeL(lang, "Контакты на иконке", "Контакти на іконці", "Home Screen Contacts")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        var entries: [BubblesHomeScreenContactsEntry] = []
        let removeTitle = bubblesHomeL(lang, "Убрать", "Прибрати", "Remove")
        for (index, peer) in peers.enumerated() {
            entries.append(.peer(Int32(index), peer, removeTitle, revealedPeerId == peer.id))
        }
        if peers.count < 3 {
            entries.append(.add(bubblesHomeL(lang, "Добавить чат", "Додати чат", "Add Chat")))
        }
        entries.append(.footer(bubblesHomeL(lang,
            "До трёх чатов появляются в меню, когда удерживаешь иконку Bubbles на экране «Домой», как люди у Сообщений. Если ничего не выбрано, там будут частые контакты. Смахните чат влево, чтобы убрать его.",
            "До трьох чатів з'являються в меню, коли утримуєш іконку Bubbles на екрані «Додому», як люди в Повідомленнях. Якщо нічого не вибрано, там будуть часті контакти. Змахніть чат ліворуч, щоб прибрати його.",
            "Up to three chats appear in the menu when you hold the Bubbles icon on the Home Screen, as people do for Messages. With none picked, it shows your frequent contacts. Swipe a chat left to remove it.")))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    addImpl = { [weak controller] in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let picker = context.sharedContext.makePeerSelectionController(PeerSelectionControllerParams(context: context, filter: [.excludeSecretChats, .removeSearchHeader, .doNotSearchMessages], hasContactSelector: false, title: bubblesHomeL(presentationData.strings.baseLanguageCode, "Выберите чат", "Виберіть чат", "Choose Chat")))
        picker.peerSelected = { [weak picker] peer, _ in
            var ids = BubblesTabSettings.homeScreenPeerIds.filter { $0 != peer.id.toInt64() }
            if ids.count < 3 {
                ids.append(peer.id.toInt64())
            }
            BubblesTabSettings.homeScreenPeerIds = ids
            currentRevision += 1
            revision.set(currentRevision)
            picker?.dismiss()
        }
        controller?.push(picker)
    }
    return controller
}
