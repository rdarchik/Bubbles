import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramPresentationData
import ChatControllerInteraction
import Postbox
import SwiftSignalKit
import AccountContext
import PhotoResources
import ChatInterfaceState
import ChatPresentationInterfaceState
import TelegramUIPreferences
import TextFormat
import ChatMessageItemCommon
import TextNodeWithEntities

/// Bubbles: the Messages reply thread screen — the chat blurred away, and over it only the thread: the message it
/// started from and every reply to it (and to those replies), in order, with a Reply button under them.
final class BubblesThreadOverlayView: UIView, UIGestureRecognizerDelegate {
    struct Entry {
        let id: EngineMessage.Id
        let text: String
        /// The text's formatting and premium emoji; empty when `text` only names the media.
        let entities: [MessageTextEntity]
        let incoming: Bool
        /// Who wrote it, so replies of different people are told apart.
        let authorId: EnginePeer.Id?
        let authorName: String?
        /// The message itself, for a photo or video preview.
        let message: Message?
        /// The words of an earlier message this one answers.
        let quote: Quote?

        struct Quote {
            let messageId: EngineMessage.Id
            let text: String
            let offset: Int?
        }

        init(id: EngineMessage.Id, text: String, entities: [MessageTextEntity] = [], incoming: Bool, authorId: EnginePeer.Id? = nil, authorName: String? = nil, message: Message? = nil, quote: Quote? = nil) {
            self.id = id
            self.text = text
            self.entities = entities
            self.incoming = incoming
            self.authorId = authorId
            self.authorName = authorName
            self.message = message
            self.quote = quote
        }
    }

    /// One thread message: an optional photo/video preview above an optional text bubble, and the author's name
    /// above it when a different person speaks.
    private final class EntryView: UIView {
        let bubble = UIView()
        let textNode = ImmediateTextNodeWithEntities()
        var textConstrainedSize = CGSize()
        let nameLabel = UILabel()
        var imageNode: TransformImageNode?
        var mediaDimensions: CGSize?
        var hasText = false
        var showsName = false
        /// The words others answered, their letters filled with the moving gradient.
        var quotes: [Entry.Quote] = []
        var hasQuote = false
        var quoteNode: LinkHighlightingNode?
        var quoteStyle: BubblesQuoteGradientStyle = .onDark
        let disposable = MetaDisposable()

        deinit {
            self.disposable.dispose()
        }

        func updateQuoteHighlight(style: BubblesQuoteGradientStyle? = nil) {
            if let style {
                self.quoteStyle = style
            }
            var rects: [CGRect] = []
            if self.hasQuote, let layout = self.textNode.cachedLayout, let layoutString = layout.attributedString {
                // Found in the text as it is laid out: a premium emoji is one character there.
                for range in bubblesThreadQuoteRanges(self.quotes, find: { findQuoteRange(layoutString: layoutString, quoteText: $0.text, offset: $0.offset) }) {
                    for letters in bubblesQuoteLetterRanges(string: layoutString, range: range) {
                        rects.append(contentsOf: layout.rangeRects(in: letters)?.rects ?? [])
                    }
                }
            }
            guard !rects.isEmpty else {
                self.quoteNode?.view.removeFromSuperview()
                self.quoteNode = nil
                return
            }
            let quoteNode: LinkHighlightingNode
            if let current = self.quoteNode {
                quoteNode = current
                if current.rects == rects && style == nil {
                    return
                }
            } else {
                quoteNode = LinkHighlightingNode(color: .white)
                quoteNode.useModernPathCalculation = true
                quoteNode.isUserInteractionEnabled = false
                self.quoteNode = quoteNode
                self.bubble.addSubview(quoteNode.view)
                quoteNode.view.alpha = 0.0
                UIView.animate(withDuration: 0.35, delay: 0.25, options: [], animations: {
                    quoteNode.view.alpha = 1.0
                })
            }
            quoteNode.frame = self.textNode.frame
            quoteNode.updateRects(rects)
            // The letters' shapes: the same text, opaque.
            let letters = ImmediateTextNodeWithEntities()
            letters.displaysAsynchronously = false
            letters.maximumNumberOfLines = 0
            if let text = self.textNode.attributedText {
                let opaque = NSMutableAttributedString(attributedString: text)
                opaque.addAttribute(.foregroundColor, value: UIColor.white, range: NSRange(location: 0, length: opaque.length))
                letters.attributedText = opaque
            }
            letters.frame = CGRect(origin: CGPoint(), size: letters.updateLayout(self.textConstrainedSize))
            letters.recursivelyEnsureDisplaySynchronously(true)
            bubblesApplyQuoteGradient(to: quoteNode, source: letters.layer, style: self.quoteStyle)
        }
    }

    private let blurView: BubblesThreadBlurView
    private let dimView = UIView()
    private let scrollView = UIScrollView()
    private let titleLabel = UILabel()
    private let replyButton = UIButton(type: .system)
    private var bubbleViews: [UIView] = []
    /// The arrow that shows behind a message swiped to the right, to reply to it.
    private let replyArrowView = UIImageView()
    private var swipeReachedThreshold = false
    private let swipeThreshold: CGFloat = 56.0
    private let entries: [Entry]
    private let theme: PresentationTheme
    private let context: AccountContext?

    /// Bubbles: shown while a reply is being written (Messages' reply view): the real composer stays under the thread,
    /// so there is no Reply button, and the thread sits right above the composer.
    var isReplyMode = false {
        didSet {
            self.replyButton.isHidden = self.isReplyMode
        }
    }
    /// The message the composer is answering, marked in the thread.
    private(set) var replyTargetId: EngineMessage.Id?

    var dismissed: (() -> Void)?
    /// In reply mode a tap beside the thread closes it (and the reply), as in Messages.
    var backgroundDismissRequested: (() -> Void)?
    var replyTapped: ((EngineMessage.Id) -> Void)?
    var messageTapped: ((EngineMessage.Id) -> Void)?

    init(entries: [Entry], theme: PresentationTheme, isRussian: Bool, context: AccountContext? = nil) {
        self.entries = entries
        self.theme = theme
        self.context = context
        // The same backdrop as a message's menu: its dim, and its blur at the strength set in Settings ▸ Bubbles.
        self.blurView = BubblesThreadBlurView(fraction: CGFloat(BubblesTabSettings.contextMenuBlur), isDark: theme.overallDarkAppearance)
        self.blurView.isUserInteractionEnabled = false
        self.blurView.alpha = 0.0
        super.init(frame: .zero)

        self.addSubview(self.blurView)
        self.dimView.backgroundColor = UIColor(white: 0.0, alpha: theme.overallDarkAppearance ? 0.55 : 0.25)
        self.dimView.alpha = 0.0
        self.addSubview(self.dimView)

        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.addSubview(self.scrollView)

        let replies = max(0, entries.count - 1)
        let title: String
        if isRussian {
            let mod10 = replies % 10
            let mod100 = replies % 100
            let word: String
            if mod10 == 1 && mod100 != 11 {
                word = "ответ"
            } else if (2 ... 4).contains(mod10) && !(12 ... 14).contains(mod100) {
                word = "ответа"
            } else {
                word = "ответов"
            }
            title = "\(replies) \(word)"
        } else {
            title = replies == 1 ? "1 Reply" : "\(replies) Replies"
        }
        self.titleLabel.attributedText = NSAttributedString(string: title, attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .semibold), .foregroundColor: UIColor(white: 1.0, alpha: 0.9)])
        bubblesThreadTextShadow(self.titleLabel.layer)
        self.titleLabel.textAlignment = .center
        self.scrollView.addSubview(self.titleLabel)

        // Names are shown only when more than one person besides us speaks in the thread (a group thread).
        let incomingAuthors = Set(entries.filter { $0.incoming }.compactMap { $0.authorId })
        let showsNames = incomingAuthors.count > 1
        var previousAuthor: EnginePeer.Id?
        var previousIncoming: Bool?
        for entry in entries {
            let view = EntryView()
            let bubble = view.bubble
            bubble.layer.cornerRadius = 18.0
            bubble.layer.cornerCurve = .continuous
            if entry.incoming {
                bubble.backgroundColor = theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0x262628)
            } else {
                bubble.backgroundColor = theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x058eff)
            }
            view.textNode.maximumNumberOfLines = 0
            view.textNode.displaysAsynchronously = false
            view.textNode.isUserInteractionEnabled = false
            view.textNode.visibility = true
            let textColor = entry.incoming ? theme.chat.message.incoming.primaryTextColor : theme.chat.message.outgoing.primaryTextColor

            var visualMedia: Media?
            if let message = entry.message, let context = context {
                for media in message.media {
                    if let image = media as? TelegramMediaImage, let largest = largestImageRepresentation(image.representations) {
                        visualMedia = image
                        view.mediaDimensions = largest.dimensions.cgSize
                        let imageNode = TransformImageNode()
                        imageNode.setSignal(chatMessagePhoto(postbox: context.account.postbox, userLocation: .peer(message.id.peerId), photoReference: .message(message: MessageReference(message), media: image)))
                        view.disposable.set(messageMediaImageInteractiveFetched(context: context, message: message, image: image, resource: largest.resource, userInitiated: false, storeToDownloadsPeerId: nil).startStrict())
                        view.imageNode = imageNode
                        break
                    } else if let file = media as? TelegramMediaFile, file.isVideo, !file.isInstantVideo, let dimensions = file.dimensions {
                        visualMedia = file
                        view.mediaDimensions = dimensions.cgSize
                        let imageNode = TransformImageNode()
                        imageNode.setSignal(mediaGridMessageVideo(postbox: context.account.postbox, userLocation: .peer(message.id.peerId), videoReference: .message(message: MessageReference(message), media: file), autoFetchFullSizeThumbnail: true))
                        view.imageNode = imageNode
                        break
                    }
                }
            }
            let text: String
            if visualMedia != nil {
                // The caption, with its hidden text already dotted out (entry.text is the caption when there is one).
                text = (entry.message?.text.isEmpty ?? true) ? "" : entry.text
            } else {
                text = entry.text
            }
            view.hasText = !text.isEmpty
            if view.hasText {
                self.setText(of: view, entry: entry, color: textColor, linkColor: entry.incoming ? theme.chat.message.incoming.linkTextColor : textColor)
            }
            if let imageNode = view.imageNode {
                imageNode.view.layer.cornerRadius = 18.0
                imageNode.view.layer.cornerCurve = .continuous
                imageNode.view.clipsToBounds = true
                imageNode.view.backgroundColor = theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0x262628)
                view.addSubview(imageNode.view)
            }
            if view.hasText {
                bubble.addSubview(view.textNode.view)
                view.addSubview(bubble)
            }

            // A new speaker: their name over their first message, in the Messages caption style.
            if entry.incoming, showsNames, let name = entry.authorName, (previousIncoming != true || previousAuthor != entry.authorId) {
                view.showsName = true
                view.nameLabel.attributedText = NSAttributedString(string: name, attributes: [.font: UIFont.systemFont(ofSize: 12.0), .foregroundColor: UIColor(white: 1.0, alpha: 0.85)])
                bubblesThreadTextShadow(view.nameLabel.layer)
                view.addSubview(view.nameLabel)
            }
            previousAuthor = entry.authorId
            previousIncoming = entry.incoming

            let tap = UITapGestureRecognizer(target: self, action: #selector(self.bubbleTapped(_:)))
            view.addGestureRecognizer(tap)
            // A swipe to the right replies to this message, as in the chat.
            let pan = UIPanGestureRecognizer(target: self, action: #selector(self.bubblePanned(_:)))
            pan.delegate = self
            view.addGestureRecognizer(pan)
            // The chat's back swipe, which starts anywhere, must not take that swipe and close the chat.
            view.disablesInteractiveTransitionGestureRecognizer = true
            self.scrollView.addSubview(view)
            self.bubbleViews.append(view)
        }

        let arrowConfig = UIImage.SymbolConfiguration(pointSize: 15.0, weight: .semibold)
        self.replyArrowView.image = UIImage(systemName: "arrowshape.turn.up.left.fill", withConfiguration: arrowConfig)?.withRenderingMode(.alwaysTemplate)
        self.replyArrowView.tintColor = theme.list.itemSecondaryTextColor
        self.replyArrowView.contentMode = .center
        self.replyArrowView.alpha = 0.0
        self.replyArrowView.isUserInteractionEnabled = false
        self.scrollView.addSubview(self.replyArrowView)

        let accent = theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? theme.list.itemAccentColor
        self.replyButton.setTitle(isRussian ? "Ответить" : "Reply", for: .normal)
        self.replyButton.titleLabel?.font = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        self.replyButton.setTitleColor(.white, for: .normal)
        self.replyButton.backgroundColor = accent
        self.replyButton.layer.cornerRadius = 22.0
        self.replyButton.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.replyPressed)))
        self.addSubview(self.replyButton)

        let backgroundTap = UITapGestureRecognizer(target: self, action: #selector(self.backgroundTapped(_:)))
        backgroundTap.cancelsTouchesInView = false
        self.scrollView.addGestureRecognizer(backgroundTap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The message's text as the chat draws it: its formatting, links and premium emoji.
    private func setText(of view: EntryView, entry: Entry, color: UIColor, linkColor: UIColor) {
        let size: CGFloat = 17.0
        view.textNode.attributedText = stringWithAppliedEntities(entry.text, entities: entry.entities, baseColor: color, linkColor: linkColor, baseFont: Font.regular(size), linkFont: Font.regular(size), boldFont: Font.semibold(size), italicFont: Font.italic(size), boldItalicFont: Font.semiboldItalic(size), fixedFont: Font.monospace(size), blockQuoteFont: Font.regular(size), message: entry.message)
        if let context = self.context {
            view.textNode.arguments = TextNodeWithEntities.Arguments(context: context, cache: context.animationCache, renderer: context.animationRenderer, placeholderColor: color.withMultipliedAlpha(0.2), attemptSynchronous: true)
        }
    }

    @objc private func bubbleTapped(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view, let index = self.bubbleViews.firstIndex(of: view) else {
            return
        }
        self.messageTapped?(self.entries[index].id)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.view !== self.scrollView else {
            return super.gestureRecognizerShouldBegin(gestureRecognizer)
        }
        // Only a mostly horizontal swipe to the right: vertical drags keep scrolling the thread.
        let velocity = pan.velocity(in: pan.view)
        return velocity.x > 0.0 && abs(velocity.x) > abs(velocity.y) * 1.5
    }

    @objc private func bubblePanned(_ recognizer: UIPanGestureRecognizer) {
        guard let view = recognizer.view, let index = self.bubbleViews.firstIndex(of: view) else {
            return
        }
        let translation = max(0.0, recognizer.translation(in: self).x)
        // Follows the finger up to the threshold, then resists.
        let offset = translation <= self.swipeThreshold ? translation : self.swipeThreshold + (translation - self.swipeThreshold) * 0.25
        switch recognizer.state {
        case .began, .changed:
            view.transform = CGAffineTransform(translationX: offset, y: 0.0)
            let arrowSize = CGSize(width: 28.0, height: 28.0)
            self.replyArrowView.frame = CGRect(x: view.frame.minX - offset / 2.0 - arrowSize.width / 2.0, y: view.center.y - arrowSize.height / 2.0, width: arrowSize.width, height: arrowSize.height)
            let progress = min(1.0, offset / self.swipeThreshold)
            self.replyArrowView.alpha = progress
            let reached = offset >= self.swipeThreshold
            if reached != self.swipeReachedThreshold {
                self.swipeReachedThreshold = reached
                if reached {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                UIView.animate(withDuration: 0.15, animations: {
                    self.replyArrowView.transform = reached ? CGAffineTransform(scaleX: 1.2, y: 1.2) : .identity
                })
            }
        default:
            let reply = recognizer.state == .ended && self.swipeReachedThreshold
            self.swipeReachedThreshold = false
            UIView.animate(withDuration: 0.35, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
                view.transform = .identity
                self.replyArrowView.alpha = 0.0
                self.replyArrowView.transform = .identity
            })
            if reply {
                self.replyTapped?(self.entries[index].id)
            }
        }
    }

    @objc private func backgroundTapped(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: self.scrollView)
        if self.bubbleViews.contains(where: { $0.frame.contains(point) }) {
            return
        }
        if self.isReplyMode {
            self.backgroundDismissRequested?()
        } else {
            self.dismiss()
        }
    }

    func entriesContain(_ id: EngineMessage.Id) -> Bool {
        return self.entries.contains(where: { $0.id == id })
    }

    @objc private func replyPressed() {
        if let last = self.entries.last {
            self.replyTapped?(last.id)
        }
    }

    func layout(size: CGSize, safeInsets: UIEdgeInsets) {
        self.blurView.frame = CGRect(origin: .zero, size: size)
        self.dimView.frame = CGRect(origin: .zero, size: size)
        self.scrollView.frame = CGRect(origin: .zero, size: size)

        let sideInset: CGFloat = 16.0
        let maxBubbleWidth = floor((size.width - sideInset * 2.0) * 0.78)
        let buttonHeight: CGFloat = self.isReplyMode ? 0.0 : 44.0
        let buttonFrame = CGRect(x: sideInset + 40.0, y: size.height - safeInsets.bottom - (self.isReplyMode ? 0.0 : 12.0) - buttonHeight, width: size.width - (sideInset + 40.0) * 2.0, height: buttonHeight)
        self.replyButton.frame = buttonFrame

        var y: CGFloat = 0.0
        let titleHeight: CGFloat = 18.0
        var frames: [CGRect] = []
        y += titleHeight + 12.0
        let nameHeight: CGFloat = 16.0
        let maxMediaWidth: CGFloat = min(240.0, maxBubbleWidth)
        for (index, view) in self.bubbleViews.enumerated() {
            guard let view = view as? EntryView else {
                continue
            }
            let entry = self.entries[index]
            var localY: CGFloat = 0.0
            var width: CGFloat = 0.0
            if view.showsName {
                view.nameLabel.frame = CGRect(x: 12.0, y: 0.0, width: maxBubbleWidth, height: nameHeight)
                localY += nameHeight + 2.0
            }
            var mediaFrame: CGRect?
            if let imageNode = view.imageNode, let dimensions = view.mediaDimensions, dimensions.width > 0.0, dimensions.height > 0.0 {
                var mediaSize = dimensions.aspectFitted(CGSize(width: maxMediaWidth, height: 300.0))
                mediaSize.width = max(120.0, floor(mediaSize.width))
                mediaSize.height = max(80.0, floor(mediaSize.height))
                let frame = CGRect(x: 0.0, y: localY, width: mediaSize.width, height: mediaSize.height)
                mediaFrame = frame
                imageNode.frame = frame
                let apply = imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: dimensions.aspectFilled(mediaSize), boundingSize: mediaSize, intrinsicInsets: UIEdgeInsets()))
                apply()
                localY += mediaSize.height
                width = mediaSize.width
            }
            if view.hasText {
                if mediaFrame != nil {
                    localY += 2.0
                }
                view.textConstrainedSize = CGSize(width: maxBubbleWidth - 28.0, height: .greatestFiniteMagnitude)
                let textSize = view.textNode.updateLayout(view.textConstrainedSize)
                let bubbleSize = CGSize(width: ceil(textSize.width) + 28.0, height: max(36.0, ceil(textSize.height) + 16.0))
                view.bubble.frame = CGRect(x: 0.0, y: localY, width: bubbleSize.width, height: bubbleSize.height)
                view.textNode.frame = CGRect(x: 14.0, y: floor((bubbleSize.height - ceil(textSize.height)) / 2.0), width: ceil(textSize.width), height: ceil(textSize.height))
                view.updateQuoteHighlight()
                localY += bubbleSize.height
                width = max(width, bubbleSize.width)
            }
            // Outgoing media and text hug the right edge of the entry.
            if !entry.incoming {
                if let imageNode = view.imageNode, let frame = mediaFrame {
                    imageNode.frame = frame.offsetBy(dx: width - frame.width, dy: 0.0)
                }
                if view.hasText {
                    view.bubble.frame.origin.x = width - view.bubble.frame.width
                }
            }
            let x = entry.incoming ? sideInset : size.width - sideInset - width
            if index > 0 {
                let previous = self.entries[index - 1]
                let sameSpeaker = previous.incoming == entry.incoming && (!entry.incoming || previous.authorId == entry.authorId)
                y += sameSpeaker ? 4.0 : 14.0
            }
            let frame = CGRect(x: x, y: y, width: max(width, view.showsName ? maxBubbleWidth : width), height: max(localY, 36.0))
            frames.append(frame)
            y += frame.height
        }
        let contentHeight = y
        let topLimit = safeInsets.top + 60.0
        let bottomLimit = buttonFrame.minY - (self.isReplyMode ? 12.0 : 20.0)
        // The thread sits right above the Reply button, as Messages has it, and scrolls when it is taller than the screen.
        let originY = max(topLimit, bottomLimit - contentHeight)
        self.titleLabel.frame = CGRect(x: 0.0, y: originY, width: size.width, height: titleHeight)
        for (index, bubble) in self.bubbleViews.enumerated() where index < frames.count {
            bubble.frame = frames[index].offsetBy(dx: 0.0, dy: originY)
        }
        self.scrollView.contentSize = CGSize(width: size.width, height: max(size.height, originY + contentHeight + (size.height - bottomLimit)))
        if originY + contentHeight > bottomLimit {
            self.scrollView.contentOffset = CGPoint(x: 0.0, y: self.scrollView.contentSize.height - size.height)
        }
    }

    /// Lights the words the reply `id` quotes in the message it answers; for a message that quotes none (its count of
    /// replies was tapped), all the words quoted in the thread.
    func setQuoteSource(_ id: EngineMessage.Id) {
        let quotes: [Entry.Quote]
        if let quote = self.entries.first(where: { $0.id == id })?.quote {
            quotes = [quote]
        } else if self.entries.first?.id == id {
            quotes = self.entries.compactMap { $0.quote }
        } else {
            quotes = []
        }
        for (index, view) in self.bubbleViews.enumerated() where index < self.entries.count {
            guard let view = view as? EntryView, view.hasText else {
                continue
            }
            view.quotes = quotes.filter { $0.messageId == self.entries[index].id }
            let text = self.entries[index].text
            view.hasQuote = !bubblesThreadQuoteRanges(view.quotes, find: { findQuoteRange(string: text, quoteText: $0.text, offset: $0.offset) }).isEmpty
            view.updateQuoteHighlight()
        }
        self.setReplyTarget(self.replyTargetId)
    }

    /// The words lit in the message `id`, for the chat to light too when it goes there.
    func litQuote(messageId: EngineMessage.Id) -> NavigateToMessageParams.Quote? {
        guard let index = self.entries.firstIndex(where: { $0.id == messageId }), let view = self.bubbleViews[index] as? EntryView, let quote = view.quotes.first else {
            return nil
        }
        return NavigateToMessageParams.Quote(string: quote.text, offset: quote.offset)
    }

    func setReplyTarget(_ id: EngineMessage.Id?) {
        self.replyTargetId = id
        let blue = self.theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x058eff)
        let blueText = self.theme.chat.message.outgoing.primaryTextColor
        // Messages' grey bubble for the rest of the thread while a reply is written.
        let gray = self.theme.overallDarkAppearance ? UIColor(rgb: 0x262628) : UIColor(rgb: 0xe9e9eb)
        let grayText = self.theme.overallDarkAppearance ? UIColor(rgb: 0xffffff, alpha: 0.6) : UIColor(rgb: 0x000000, alpha: 0.45)
        for (index, view) in self.bubbleViews.enumerated() where index < self.entries.count {
            guard let view = view as? EntryView else {
                continue
            }
            let entry = self.entries[index]
            let fill: UIColor
            let textColor: UIColor
            var alpha: CGFloat = 1.0
            if let id {
                // The message being answered is blue, the rest of the thread grey and quieter.
                if entry.id == id {
                    fill = blue
                    textColor = blueText
                } else {
                    fill = gray
                    textColor = grayText
                    alpha = view.hasText ? 1.0 : 0.55
                }
            } else if entry.incoming {
                fill = self.theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0x262628)
                textColor = self.theme.chat.message.incoming.primaryTextColor
            } else {
                fill = blue
                textColor = blueText
            }
            // The words around a lit quote step back.
            let dimmedColor = textColor.withAlphaComponent(min(bubblesQuoteDimmedTextAlpha, textColor.alpha))
            if view.hasText {
                let color = view.hasQuote ? dimmedColor : textColor
                let linkColor = id == nil && entry.incoming && !view.hasQuote ? self.theme.chat.message.incoming.linkTextColor : color
                UIView.transition(with: view.textNode.view, duration: 0.2, options: .transitionCrossDissolve, animations: {
                    self.setText(of: view, entry: entry, color: color, linkColor: linkColor)
                    if view.textConstrainedSize.width > 0.0 {
                        let _ = view.textNode.updateLayout(view.textConstrainedSize)
                    }
                })
            }
            if view.hasQuote {
                view.updateQuoteHighlight(style: BubblesQuoteGradientStyle(textColor: textColor, isColoredBubble: fill == blue))
            }
            UIView.animate(withDuration: 0.2, animations: {
                view.bubble.backgroundColor = fill
                view.alpha = alpha
            })
        }
    }

    func animateIn() {
        UIView.animate(withDuration: 0.3, animations: {
            self.blurView.alpha = 1.0
            self.dimView.alpha = 1.0
        })
        for (index, view) in (self.bubbleViews + [self.titleLabel, self.replyButton]).enumerated() {
            view.alpha = 0.0
            view.transform = CGAffineTransform(translationX: 0.0, y: 24.0)
            UIView.animate(withDuration: 0.45, delay: 0.02 * Double(index), usingSpringWithDamping: 0.85, initialSpringVelocity: 0.0, options: [], animations: {
                view.alpha = 1.0
                view.transform = .identity
            })
        }
    }

    func dismiss(completion: (() -> Void)? = nil) {
        self.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.22, animations: {
            self.blurView.alpha = 0.0
            self.dimView.alpha = 0.0
            for view in self.bubbleViews + [self.titleLabel, self.replyButton] {
                view.alpha = 0.0
            }
        }, completion: { _ in
            self.removeFromSuperview()
            self.dismissed?()
            completion?()
        })
    }
}

/// The quoted ranges `find` gives, those that share words joined into one.
private func bubblesThreadQuoteRanges(_ quotes: [BubblesThreadOverlayView.Entry.Quote], find: (BubblesThreadOverlayView.Entry.Quote) -> NSRange?) -> [NSRange] {
    var ranges: [NSRange] = []
    for quote in quotes where !quote.text.isEmpty {
        if var range = find(quote) {
            for other in ranges where NSIntersectionRange(other, range).length > 0 {
                range = NSUnionRange(range, other)
            }
            ranges.removeAll(where: { NSIntersectionRange($0, range).length > 0 })
            ranges.append(range)
        }
    }
    return ranges
}

/// Bubbles: the formatting of what `bubblesThreadText` gives: none for a media's name, and none over hidden text, whose
/// dots a premium emoji would show through.
func bubblesThreadEntities(message: EngineMessage) -> [MessageTextEntity] {
    guard !message.text.isEmpty else {
        return []
    }
    let entities = message.attributes.compactMap { $0 as? TextEntitiesMessageAttribute }.flatMap { $0.entities }
    let hiddenRanges = entities.compactMap { entity -> Range<Int>? in
        if case .Spoiler = entity.type {
            return entity.range
        }
        return nil
    }
    return entities.filter { entity in
        if case .Spoiler = entity.type {
            return false
        }
        if case .CustomEmoji = entity.type {
            return !hiddenRanges.contains(where: { $0.overlaps(entity.range) })
        }
        return true
    }
}

/// Bubbles: what the thread screen shows for a message: its text, or what kind of media it is.
func bubblesThreadText(message: EngineMessage, isRussian: Bool) -> String {
    if !message.text.isEmpty {
        // Hidden text stays hidden here too: each of its characters becomes a dot, as in the faded original.
        var spoilerRanges: [Range<Int>] = []
        for attribute in message.attributes {
            if let attribute = attribute as? TextEntitiesMessageAttribute {
                for entity in attribute.entities {
                    if case .Spoiler = entity.type {
                        spoilerRanges.append(entity.range)
                    }
                }
            }
        }
        if spoilerRanges.isEmpty {
            return message.text
        }
        let hidden = NSMutableString(string: message.text)
        for range in spoilerRanges {
            let lower = max(0, min(range.lowerBound, hidden.length))
            let upper = max(lower, min(range.upperBound, hidden.length))
            if upper > lower {
                hidden.replaceCharacters(in: NSRange(location: lower, length: upper - lower), with: String(repeating: "⠿", count: upper - lower))
            }
        }
        return hidden as String
    }
    for media in message.media {
        if media is TelegramMediaImage {
            return isRussian ? "Фото" : "Photo"
        } else if let file = media as? TelegramMediaFile {
            if file.isVoice {
                return isRussian ? "Аудиосообщение" : "Audio Message"
            } else if file.isInstantVideo || file.isVideo {
                return isRussian ? "Видео" : "Video"
            } else if file.isSticker || file.isAnimatedSticker {
                return isRussian ? "Стикер" : "Sticker"
            } else if let name = file.fileName {
                return name
            }
        }
    }
    return isRussian ? "Вложение" : "Attachment"
}

extension ChatControllerImpl {
    /// Bubbles: the thread `messageId` belongs to — its first message and every reply under it that the chat has
    /// loaded — over the blurred chat.
    func bubblesOpenThread(messageId: EngineMessage.Id) {
        guard self.isNodeLoaded, let entries = self.bubblesThreadEntries(messageId: messageId) else {
            return
        }
        // Where you can write, the thread opens over the chat's own composer (+, the field, voice), answering its newest
        // message, as Messages has it, instead of a Reply button; the keyboard only comes up when the field is tapped.
        if case .standard(.default) = self.presentationInterfaceState.mode, canSendMessagesToChat(self.presentationInterfaceState), entries.count > 1, let last = entries.last, let message = self.chatDisplayNode.historyNode.messageInCurrentHistoryView(last.id)?._asMessage() {
            self.view.endEditing(true)
            self.updateChatPresentationInterfaceState(animated: true, interactive: true, { $0.updatedInterfaceState({
                $0.withUpdatedReplyMessageSubject(ChatInterfaceState.ReplyMessageSubject(messageId: message.id, quote: nil, innerSubject: nil))
            }).updatedReplyMessage(message).updatedSearch(nil) })
            self.bubblesShowReplyThreadIfNeeded(messageId: message.id)
            self.chatDisplayNode.bubblesReplyThreadView?.setQuoteSource(messageId)
            return
        }
        let isRussian = self.presentationData.strings.baseLanguageCode.hasPrefix("ru") || self.presentationData.strings.baseLanguageCode.hasPrefix("uk")
        self.view.endEditing(true)
        let overlay = BubblesThreadOverlayView(entries: entries, theme: self.presentationData.theme, isRussian: isRussian, context: self.context)
        overlay.setQuoteSource(messageId)
        let controller = BubblesThreadController(overlay: overlay)
        overlay.replyTapped = { [weak self, weak overlay] id in
            overlay?.dismiss()
            self?.interfaceInteraction?.setupReplyMessage(id, nil, { _, f in f() })
        }
        overlay.messageTapped = { [weak self, weak overlay] id in
            let quote = overlay?.litQuote(messageId: id)
            overlay?.dismiss()
            self?.controllerInteraction?.navigateToMessage(id, id, NavigateToMessageParams(quote: quote))
        }
        self.present(controller, in: .window(.root))
    }

    /// Bubbles: Messages' reply view. Answering a message that already has replies shows its whole thread over the
    /// blurred chat, right above the composer, while the reply is written; sending or cancelling the reply closes it.
    func bubblesShowReplyThreadIfNeeded(messageId: EngineMessage.Id) {
        guard self.isNodeLoaded else {
            return
        }
        if let current = self.chatDisplayNode.bubblesReplyThreadView {
            if current.entriesContain(messageId) {
                current.setReplyTarget(messageId)
                return
            }
            self.chatDisplayNode.bubblesDismissReplyThread(cancelReply: false)
        }
        guard let entries = self.bubblesThreadEntries(messageId: messageId), entries.count > 1 else {
            return
        }
        let isRussian = self.presentationData.strings.baseLanguageCode.hasPrefix("ru") || self.presentationData.strings.baseLanguageCode.hasPrefix("uk")
        let overlay = BubblesThreadOverlayView(entries: entries, theme: self.presentationData.theme, isRussian: isRussian, context: self.context)
        overlay.isReplyMode = true
        overlay.replyTapped = { [weak self] id in
            // A swipe on another message of the thread answers that one instead.
            self?.interfaceInteraction?.setupReplyMessage(id, nil, { _, f in f() })
        }
        overlay.messageTapped = { [weak self] id in
            guard let self else {
                return
            }
            let quote = self.chatDisplayNode.bubblesReplyThreadView?.litQuote(messageId: id)
            self.chatDisplayNode.bubblesDismissReplyThread(cancelReply: false)
            self.controllerInteraction?.navigateToMessage(id, id, NavigateToMessageParams(quote: quote))
        }
        overlay.backgroundDismissRequested = { [weak self] in
            self?.chatDisplayNode.bubblesDismissReplyThread(cancelReply: true)
        }
        self.chatDisplayNode.bubblesPresentReplyThread(overlay)
        overlay.setReplyTarget(messageId)
    }

    /// Bubbles: the thread `messageId` belongs to — its first message and every reply under it that the chat has
    /// loaded.
    func bubblesThreadEntries(messageId: EngineMessage.Id) -> [BubblesThreadOverlayView.Entry]? {
        var messages: [EngineMessage.Id: EngineMessage] = [:]
        self.chatDisplayNode.historyNode.forEachMessageInCurrentHistoryView { message in
            messages[message.id] = EngineMessage(message)
            return true
        }
        func replyTarget(_ message: EngineMessage) -> EngineMessage.Id? {
            for attribute in message.attributes {
                if let attribute = attribute as? ReplyMessageAttribute, attribute.messageId.peerId == message.id.peerId {
                    return attribute.messageId
                }
            }
            return nil
        }
        guard let start = messages[messageId] else {
            return nil
        }
        // Up to the message the thread started from: one the chat has, or the one the first reply quotes.
        var root = start
        var visited = Set<EngineMessage.Id>([root.id])
        while let target = replyTarget(root), !visited.contains(target) {
            visited.insert(target)
            if let message = messages[target] ?? root.associatedMessages[target].flatMap(EngineMessage.init) {
                root = message
            } else {
                break
            }
        }
        func belongs(_ message: EngineMessage) -> Bool {
            var current = message
            var seen = Set<EngineMessage.Id>()
            while let target = replyTarget(current), !seen.contains(target) {
                if target == root.id {
                    return true
                }
                seen.insert(target)
                guard let next = messages[target] else {
                    return false
                }
                current = next
            }
            return false
        }
        var thread = messages.values.filter { $0.id != root.id && belongs($0) }
        thread.sort(by: { $0.index < $1.index })
        thread.insert(root, at: 0)

        let accountPeerId = self.context.account.peerId
        let isRussian = self.presentationData.strings.baseLanguageCode.hasPrefix("ru") || self.presentationData.strings.baseLanguageCode.hasPrefix("uk")
        func quote(_ message: EngineMessage) -> BubblesThreadOverlayView.Entry.Quote? {
            for attribute in message.attributes {
                if let attribute = attribute as? ReplyMessageAttribute, attribute.isQuote, let quote = attribute.quote {
                    return BubblesThreadOverlayView.Entry.Quote(messageId: attribute.messageId, text: quote.text, offset: quote.offset)
                }
            }
            return nil
        }
        let entries = thread.map { message in
            let author = message.author
            return BubblesThreadOverlayView.Entry(id: message.id, text: bubblesThreadText(message: message, isRussian: isRussian), entities: bubblesThreadEntities(message: message), incoming: message.effectivelyIncoming(accountPeerId), authorId: author?.id, authorName: author.flatMap { $0.compactDisplayTitle }, message: message._asMessage(), quote: quote(message))
        }
        return entries
    }
}

/// Bubbles: the screen the thread overlay is presented on, so it gets the window's touches as any screen does.
final class BubblesThreadController: ViewController {
    private let overlay: BubblesThreadOverlayView
    private var didAnimateIn = false

    init(overlay: BubblesThreadOverlayView) {
        self.overlay = overlay
        super.init(navigationBarPresentationData: nil)
        self.statusBar.statusBarStyle = .Ignore
        overlay.dismissed = { [weak self] in
            self?.dismiss()
        }
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNodeDidLoad()
        self.displayNode.view.addSubview(self.overlay)
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        self.overlay.frame = CGRect(origin: .zero, size: layout.size)
        self.overlay.layout(size: layout.size, safeInsets: UIEdgeInsets(top: layout.statusBarHeight ?? layout.safeInsets.top, left: 0.0, bottom: max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom), right: 0.0))
        if !self.didAnimateIn {
            self.didAnimateIn = true
            self.overlay.animateIn()
        }
    }
}

/// Bubbles: white text over the dimmed chat keeps a soft shadow.
private func bubblesThreadTextShadow(_ layer: CALayer) {
    layer.shadowColor = UIColor.black.cgColor
    layer.shadowOffset = .zero
    layer.shadowRadius = 2.5
    layer.shadowOpacity = 0.5
}

/// Bubbles: a blur at a fraction of a full `UIBlurEffect` (a paused animator), as behind message menus.
final class BubblesThreadBlurView: UIVisualEffectView {
    private var animator: UIViewPropertyAnimator?
    private let fraction: CGFloat
    private let isDark: Bool

    init(fraction: CGFloat, isDark: Bool) {
        self.fraction = fraction
        self.isDark = isDark
        super.init(effect: nil)
        self.resetAnimator()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.animator?.stopAnimation(true)
    }

    private func resetAnimator() {
        self.animator?.stopAnimation(true)
        self.animator = nil
        self.effect = nil
        guard self.fraction > 0.001 else {
            return
        }
        let style: UIBlurEffect.Style = self.isDark ? .dark : .light
        let animator = UIViewPropertyAnimator(duration: 1.0, curve: .linear, animations: { [weak self] in
            self?.effect = UIBlurEffect(style: style)
        })
        animator.pausesOnCompletion = true
        animator.pauseAnimation()
        animator.fractionComplete = self.fraction
        self.animator = animator
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // UIKit can finish or drop a paused animator while the view is out of a window.
        if self.window != nil {
            self.resetAnimator()
        }
    }
}
