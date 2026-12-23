import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import ContextUI
import UndoUI
import SaveToCameraRoll
import LegacyMediaPickerUI
import PeerAvatarGalleryUI
import ProfileScreen

extension ChatControllerImpl {
    /// Bubbles: a held avatar opens the menu over the person's profile itself (its colours, gifts and name), not
    /// over the photo alone. The photo, or the bare menu, stands in for a peer that has no profile screen.
    func bubblesPresentPeerPreview(peer: EnginePeer, sourceNode: ASDisplayNode, items: [ContextMenuItem], gesture: ContextGesture?) {
        let context = self.context
        let updatedPresentationData = self.updatedPresentationData
        Task { @MainActor [weak self, weak sourceNode] in
            let profile = await context.sharedContext.makePeerInfoController(context: context, updatedPresentationData: updatedPresentationData, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil)
            guard let self, let sourceNode else {
                return
            }

            let source: ContextContentSource
            if let profile {
                // The bar's keys (back, edit) do nothing in a preview. Unseen rather than off: the header stands clear of
                // the bar's height, without which the photo's top is cut off by the preview's edge.
                profile.navigationBar?.alpha = 0.0
                (profile as? ProfileScreen)?.bubblesIsPreview = true
                source = .controller(ChatContextControllerContentSourceImpl(controller: profile, sourceNode: sourceNode, passthroughTouches: false))
            } else if peer.smallProfileImage != nil {
                let galleryController = AvatarGalleryController(context: context, peer: peer, remoteEntries: nil, replaceRootController: { _, _ in
                }, synchronousLoad: true)
                galleryController.setHintWillBePresentedInPreviewingContext(true)
                source = .controller(ChatContextControllerContentSourceImpl(controller: galleryController, sourceNode: sourceNode, passthroughTouches: false))
            } else {
                source = .reference(ChatControllerContextReferenceContentSource(controller: self, sourceView: sourceNode.view, insets: .zero))
            }

            self.canReadHistory.set(false)
            let contextController = makeContextController(presentationData: self.presentationData, source: source, items: .single(ContextController.Items(content: .list(items))), gesture: gesture)
            contextController.dismissed = { [weak self, weak profile] in
                self?.canReadHistory.set(true)
                profile?.viewDidDisappear(false)
            }
            self.presentInGlobalOverlay(contextController)
            // The menu hosts the profile's node without the appearance calls that set its gifts moving. A turn later: the
            // page exists once the menu has laid it out.
            DispatchQueue.main.async { [weak profile] in
                profile?.viewWillAppear(false)
                profile?.viewDidAppear(false)
            }
        }
    }

    /// Bubbles: the button beside a received photo or video, an album's all at once.
    func bubblesSaveMedia(messageIds: [EngineMessage.Id]) {
        let context = self.context
        HapticFeedback().tap()
        let _ = (context.engine.data.get(EngineDataMap(messageIds.map(TelegramEngine.EngineData.Item.Messages.Message.init(id:))))
        |> deliverOnMainQueue).startStandalone(next: { [weak self] messages in
            var signals: [Signal<Float, NoError>] = []
            var exportedFile: FileMediaReference?
            var isVideo = false
            for id in messageIds {
                guard let message = messages[id].flatMap({ $0 }) else {
                    continue
                }
                for media in message.media {
                    if let image = media as? TelegramMediaImage {
                        signals.append(saveToCameraRoll(context: context, userLocation: .peer(id.peerId), mediaReference: .message(message: MessageReference(message._asMessage()), media: image)))
                        break
                    } else if let file = media as? TelegramMediaFile, file.isVideo {
                        isVideo = true
                        signals.append(saveToCameraRoll(context: context, userLocation: .peer(id.peerId), mediaReference: .message(message: MessageReference(message._asMessage()), media: file)))
                        break
                    } else if let file = media as? TelegramMediaFile {
                        if ["image/jpeg", "image/png", "image/heic", "image/heif"].contains(file.mimeType) {
                            signals.append(saveToCameraRoll(context: context, userLocation: .peer(id.peerId), mediaReference: .message(message: MessageReference(message._asMessage()), media: file)))
                        } else {
                            exportedFile = .message(message: MessageReference(message._asMessage()), media: file)
                        }
                        break
                    }
                }
            }
            if let exportedFile {
                self?.bubblesExportFile(exportedFile)
            }
            guard !signals.isEmpty else {
                return
            }
            let _ = (combineLatest(signals)
            |> deliverOnMainQueue).startStandalone(completed: { [weak self, signals, isVideo] in
                guard let self else {
                    return
                }
                let strings = self.presentationData.strings
                let text: String
                if signals.count > 1 {
                    text = strings.Gallery_ImagesAndVideosSaved
                } else {
                    text = isVideo ? strings.Gallery_VideoSaved : strings.Gallery_ImageSaved
                }
                self.controllerInteraction?.displayUndo(.mediaSaved(text: text))
            })
        })
    }

    /// A document goes to Files, under its own name, through the system's picker.
    private func bubblesExportFile(_ fileReference: FileMediaReference) {
        // The button shows once the file is here, so its data is complete.
        let _ = (self.context.engine.resources.data(id: EngineMediaResource.Id(fileReference.media.resource.id))
        |> filter { $0.isComplete }
        |> map { URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path }
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] path in
            guard let self else {
                return
            }
            var fileName = ((fileReference.media.fileName ?? "") as NSString).lastPathComponent
            if fileName.isEmpty || fileName == "." || fileName == ".." || fileName == "/" {
                fileName = "file"
            }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("bubbles-export-\(UUID().uuidString)", isDirectory: true)
            let url = directory.appendingPathComponent(fileName, isDirectory: false)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try FileManager.default.copyItem(atPath: path, toPath: url.path)
            } catch let error {
                Logger.shared.log("Bubbles", "could not prepare a file for export: \(error)")
                return
            }
            let cleanUp = {
                let _ = try? FileManager.default.removeItem(at: directory)
            }
            self.present(legacyICloudFilePicker(theme: self.presentationData.theme, mode: .export, url: url, documentTypes: [], forceDarkTheme: false, dismissed: cleanUp, completion: { _ in
                cleanUp()
            }), in: .window(.root))
        })
    }
}
