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

/// Bubbles: the chats hidden from the chat list (`BubblesChatLock.setHidden`), opened from Settings ▸ Bubbles after
/// Face ID. A tap opens the chat; swiping a row left shows it in the list again.
private final class BubblesHiddenChatsArguments {
    let context: AccountContext
    let openChat: (EnginePeer) -> Void
    let unhide: (EnginePeer.Id) -> Void
    let setRevealed: (EnginePeer.Id?) -> Void

    init(context: AccountContext, openChat: @escaping (EnginePeer) -> Void, unhide: @escaping (EnginePeer.Id) -> Void, setRevealed: @escaping (EnginePeer.Id?) -> Void) {
        self.context = context
        self.openChat = openChat
        self.unhide = unhide
        self.setRevealed = setRevealed
    }
}

private enum BubblesHiddenChatsEntry: ItemListNodeEntry {
    case peer(Int32, EnginePeer, Bool)
    case footer(String)

    var section: ItemListSectionId {
        return 0
    }

    var stableId: Int64 {
        switch self {
        case let .peer(_, peer, _):
            return peer.id.toInt64()
        case .footer:
            return Int64.max
        }
    }

    private var order: Int32 {
        switch self {
        case let .peer(index, _, _):
            return index
        case .footer:
            return Int32.max
        }
    }

    static func ==(lhs: BubblesHiddenChatsEntry, rhs: BubblesHiddenChatsEntry) -> Bool {
        switch lhs {
        case let .peer(lhsIndex, lhsPeer, lhsRevealed):
            if case let .peer(rhsIndex, rhsPeer, rhsRevealed) = rhs {
                return lhsIndex == rhsIndex && lhsPeer == rhsPeer && lhsRevealed == rhsRevealed
            }
            return false
        case let .footer(text):
            if case .footer(text) = rhs {
                return true
            }
            return false
        }
    }

    static func <(lhs: BubblesHiddenChatsEntry, rhs: BubblesHiddenChatsEntry) -> Bool {
        return lhs.order < rhs.order
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesHiddenChatsArguments
        switch self {
        case let .peer(_, peer, revealed):
            return ItemListPeerItem(presentationData: presentationData, systemStyle: .glass, dateTimeFormat: PresentationDateTimeFormat(), nameDisplayOrder: .firstLast, context: arguments.context, peer: peer, presence: nil, text: .none, label: .none, editing: ItemListPeerItemEditing(editable: true, editing: false, revealed: revealed), revealOptions: ItemListPeerItemRevealOptions(options: [ItemListPeerItemRevealOption(type: .accent, title: BubblesChatLock.localized(presentationData.strings.baseLanguageCode, "Показать", "Показати", "Unhide"), action: {
                arguments.unhide(peer.id)
            })]), switchValue: nil, enabled: true, selectable: true, sectionId: self.section, action: {
                arguments.openChat(peer)
            }, setPeerIdWithRevealedOptions: { peerId, _ in
                arguments.setRevealed(peerId)
            }, removePeer: { peerId in
                arguments.unhide(peerId)
            }, hasTopStripe: false, hasTopGroupInset: false, noInsets: false)
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func bubblesHiddenL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    return BubblesChatLock.localized(languageCode, ru, uk, en)
}

func bubblesHiddenChatsController(context: AccountContext) -> ViewController {
    let accountPeerId = context.account.peerId.toInt64()
    let revision = ValuePromise<Int>(0, ignoreRepeated: false)
    var currentRevision = 0
    let revealedPeerId = ValuePromise<EnginePeer.Id?>(nil)
    var openChatImpl: ((EnginePeer) -> Void)?

    let arguments = BubblesHiddenChatsArguments(context: context, openChat: { peer in
        openChatImpl?(peer)
    }, unhide: { peerId in
        BubblesChatLock.setHidden(false, accountPeerId: accountPeerId, peerId: peerId.toInt64())
        revealedPeerId.set(nil)
        currentRevision += 1
        revision.set(currentRevision)
    }, setRevealed: { peerId in
        revealedPeerId.set(peerId)
    })

    let peers = revision.get()
    |> mapToSignal { _ -> Signal<[EnginePeer], NoError> in
        let ids = BubblesChatLock.hiddenPeerIds(accountPeerId: accountPeerId).map { EnginePeer.Id($0) }
        return context.engine.data.get(EngineDataMap(ids.map(TelegramEngine.EngineData.Item.Peer.Peer.init(id:))))
        |> map { peerMap -> [EnginePeer] in
            return ids.compactMap { peerMap[$0] ?? nil }
        }
    }

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, peers, revealedPeerId.get())
    |> map { presentationData, peers, revealedPeerId -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesHiddenL(lang, "Скрытые чаты", "Приховані чати", "Hidden Chats")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        var entries: [BubblesHiddenChatsEntry] = []
        for (index, peer) in peers.enumerated() {
            entries.append(.peer(Int32(index), peer, revealedPeerId == peer.id))
        }
        entries.append(.footer(peers.isEmpty ? bubblesHiddenL(lang,
            "Скрытых чатов нет. Чтобы скрыть чат, удержите его в списке чатов ▸ Скрыть чат.",
            "Прихованих чатів немає. Щоб приховати чат, утримайте його у списку чатів ▸ Приховати чат.",
            "No hidden chats. To hide a chat, hold it in the chat list ▸ Hide Chat.") : bubblesHiddenL(lang,
            "Эти чаты не показываются в списке чатов. Смахните чат влево ▸ Показать, чтобы вернуть его в список.",
            "Ці чати не показуються у списку чатів. Змахніть чат ліворуч ▸ Показати, щоб повернути його до списку.",
            "These chats are not shown in the chat list. Swipe a chat left ▸ Unhide to put it back.")))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    openChatImpl = { [weak controller] peer in
        guard let navigationController = controller?.navigationController as? NavigationController else {
            return
        }
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
    }
    return controller
}
