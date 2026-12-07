import Foundation
import UIKit
import SwiftSignalKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import UndoUI
import BubblesNickBadge

/// Bubbles: what a tapped name badge means, in a bulletin over the open screen.
func presentBubblesNickBadgeBulletin(context: AccountContext, peerId: EnginePeer.Id) {
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> deliverOnMainQueue).start(next: { peer in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        guard let peer, let controller = (context.sharedContext.mainWindow?.viewController as? NavigationController)?.topViewController as? ViewController else {
            return
        }
        let name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        guard let image = BubblesNickBadges.image(peerId: peerId, height: 32.0), let caption = BubblesNickBadges.caption(peerId: peerId, name: name, languageCode: presentationData.strings.baseLanguageCode) else {
            return
        }
        // The bulletin reads Markdown, and the name and the badge's line are people's own text: a word joiner between two
        // markup characters keeps them from forming any.
        var text = ""
        for character in caption {
            if let last = text.last, "*_[]()`~|".contains(last), "*_[]()`~|".contains(character) {
                text.append("\u{2060}")
            }
            text.append(character)
        }
        controller.present(UndoOverlayController(presentationData: presentationData, content: .image(image: image, title: nil, text: text, round: false, undoText: nil), elevatedLayout: false, action: { _ in
            return true
        }), in: .current)
    })
}
