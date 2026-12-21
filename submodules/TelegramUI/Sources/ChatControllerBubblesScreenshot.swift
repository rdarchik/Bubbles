import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore

/// Bubbles: the selection panel's snapshot button and the message menu's "Snapshot". Selection mode ends, the messages
/// are read from the database (any of them, on screen or not) and "Snapshot" opens with them (`BubblesMessageSnapshot.swift`).
extension ChatControllerImpl {
    func bubblesScreenshotSelectedMessages() {
        guard let selectedIds = self.presentationInterfaceState.interfaceState.selectionState?.selectedIds, !selectedIds.isEmpty else {
            return
        }
        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { $0.updatedInterfaceState { $0.withoutSelectionState() } })
        self.bubblesScreenshotMessages(ids: Array(selectedIds))
    }

    /// Never for a secret chat's or a copy-protected chat's messages: the callers check.
    func bubblesScreenshotMessages(ids: [EngineMessage.Id]) {
        if ids.isEmpty {
            return
        }
        let _ = (self.context.engine.data.get(EngineDataList(ids.map { TelegramEngine.EngineData.Item.Messages.Message(id: $0) }))
        |> deliverOnMainQueue).startStandalone(next: { [weak self] messages in
            guard let self else {
                return
            }
            let messages = messages.compactMap { $0 }.sorted(by: { $0.index < $1.index })
            if messages.isEmpty {
                return
            }
            let controller = bubblesMessageSnapshotController(context: self.context, messages: messages, chatPresentationData: self.presentationData, chatWallpaper: self.presentationInterfaceState.chatWallpaper)
            self.push(controller)
        })
    }
}
