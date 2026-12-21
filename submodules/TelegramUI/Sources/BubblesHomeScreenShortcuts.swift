import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramUIPreferences

/// Bubbles: the chats Settings ▸ Bubbles picked for the app icon (`BubblesTabSettings.homeScreenPeerIds`), or the
/// frequent contacts while none are picked, as up to three Home Screen quick actions. Follows the setting as it
/// changes. No photos: SpringBoard drops every picture an app gives a quick action (`SBApplicationShortcutService`
/// keeps them for the system's own apps) and draws a blank disc instead.
func bubblesHomeScreenPeerItems(context: AccountContext) -> Signal<[ApplicationShortcutItem], NoError> {
    let accountPeerId = context.account.peerId
    // Emits again when the setting or a chat's lock changes: a locked or hidden chat must not be named on the Home Screen.
    let pickedIds: Signal<[Int64], NoError> = Signal { subscriber in
        subscriber.putNext(BubblesTabSettings.homeScreenPeerIds)
        let observers = [BubblesTabSettings.didChangeNotification, BubblesChatLock.didChangeNotification].map { name in
            return NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: { _ in
                subscriber.putNext(BubblesTabSettings.homeScreenPeerIds)
            })
        }
        return ActionDisposable {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }
    }
    let isShown: (EnginePeer) -> Bool = { peer in
        let accountId = accountPeerId.toInt64()
        let peerId = peer.id.toInt64()
        return !BubblesChatLock.isLocked(accountPeerId: accountId, peerId: peerId) && !BubblesChatLock.isHidden(accountPeerId: accountId, peerId: peerId)
    }

    return pickedIds
    |> mapToSignal { ids -> Signal<[EnginePeer], NoError> in
        if ids.isEmpty {
            return context.engine.peers.recentPeers()
            |> take(1)
            |> map { recent -> [EnginePeer] in
                if case let .peers(peers) = recent {
                    return Array(peers.map(EnginePeer.init).filter { $0.id != accountPeerId && isShown($0) }.prefix(3))
                }
                return []
            }
        }
        let peerIds = ids.map { EnginePeer.Id($0) }
        return context.engine.data.get(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }))
        |> map { peers -> [EnginePeer] in
            return peerIds.compactMap { peers[$0] ?? nil }.filter(isShown)
        }
    }
    |> map { peers -> [ApplicationShortcutItem] in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        return peers.map { peer in
            let title: String
            let symbolName: String
            if peer.id == context.account.peerId {
                title = presentationData.strings.Conversation_SavedMessages
                symbolName = "bookmark.circle.fill"
            } else {
                title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
                switch peer {
                case .legacyGroup:
                    symbolName = "person.2.circle.fill"
                case let .channel(channel):
                    if case .broadcast = channel.info {
                        symbolName = "megaphone.fill"
                    } else {
                        symbolName = "person.2.circle.fill"
                    }
                default:
                    symbolName = "person.crop.circle.fill"
                }
            }
            return ApplicationShortcutItem(type: .peer, title: title, subtitle: nil, peerId: peer.id.toInt64(), symbolName: symbolName)
        }
    }
}
