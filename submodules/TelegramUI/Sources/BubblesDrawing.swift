import Foundation
import UIKit
import PencilKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ImageCompression

/// Bubbles: a white page to draw on with the system's tools (PencilKit), opened from the "+" menu. The up arrow sends
/// the page as a photo.
final class BubblesDrawingController: UIViewController, PKCanvasViewDelegate, PKToolPickerObserver {
    private let lang: String
    private let send: (UIImage) -> Void

    private let pageView = UIView()
    private let canvasView = PKCanvasView()
    private let toolPicker = PKToolPicker()
    private let closeButton = UIButton(type: .system)
    private let undoButton = UIButton(type: .system)
    private let redoButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)

    init(lang: String, send: @escaping (UIImage) -> Void) {
        self.lang = lang
        self.send = send
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .fullScreen
        self.overrideUserInterfaceStyle = .dark
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        // The page keeps its shape while it is drawn on.
        return UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    private func text(_ ru: String, _ uk: String, _ en: String) -> String {
        return self.lang.hasPrefix("uk") ? uk : (self.lang.hasPrefix("ru") ? ru : en)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black

        self.pageView.backgroundColor = .white
        self.pageView.layer.cornerRadius = 24.0
        self.pageView.layer.cornerCurve = .continuous
        self.pageView.clipsToBounds = true
        self.view.addSubview(self.pageView)

        // The page is white in the dark theme too, so black ink must stay black.
        self.canvasView.overrideUserInterfaceStyle = .light
        self.canvasView.backgroundColor = .clear
        self.canvasView.isOpaque = false
        self.canvasView.drawingPolicy = .anyInput
        self.canvasView.isScrollEnabled = false
        self.canvasView.contentInsetAdjustmentBehavior = .never
        self.canvasView.tool = PKInkingTool(.pen, color: .black, width: 5.0)
        self.canvasView.delegate = self
        self.canvasView.accessibilityLabel = self.text("Лист для рисунка", "Аркуш для малюнка", "Drawing page")
        self.pageView.addSubview(self.canvasView)

        self.setup(self.closeButton, icon: "xmark", label: self.text("Закрыть", "Закрити", "Close"), prominent: false, action: #selector(self.closePressed))
        self.setup(self.undoButton, icon: "arrow.uturn.backward", label: self.text("Отменить", "Скасувати", "Undo"), prominent: false, action: #selector(self.undoPressed))
        self.setup(self.redoButton, icon: "arrow.uturn.forward", label: self.text("Повторить", "Повторити", "Redo"), prominent: false, action: #selector(self.redoPressed))
        self.setup(self.sendButton, icon: "arrow.up", label: self.text("Отправить", "Надіслати", "Send"), prominent: true, action: #selector(self.sendPressed))

        self.toolPicker.colorUserInterfaceStyle = .light
        self.toolPicker.addObserver(self.canvasView)
        self.toolPicker.addObserver(self)
        self.updateButtons()
    }

    private func setup(_ button: UIButton, icon: String, label: String, prominent: Bool, action: Selector) {
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = prominent ? .prominentGlass() : .glass()
        } else {
            configuration = prominent ? .filled() : .gray()
        }
        configuration.cornerStyle = .capsule
        configuration.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold))
        configuration.contentInsets = .zero
        button.configuration = configuration
        button.tintColor = prominent ? .systemBlue : .white
        button.accessibilityLabel = label
        button.addTarget(self, action: action, for: .touchUpInside)
        self.view.addSubview(button)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.toolPicker.setVisible(true, forFirstResponder: self.canvasView)
        self.canvasView.becomeFirstResponder()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = self.view.bounds
        let safe = self.view.safeAreaInsets
        let buttonSize: CGFloat = 44.0
        let side: CGFloat = 16.0
        let top = safe.top + 4.0
        self.closeButton.frame = CGRect(x: safe.left + side, y: top, width: buttonSize, height: buttonSize)
        self.sendButton.frame = CGRect(x: bounds.width - safe.right - side - buttonSize, y: top, width: buttonSize, height: buttonSize)
        self.undoButton.frame = CGRect(x: floor(bounds.midX) - buttonSize - 4.0, y: top, width: buttonSize, height: buttonSize)
        self.redoButton.frame = CGRect(x: floor(bounds.midX) + 4.0, y: top, width: buttonSize, height: buttonSize)

        // A page that has been drawn on does not change under the drawing.
        if self.pageView.bounds.isEmpty || self.canvasView.drawing.strokes.isEmpty {
            let pageTop = top + buttonSize + 12.0
            var bottom = bounds.height - safe.bottom - 12.0
            let obscured = self.toolPicker.frameObscured(in: self.view)
            if !obscured.isNull && !obscured.isEmpty {
                bottom = min(bottom, obscured.minY - 12.0)
            } else if UIDevice.current.userInterfaceIdiom != .pad {
                // The room the tools take once they are in.
                bottom -= 80.0
            }
            self.pageView.frame = CGRect(x: safe.left + 8.0, y: pageTop, width: bounds.width - safe.left - safe.right - 16.0, height: max(100.0, bottom - pageTop))
            self.canvasView.frame = self.pageView.bounds
            self.canvasView.contentSize = self.pageView.bounds.size
        }
    }

    func toolPickerFramesObscuredDidChange(_ toolPicker: PKToolPicker) {
        self.view.setNeedsLayout()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        // The undo is registered after this call.
        DispatchQueue.main.async { [weak self] in
            self?.updateButtons()
        }
    }

    private func updateButtons() {
        self.undoButton.isEnabled = self.canvasView.undoManager?.canUndo ?? false
        self.redoButton.isEnabled = self.canvasView.undoManager?.canRedo ?? false
        self.sendButton.isEnabled = !self.canvasView.drawing.strokes.isEmpty
    }

    @objc private func undoPressed() {
        self.canvasView.undoManager?.undo()
        self.updateButtons()
    }

    @objc private func redoPressed() {
        self.canvasView.undoManager?.redo()
        self.updateButtons()
    }

    @objc private func closePressed() {
        if self.canvasView.drawing.strokes.isEmpty {
            self.dismiss(animated: true)
            return
        }
        let alert = UIAlertController(title: nil, message: self.text("Удалить рисунок?", "Видалити малюнок?", "Discard this drawing?"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: self.text("Удалить", "Видалити", "Discard"), style: .destructive, handler: { [weak self] _ in
            self?.dismiss(animated: true)
        }))
        alert.addAction(UIAlertAction(title: self.text("Продолжить рисовать", "Продовжити малювати", "Keep Drawing"), style: .cancel))
        self.present(alert, animated: true)
    }

    @objc private func sendPressed() {
        guard !self.canvasView.drawing.strokes.isEmpty else {
            return
        }
        self.sendButton.isEnabled = false
        let image = self.renderPage()
        let send = self.send
        self.dismiss(animated: true, completion: {
            send(image)
        })
    }

    /// The page as drawn, its longer side at most 2560 pixels (Telegram's limit for a photo).
    private func renderPage() -> UIImage {
        let page = CGRect(origin: CGPoint(), size: self.canvasView.bounds.size)
        let scale = min(3.0, 2560.0 / max(page.width, page.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        var result = UIImage()
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            let drawing = self.canvasView.drawing.image(from: page, scale: scale)
            result = UIGraphicsImageRenderer(size: page.size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(page)
                drawing.draw(in: page)
            }
        }
        return result
    }
}

extension ChatControllerImpl {
    func bubblesOpenDrawing() {
        self.chatDisplayNode.dismissInput()
        guard let rootController = self.view.window?.rootViewController else {
            return
        }
        var top = rootController
        while let presented = top.presentedViewController {
            top = presented
        }
        top.present(BubblesDrawingController(lang: self.presentationData.strings.baseLanguageCode, send: { [weak self] image in
            self?.bubblesSendDrawing(image)
        }), animated: true)
    }

    private func bubblesSendDrawing(_ image: UIImage) {
        // Progressive, as Telegram's own photos: the chat shows a sent photo from the start of its file, and a plain JPEG
        // cut there is grey below.
        let tempFile = EngineTempBox.shared.tempFile(fileName: "file")
        defer {
            EngineTempBox.shared.dispose(tempFile)
        }
        guard let data = compressImageToJPEG(image, quality: 0.87, tempFilePath: tempFile.path) else {
            return
        }
        self.presentPaidMessageAlertIfNeeded(completion: { [weak self] postpone in
            guard let self else {
                return
            }
            let randomId = Int64.random(in: Int64.min ... Int64.max)
            let resource = LocalFileMediaResource(fileId: randomId)
            self.context.engine.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data)
            let dimensions = PixelDimensions(width: Int32(image.size.width * image.scale), height: Int32(image.size.height * image.scale))
            let media = TelegramMediaImage(
                imageId: EngineMedia.Id(namespace: Namespaces.Media.LocalImage, id: randomId),
                representations: [TelegramMediaImageRepresentation(dimensions: dimensions, resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)],
                immediateThumbnailData: nil,
                reference: nil,
                partialReference: nil,
                flags: []
            )

            // The reply being written goes with it and is cleared once sent.
            self.chatDisplayNode.setupSendActionOnViewUpdate({ [weak self] in
                guard let self else {
                    return
                }
                self.chatDisplayNode.collapseInput()
                self.updateChatPresentationInterfaceState(animated: true, interactive: false, {
                    $0.updatedInterfaceState { $0.withUpdatedReplyMessageSubject(nil).withUpdatedSendMessageEffect(nil).withUpdatedPostSuggestionState(nil) }
                })
            }, nil)
            self.sendMessages([.message(text: "", attributes: [], inlineStickers: [:], mediaReference: .standalone(media: media), threadId: self.chatLocation.threadId, replyToMessageId: self.presentationInterfaceState.interfaceState.replyMessageSubject?.subjectModel, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: [])], media: true, postpone: postpone)
        })
    }
}
