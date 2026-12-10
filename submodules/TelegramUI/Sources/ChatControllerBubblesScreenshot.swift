import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import ChatMessageItemView
import PresentationDataUtils
import AlertUI

/// Bubbles: a screenshot of the selected messages (AyuGram's message shots). Selection mode ends first so the
/// check circles and the shifted bubbles are gone; then each selected message is cut out of the chat as it shows
/// (over the chat's own background) and the pieces are stacked into one picture: messages that sit next to each
/// other stay together, others get a small gap. Only messages on screen can be taken.
extension ChatControllerImpl {
    func bubblesScreenshotSelectedMessages() {
        guard let selectedIds = self.presentationInterfaceState.interfaceState.selectionState?.selectedIds, !selectedIds.isEmpty else {
            return
        }
        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { $0.updatedInterfaceState { $0.withoutSelectionState() } })

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: { [weak self] in
            guard let self, self.isNodeLoaded else {
                return
            }
            guard let image = self.bubblesRenderMessages(ids: selectedIds) else {
                let lang = self.presentationData.strings.baseLanguageCode
                let text: String
                if lang.hasPrefix("ru") {
                    text = "Выбранных сообщений нет на экране. Прокрутите к ним и попробуйте ещё раз."
                } else if lang.hasPrefix("uk") {
                    text = "Вибраних повідомлень немає на екрані. Прокрутіть до них і спробуйте ще раз."
                } else {
                    text = "The selected messages are not on screen. Scroll to them and try again."
                }
                self.present(textAlertController(context: self.context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: self.presentationData.strings.Common_OK, action: {})]), in: .window(.root))
                return
            }
            let activityController = UIActivityViewController(activityItems: [image], applicationActivities: nil)
            if let popover = activityController.popoverPresentationController {
                popover.sourceView = self.view
                popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.maxY - 60.0, width: 1.0, height: 1.0)
            }
            self.view.window?.rootViewController?.present(activityController, animated: true)
        })
    }

    private func bubblesRenderMessages(ids: Set<EngineMessage.Id>) -> UIImage? {
        let containerView = self.chatDisplayNode.view
        let historyView = self.chatDisplayNode.historyNode.view
        let visibleRect = historyView.convert(historyView.bounds, to: containerView)

        var frames: [CGRect] = []
        self.chatDisplayNode.historyNode.forEachVisibleItemNode { itemNode in
            guard let itemNode = itemNode as? ChatMessageItemView, let item = itemNode.item, itemNode.view.window != nil else {
                return
            }
            var isSelected = false
            switch item.content {
            case let .message(message, _, _, _, _):
                isSelected = ids.contains(message.id)
            case let .group(messages):
                isSelected = messages.contains(where: { ids.contains($0.0.id) })
            }
            if !isSelected {
                return
            }
            let frame = itemNode.view.convert(itemNode.view.bounds, to: containerView).intersection(visibleRect)
            if !frame.isNull && frame.height > 1.0 {
                frames.append(frame)
            }
        }
        if frames.isEmpty {
            return nil
        }
        frames.sort(by: { $0.minY < $1.minY })

        // What the chat shows now: its background and the messages, without the header and the input panel.
        let size = containerView.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = true
        let backgroundColor = self.presentationData.theme.list.plainBackgroundColor
        let full = UIGraphicsImageRenderer(size: size, format: format).image { context in
            backgroundColor.setFill()
            context.fill(CGRect(origin: CGPoint(), size: size))
            let backgroundView = self.chatDisplayNode.backgroundNode.view
            backgroundView.drawHierarchy(in: backgroundView.convert(backgroundView.bounds, to: containerView), afterScreenUpdates: false)
            // The history view is turned by π (the chat is bottom-up) and drawHierarchy ignores that, so turn it back.
            let cg = context.cgContext
            cg.saveGState()
            cg.translateBy(x: visibleRect.midX, y: visibleRect.midY)
            cg.scaleBy(x: -1.0, y: -1.0)
            historyView.drawHierarchy(in: CGRect(x: -visibleRect.width / 2.0, y: -visibleRect.height / 2.0, width: visibleRect.width, height: visibleRect.height), afterScreenUpdates: false)
            cg.restoreGState()
        }
        guard let fullImage = full.cgImage else {
            return nil
        }

        // Neighbouring messages stay together; a gap marks where unselected ones were left out.
        let gap: CGFloat = 8.0
        let padding: CGFloat = 12.0
        var pieces: [(CGRect, CGFloat)] = []
        var y = padding
        for i in 0 ..< frames.count {
            if i > 0 {
                let distance = frames[i].minY - frames[i - 1].maxY
                y += distance <= 2.0 ? max(0.0, distance) : gap
            }
            pieces.append((frames[i], y))
            y += frames[i].height
        }
        let outputSize = CGSize(width: size.width, height: y + padding)
        let result = UIGraphicsImageRenderer(size: outputSize, format: format).image { context in
            backgroundColor.setFill()
            context.fill(CGRect(origin: CGPoint(), size: outputSize))
            for (frame, originY) in pieces {
                let scale = UIScreenScale
                let pixelRect = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).integral
                guard let cropped = fullImage.cropping(to: pixelRect) else {
                    continue
                }
                UIImage(cgImage: cropped, scale: scale, orientation: .up).draw(in: CGRect(x: frame.minX, y: originY, width: frame.width, height: frame.height))
            }
        }
        return result
    }
}
