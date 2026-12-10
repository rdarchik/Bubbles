import Foundation
import UIKit
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ContextUI
import OpusBinding
import AudioWaveform
import OverlayStatusController
import PresentationDataUtils
import TelegramUIPreferences

/// Bubbles: a voice message made from media (Ghostgram's idea). With `BubblesTabSettings.mediaVoice` on, the mic
/// button has a third mode; holding it offers a video from the gallery or a file (video or audio), whose sound is
/// encoded as a voice message (Opus in Ogg, with its waveform) and sent like a recorded one, as a reply when one is
/// being written.
extension ChatControllerImpl {
    func bubblesOpenMediaVoiceMenu(sourceView: UIView) {
        let lang = self.presentationData.strings.baseLanguageCode
        let l: (String, String, String) -> String = { ru, uk, en in
            if lang.hasPrefix("ru") {
                return ru
            } else if lang.hasPrefix("uk") {
                return uk
            } else {
                return en
            }
        }
        if !self.bubblesCanSendVoice() {
            self.controllerInteraction?.displayUndo(.info(title: nil, text: self.restrictedSendingContentsText(), timeout: nil, customUndoText: nil))
            return
        }
        let symbol: (String) -> (PresentationTheme) -> UIImage? = { name in
            return { theme in
                return UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .regular))?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
            }
        }
        let items: [ContextMenuItem] = [
            .action(ContextMenuActionItem(text: l("Из галереи", "З галереї", "From Gallery"), icon: symbol("photo.on.rectangle"), action: { [weak self] _, f in
                f(.default)
                self?.bubblesPickMediaVoiceFromGallery()
            })),
            .action(ContextMenuActionItem(text: l("Из файлов", "З файлів", "From Files"), icon: symbol("folder"), action: { [weak self] _, f in
                f(.default)
                self?.bubblesPickMediaVoiceFromFiles()
            }))
        ]
        let contextController = makeContextController(
            presentationData: self.presentationData,
            source: .reference(ChatControllerContextReferenceContentSource(controller: self, sourceView: sourceView, insets: .zero, actionsOnTop: true)),
            items: .single(ContextController.Items(content: .list(items))),
            gesture: nil
        )
        self.presentInGlobalOverlay(contextController)
    }

    private func bubblesCanSendVoice() -> Bool {
        if !self.presentationInterfaceState.voiceMessagesAvailable {
            return false
        }
        if let channel = self.presentationInterfaceState.renderedPeer?.peer as? TelegramChannel {
            return channel.hasBannedPermission(.banSendMedia) == nil && channel.hasBannedPermission(.banSendVoice) == nil
        } else if let group = self.presentationInterfaceState.renderedPeer?.peer as? TelegramGroup {
            return !group.hasBannedPermission(.banSendMedia) && !group.hasBannedPermission(.banSendVoice)
        }
        return true
    }

    private func bubblesPresentPicker(_ picker: UIViewController) {
        self.chatDisplayNode.dismissInput()
        guard let rootController = self.view.window?.rootViewController else {
            return
        }
        var top = rootController
        while let presented = top.presentedViewController {
            top = presented
        }
        top.present(picker, animated: true)
    }

    private func bubblesPickMediaVoiceFromGallery() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .videos
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        let delegate = BubblesMediaVoicePickerDelegate(completion: { [weak self] url in
            self?.bubblesSendMediaVoice(url: url)
        })
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &bubblesMediaVoiceDelegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        self.bubblesPresentPicker(picker)
    }

    private func bubblesPickMediaVoiceFromFiles() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .movie, .audiovisualContent], asCopy: true)
        picker.allowsMultipleSelection = false
        let delegate = BubblesMediaVoicePickerDelegate(completion: { [weak self] url in
            self?.bubblesSendMediaVoice(url: url)
        })
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &bubblesMediaVoiceDelegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        self.bubblesPresentPicker(picker)
    }

    /// Encodes the file's sound and sends it as a voice message (removing the file once read).
    private func bubblesSendMediaVoice(url: URL) {
        let statusController = OverlayStatusController(theme: self.presentationData.theme, type: .loading(cancelled: nil))
        self.present(statusController, in: .window(.root))

        Queue.concurrentDefaultQueue().async { [weak self] in
            let result = bubblesEncodeVoice(url: url)
            try? FileManager.default.removeItem(at: url)
            Queue.mainQueue().async {
                statusController.dismiss()
                guard let self else {
                    return
                }
                guard let result else {
                    let lang = self.presentationData.strings.baseLanguageCode
                    let text: String
                    if lang.hasPrefix("ru") {
                        text = "В этом файле нет звука, который можно отправить."
                    } else if lang.hasPrefix("uk") {
                        text = "У цьому файлі немає звуку, який можна надіслати."
                    } else {
                        text = "This file has no sound that can be sent."
                    }
                    self.controllerInteraction?.displayUndo(.info(title: nil, text: text, timeout: nil, customUndoText: nil))
                    return
                }
                self.bubblesSendEncodedVoice(data: result.data, duration: result.duration, waveform: result.waveform)
            }
        }
    }

    private func bubblesSendEncodedVoice(data: Data, duration: Double, waveform: Data?) {
        let randomId = Int64.random(in: Int64.min ... Int64.max)
        let resource = LocalFileMediaResource(fileId: randomId)
        self.context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)

        // The reply being written goes with it, as with a recorded voice message, and is cleared once sent.
        self.chatDisplayNode.setupSendActionOnViewUpdate({ [weak self] in
            guard let self else {
                return
            }
            self.chatDisplayNode.collapseInput()
            self.updateChatPresentationInterfaceState(animated: true, interactive: false, {
                $0.updatedInterfaceState { $0.withUpdatedReplyMessageSubject(nil).withUpdatedSendMessageEffect(nil).withUpdatedPostSuggestionState(nil) }
            })
        }, nil)

        let file = TelegramMediaFile(fileId: EngineMedia.Id(namespace: Namespaces.Media.LocalFile, id: randomId), partialReference: nil, resource: resource, previewRepresentations: [], videoThumbnails: [], immediateThumbnailData: nil, mimeType: "audio/ogg", size: Int64(data.count), attributes: [.Audio(isVoice: true, duration: Int(duration.rounded()), title: nil, performer: nil, waveform: waveform)], alternativeRepresentations: [])
        self.sendMessages([.message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: file), threadId: self.chatLocation.threadId, replyToMessageId: self.presentationInterfaceState.interfaceState.replyMessageSubject?.subjectModel, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])])
    }
}

private var bubblesMediaVoiceDelegateKey: UInt8 = 0

/// Both pickers' delegate: hands over a local copy of the picked file, or nothing when cancelled.
private final class BubblesMediaVoicePickerDelegate: NSObject, PHPickerViewControllerDelegate, UIDocumentPickerDelegate {
    private let completion: (URL) -> Void

    init(completion: @escaping (URL) -> Void) {
        self.completion = completion
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            return
        }
        let typeIdentifier = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .audiovisualContent) == true }) ?? UTType.movie.identifier
        let completion = self.completion
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier, completionHandler: { url, _ in
            // The provider removes its file when this returns: keep a copy.
            guard let url else {
                return
            }
            let copy = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bubbles-media-voice-\(Int64.random(in: 0 ..< .max)).\(url.pathExtension.isEmpty ? "mov" : url.pathExtension)")
            do {
                try FileManager.default.copyItem(at: url, to: copy)
            } catch {
                return
            }
            Queue.mainQueue().async {
                completion(copy)
            }
        })
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            return
        }
        self.completion(url)
    }
}

private struct BubblesEncodedVoice {
    let data: Data
    let duration: Double
    let waveform: Data?
}

/// The file's sound as 16-bit mono PCM at 48 kHz, in the recorder's 20 ms frames, through Telegram's Ogg Opus
/// writer; the waveform is the recorder's: 100 peaks scaled to 5 bits. Nil without an audio track.
private func bubblesEncodeVoice(url: URL) -> BubblesEncodedVoice? {
    let asset = AVURLAsset(url: url)
    guard let reader = try? AVAssetReader(asset: asset) else {
        return nil
    }
    let audioTracks = asset.tracks(withMediaType: .audio)
    if audioTracks.isEmpty {
        return nil
    }
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48000.0,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false
    ]
    let output = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: settings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else {
        return nil
    }
    reader.add(output)
    guard reader.startReading() else {
        return nil
    }

    let dataItem = TGDataItem()
    let writer = TGOggOpusWriter()
    guard writer.begin(with: dataItem) else {
        return nil
    }

    let frameSize = 1920
    var pending = Data()
    var peaks: [Int16] = []
    var currentPeak: Int16 = 0
    var currentPeakCount = 0
    // 20 ms of samples per peak: enough detail for the 100 bars, whatever the length.
    let samplesPerPeak = 960

    func process(_ bytes: UnsafeRawBufferPointer) {
        let samples = bytes.bindMemory(to: Int16.self)
        for sample in samples {
            let value = sample == Int16.min ? Int16.max : abs(sample)
            if value > currentPeak {
                currentPeak = value
            }
            currentPeakCount += 1
            if currentPeakCount == samplesPerPeak {
                peaks.append(currentPeak)
                currentPeak = 0
                currentPeakCount = 0
            }
        }
    }

    while let sampleBuffer = output.copyNextSampleBuffer() {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            continue
        }
        let length = CMBlockBufferGetDataLength(blockBuffer)
        if length == 0 {
            continue
        }
        var chunk = Data(count: length)
        let status = chunk.withUnsafeMutableBytes { raw -> OSStatus in
            return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: raw.baseAddress!)
        }
        if status != kCMBlockBufferNoErr {
            continue
        }
        pending.append(chunk)
        var offset = 0
        while pending.count - offset >= frameSize {
            pending.withUnsafeMutableBytes { raw in
                let frame = UnsafeMutableRawBufferPointer(rebasing: raw[offset ..< offset + frameSize])
                process(UnsafeRawBufferPointer(frame))
                writer.writeFrame(frame.baseAddress!.assumingMemoryBound(to: UInt8.self), frameByteCount: UInt(frameSize))
            }
            offset += frameSize
        }
        if offset > 0 {
            pending.removeSubrange(0 ..< offset)
        }
    }
    if reader.status == .failed {
        return nil
    }
    if !pending.isEmpty {
        // The last frame, padded with silence.
        pending.append(Data(count: frameSize - pending.count))
        pending.withUnsafeMutableBytes { raw in
            process(UnsafeRawBufferPointer(raw))
            writer.writeFrame(raw.baseAddress!.assumingMemoryBound(to: UInt8.self), frameByteCount: UInt(frameSize))
        }
    }
    if currentPeakCount > 0 {
        peaks.append(currentPeak)
    }
    let duration = writer.encodedDuration()
    guard duration > 0.0, writer.writeFrame(nil, frameByteCount: 0) else {
        return nil
    }

    var waveform: Data?
    if !peaks.isEmpty {
        var scaled = [Int16](repeating: 0, count: 100)
        for i in 0 ..< peaks.count {
            let index = i * 100 / peaks.count
            if scaled[index] < peaks[i] {
                scaled[index] = peaks[i]
            }
        }
        var sum: Int64 = 0
        for sample in scaled {
            sum += Int64(sample)
        }
        let calculatedPeak = max(2500, Int64(Double(sum) * 1.8 / 100.0))
        for i in 0 ..< 100 {
            let value = min(Int64(scaled[i]), calculatedPeak) * 31 / calculatedPeak
            scaled[i] = Int16(clamping: min(31, value))
        }
        let samplesData = scaled.withUnsafeBufferPointer { Data(buffer: $0) }
        let bitstream = AudioWaveform(samples: samplesData, peak: 31).makeBitstream()
        waveform = AudioWaveform(bitstream: bitstream, bitsPerSample: 5).makeBitstream()
    }

    return BubblesEncodedVoice(data: dataItem.data(), duration: duration, waveform: waveform)
}
