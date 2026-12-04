import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import TelegramPresentationData
import ChatControllerInteraction

/// Bubbles: the Messages reply thread screen — the chat blurred away, and over it only the thread: the message it
/// started from and every reply to it (and to those replies), in order, with a Reply button under them.
final class BubblesThreadOverlayView: UIView {
    struct Entry {
        let id: EngineMessage.Id
        let text: String
        let incoming: Bool
    }

    private let blurView: UIVisualEffectView
    private let dimView = UIView()
    private let scrollView = UIScrollView()
    private let titleLabel = UILabel()
    private let replyButton = UIButton(type: .system)
    private var bubbleViews: [UIView] = []
    private let entries: [Entry]
    private let theme: PresentationTheme

    var dismissed: (() -> Void)?
    var replyTapped: ((EngineMessage.Id) -> Void)?
    var messageTapped: ((EngineMessage.Id) -> Void)?

    init(entries: [Entry], theme: PresentationTheme, isRussian: Bool) {
        self.entries = entries
        self.theme = theme
        self.blurView = UIVisualEffectView(effect: nil)
        super.init(frame: .zero)

        self.addSubview(self.blurView)
        self.dimView.backgroundColor = theme.list.plainBackgroundColor.withAlphaComponent(0.35)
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
        self.titleLabel.attributedText = NSAttributedString(string: title, attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .semibold), .foregroundColor: theme.list.itemSecondaryTextColor])
        self.titleLabel.textAlignment = .center
        self.scrollView.addSubview(self.titleLabel)

        for entry in entries {
            let bubble = UIView()
            bubble.layer.cornerRadius = 18.0
            bubble.layer.cornerCurve = .continuous
            if entry.incoming {
                bubble.backgroundColor = theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0x262628)
            } else {
                bubble.backgroundColor = theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x3361fa)
            }
            let label = UILabel()
            label.numberOfLines = 0
            let textColor = entry.incoming ? theme.chat.message.incoming.primaryTextColor : theme.chat.message.outgoing.primaryTextColor
            label.attributedText = NSAttributedString(string: entry.text, attributes: [.font: UIFont.systemFont(ofSize: 17.0), .foregroundColor: textColor])
            label.tag = 1
            bubble.addSubview(label)
            let tap = UITapGestureRecognizer(target: self, action: #selector(self.bubbleTapped(_:)))
            bubble.addGestureRecognizer(tap)
            self.scrollView.addSubview(bubble)
            self.bubbleViews.append(bubble)
        }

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

    @objc private func bubbleTapped(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view, let index = self.bubbleViews.firstIndex(of: view) else {
            return
        }
        self.messageTapped?(self.entries[index].id)
    }

    @objc private func backgroundTapped(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: self.scrollView)
        if self.bubbleViews.contains(where: { $0.frame.contains(point) }) {
            return
        }
        self.dismiss()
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
        let buttonHeight: CGFloat = 44.0
        let buttonFrame = CGRect(x: sideInset + 40.0, y: size.height - safeInsets.bottom - 12.0 - buttonHeight, width: size.width - (sideInset + 40.0) * 2.0, height: buttonHeight)
        self.replyButton.frame = buttonFrame

        var y: CGFloat = 0.0
        let titleHeight: CGFloat = 18.0
        var frames: [CGRect] = []
        y += titleHeight + 12.0
        for (index, bubble) in self.bubbleViews.enumerated() {
            guard let label = bubble.viewWithTag(1) as? UILabel else {
                continue
            }
            let textSize = label.sizeThatFits(CGSize(width: maxBubbleWidth - 28.0, height: .greatestFiniteMagnitude))
            let bubbleSize = CGSize(width: ceil(textSize.width) + 28.0, height: max(36.0, ceil(textSize.height) + 16.0))
            let x = self.entries[index].incoming ? sideInset : size.width - sideInset - bubbleSize.width
            if index > 0 {
                y += self.entries[index - 1].incoming == self.entries[index].incoming ? 4.0 : 12.0
            }
            let frame = CGRect(x: x, y: y, width: bubbleSize.width, height: bubbleSize.height)
            frames.append(frame)
            y += bubbleSize.height
        }
        let contentHeight = y
        let topLimit = safeInsets.top + 60.0
        let bottomLimit = buttonFrame.minY - 20.0
        // The thread sits right above the Reply button, as Messages has it, and scrolls when it is taller than the screen.
        let originY = max(topLimit, bottomLimit - contentHeight)
        self.titleLabel.frame = CGRect(x: 0.0, y: originY, width: size.width, height: titleHeight)
        for (index, bubble) in self.bubbleViews.enumerated() where index < frames.count {
            bubble.frame = frames[index].offsetBy(dx: 0.0, dy: originY)
            if let label = bubble.viewWithTag(1) {
                label.frame = bubble.bounds.insetBy(dx: 14.0, dy: 8.0)
            }
        }
        self.scrollView.contentSize = CGSize(width: size.width, height: max(size.height, originY + contentHeight + (size.height - bottomLimit)))
        if originY + contentHeight > bottomLimit {
            self.scrollView.contentOffset = CGPoint(x: 0.0, y: self.scrollView.contentSize.height - size.height)
        }
    }

    func animateIn() {
        let effect = UIBlurEffect(style: self.theme.overallDarkAppearance ? .systemThinMaterialDark : .systemThinMaterialLight)
        UIView.animate(withDuration: 0.3, animations: {
            self.blurView.effect = effect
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
            self.blurView.effect = nil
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

/// Bubbles: what the thread screen shows for a message: its text, or what kind of media it is.
func bubblesThreadText(message: EngineMessage, isRussian: Bool) -> String {
    if !message.text.isEmpty {
        return message.text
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
        guard self.isNodeLoaded else {
            return
        }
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
            return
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
        let entries = thread.map { message in
            BubblesThreadOverlayView.Entry(id: message.id, text: bubblesThreadText(message: message, isRussian: isRussian), incoming: message.effectivelyIncoming(accountPeerId))
        }
        self.view.endEditing(true)
        let overlay = BubblesThreadOverlayView(entries: entries, theme: self.presentationData.theme, isRussian: isRussian)
        let controller = BubblesThreadController(overlay: overlay)
        overlay.replyTapped = { [weak self, weak overlay] id in
            overlay?.dismiss()
            self?.interfaceInteraction?.setupReplyMessage(id, nil, { _, f in f() })
        }
        overlay.messageTapped = { [weak self, weak overlay] id in
            overlay?.dismiss()
            self?.controllerInteraction?.navigateToMessage(id, id, NavigateToMessageParams())
        }
        self.present(controller, in: .window(.root))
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
