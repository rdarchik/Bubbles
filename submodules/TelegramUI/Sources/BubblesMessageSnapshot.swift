import Foundation
import UIKit
import Photos
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import ItemListUI
import PresentationDataUtils
import UndoUI
import WallpaperBackgroundNode
import ChatMessageDateAndStatusNode
import ChatMessageItemView
import ChatMessageItem

/// Bubbles: "Snapshot", a picture of selected messages (AyuGram's message shots). The messages are laid out again off
/// screen, as chat items, the way Telegram renders a message for a story (`DrawingMessageRenderer`), so a snapshot can
/// take any theme, leave out the background, the times or the coloured replies, and needs no message on screen.

private func bubblesSnapshotL(_ lang: String, _ ru: String, _ uk: String, _ en: String) -> String {
    if lang.hasPrefix("ru") {
        return ru
    } else if lang.hasPrefix("uk") {
        return uk
    } else {
        return en
    }
}

struct BubblesSnapshotOptions: Equatable {
    enum Theme: Equatable {
        case chat
        case day
        case night
    }

    var theme: Theme = .chat
    var showBackground: Bool = true
    var showTime: Bool = true
    /// Names above the bubbles in a private chat (a group's are always there).
    var showNames: Bool = true
}

// MARK: - Renderer

final class BubblesMessageSnapshotRenderer {
    private let context: AccountContext
    private let messages: [EngineMessage]
    private let chatPresentationData: PresentationData
    private let chatWallpaper: TelegramWallpaper
    private weak var hostView: UIView?

    private var rootView: UIView?
    private var renderId = 0

    /// `messages` oldest first.
    init(context: AccountContext, messages: [EngineMessage], chatPresentationData: PresentationData, chatWallpaper: TelegramWallpaper, hostView: UIView) {
        self.context = context
        self.messages = messages
        self.chatPresentationData = chatPresentationData
        self.chatWallpaper = chatWallpaper
        self.hostView = hostView
    }

    deinit {
        self.rootView?.removeFromSuperview()
    }

    func render(options: BubblesSnapshotOptions, completion: @escaping (UIImage?) -> Void) {
        guard let hostView = self.hostView, !self.messages.isEmpty else {
            completion(nil)
            return
        }
        self.renderId += 1
        let renderId = self.renderId
        self.rootView?.removeFromSuperview()

        let theme: PresentationTheme
        let wallpaper: TelegramWallpaper
        switch options.theme {
        case .chat:
            theme = self.chatPresentationData.theme
            // Without its background the picture takes plain bubbles too: ones tinted by a wallpaper nobody sees look dirty.
            wallpaper = options.showBackground ? self.chatWallpaper : .color(theme.overallDarkAppearance ? 0x000000 : 0xffffff)
        case .day:
            theme = bubblesSnapshotTheme(context: self.context, reference: .builtin(.day)) ?? defaultPresentationTheme
            // Messages' plain page, as Bubbles' own chats, not Telegram's pattern.
            wallpaper = .color(0xffffff)
        case .night:
            theme = bubblesSnapshotTheme(context: self.context, reference: .builtin(.night)) ?? defaultDarkColorPresentationTheme
            wallpaper = .color(0x000000)
        }
        let presentationData = self.chatPresentationData

        let messages = self.messages

        // An album is one item, as in the chat.
        var groups: [[EngineMessage]] = []
        for message in messages {
            if let groupingKey = message.groupingKey, let last = groups.last?.last, last.groupingKey == groupingKey {
                groups[groups.count - 1].append(message)
            } else {
                groups.append([message])
            }
        }
        // The chat's list is bottom-up: the newest item first, its neighbours `previous` below and `next` above.
        let ordered = Array(groups.reversed())

        let width: CGFloat = 390.0
        let padding: CGFloat = 10.0
        let params = ListViewItemLayoutParams(width: width, leftInset: 0.0, rightInset: 0.0, availableHeight: 10000.0)

        // The bubbles draw through the wallpaper (an outgoing bubble over a wallpaper is cut out of its image and filled
        // from it), so the items get the wallpaper even when the snapshot leaves it out: it then stays in, invisible.
        let wallpaperNode = createWallpaperBackgroundNode(context: self.context, forChatDisplay: true, useSharedAnimationPhase: false)
        wallpaperNode.displaysAsynchronously = false
        wallpaperNode.update(wallpaper: wallpaper, animated: false)
        wallpaperNode.updateBubbleTheme(bubbleTheme: theme, bubbleCorners: presentationData.chatBubbleCorners)

        let items: [ListViewItem] = ordered.map { group in
            return self.context.sharedContext.makeChatMessagePreviewItem(context: self.context, messages: group, theme: theme, strings: presentationData.strings, wallpaper: wallpaper, fontSize: presentationData.chatFontSize, chatBubbleCorners: presentationData.chatBubbleCorners, dateTimeFormat: presentationData.dateTimeFormat, nameOrder: presentationData.nameDisplayOrder, forcedResourceStatus: nil, tapMessage: nil, clickThroughMessage: nil, backgroundNode: wallpaperNode, availableReactions: nil, accountPeer: nil, isCentered: false, isPreview: false, isStandalone: false, rank: nil, rankRole: nil, isGiftMessageComposerPreview: false, activateGiftMessageInput: nil, requestUpdate: nil)
        }

        let containerNode = ASDisplayNode()
        containerNode.displaysAsynchronously = false
        // As `DrawingMessageRenderer`: chat items are drawn for the chat's rotated list.
        containerNode.transform = CATransform3DMakeScale(1.0, -1.0, 1.0)

        var itemNodes: [ListViewItemNode] = []
        var y: CGFloat = padding
        bubblesSnapshotNamesInPrivateChats = options.showNames
        bubblesIsLayingOutSnapshot = true
        defer {
            bubblesIsLayingOutSnapshot = false
            bubblesSnapshotNamesInPrivateChats = false
        }
        for i in 0 ..< items.count {
            var itemNode: ListViewItemNode?
            let neighbors = ListViewItemNeighbors(previous: i == 0 ? nil : items[i - 1].neighborDescriptor, next: i == items.count - 1 ? nil : items[i + 1].neighborDescriptor)
            items[i].nodeConfiguredForParams(async: { $0() }, params: params, synchronousLoads: true, neighbors: neighbors, completion: { node, apply in
                itemNode = node
                apply().1(ListViewItemApply())
            })
            guard let itemNode else {
                continue
            }
            itemNode.subnodeTransform = CATransform3DMakeScale(-1.0, 1.0, 1.0)
            itemNode.isUserInteractionEnabled = false
            let height = itemNode.contentSize.height + itemNode.insets.top + itemNode.insets.bottom
            itemNode.frame = CGRect(origin: CGPoint(x: 0.0, y: y), size: CGSize(width: width, height: height))
            containerNode.addSubnode(itemNode)
            itemNodes.append(itemNode)
            y += height
        }

        // Avatars beside a group's incoming messages: one per run of one author, at the run's bottom (its newest item).
        var runIndex = 0
        while runIndex < ordered.count {
            guard let author = bubblesSnapshotAvatarAuthor(ordered[runIndex].first!) else {
                runIndex += 1
                continue
            }
            var runEnd = runIndex
            while runEnd + 1 < ordered.count, bubblesSnapshotAvatarAuthor(ordered[runEnd + 1].first!)?.id == author.id {
                runEnd += 1
            }
            if runIndex < itemNodes.count {
                let message = ordered[runIndex].first!
                let header = self.context.sharedContext.makeChatMessageAvatarHeaderItem(context: self.context, timestamp: message.timestamp, peer: author, message: message, theme: theme, strings: presentationData.strings, wallpaper: wallpaper, fontSize: presentationData.chatFontSize, chatBubbleCorners: presentationData.chatBubbleCorners, dateTimeFormat: presentationData.dateTimeFormat, nameOrder: presentationData.nameDisplayOrder)
                let headerNode = header.node(synchronousLoad: true)
                headerNode.subnodeTransform = CATransform3DMakeScale(-1.0, 1.0, 1.0)
                containerNode.addSubnode(headerNode)
                headerNode.frame = CGRect(origin: CGPoint(x: 0.0, y: itemNodes[runIndex].frame.minY + 3.0), size: CGSize(width: width, height: header.height))
                headerNode.updateLayout(size: CGSize(width: width, height: header.height), leftInset: 0.0, rightInset: 0.0, transition: .immediate)
            }
            runIndex = runEnd + 1
        }
        
        // The times stand in a column at the right edge, clear of the widest incoming bubble; one's own bubbles move
        // left to make room. The picture is wider than a chat when the two need it.
        var canvasWidth = width
        var timeRevealOffset: CGFloat = 0.0
        if options.showTime {
            var timeWidth: CGFloat = 0.0
            var incomingMaxX: CGFloat = 0.0
            for i in 0 ..< itemNodes.count {
                guard let itemNode = itemNodes[i] as? ChatMessageItemView else {
                    continue
                }
                timeWidth = max(timeWidth, itemNode.bubblesTimeRevealContentWidth())
                if let item = itemNode.item, item.content.effectivelyIncoming(self.context.account.peerId, associatedData: item.associatedData), let contentFrame = itemNode.bubblesContentFrame {
                    incomingMaxX = max(incomingMaxX, contentFrame.maxX)
                }
            }
            if timeWidth > 0.0 {
                canvasWidth = max(width, ceil(incomingMaxX + 10.0 + timeWidth + 12.0))
                // `bubblesApplyTimeReveal` puts the time 8 pt past the row's right edge, less the offset.
                timeRevealOffset = (canvasWidth - 12.0 - timeWidth) - (width + 8.0)
            }
        }

        let size = CGSize(width: canvasWidth, height: y + padding)
        let rootView = UIView(frame: CGRect(origin: CGPoint(x: -10000.0, y: 0.0), size: size))
        rootView.isUserInteractionEnabled = false
        rootView.backgroundColor = .clear

        wallpaperNode.frame = CGRect(origin: CGPoint(), size: size)
        wallpaperNode.updateLayout(size: size, displayMode: .aspectFill, transition: .immediate)
        rootView.addSubview(wallpaperNode.view)
        containerNode.frame = CGRect(origin: CGPoint(), size: size)
        rootView.addSubview(containerNode.view)
        for itemNode in itemNodes {
            itemNode.updateFrame(itemNode.frame, within: size)
            itemNode.visibility = .visible(1.0, CGRect(origin: CGPoint(), size: size))
        }
        hostView.addSubview(rootView)
        self.rootView = rootView
        if !options.showBackground {
            // Out of the picture, but still the source the bubbles draw from.
            wallpaperNode.view.layer.opacity = 0.0
        }

        if options.showTime {
            // Bubbles shows a message's time on a swipe left (Messages): the snapshot shows every one so.
            for itemNode in itemNodes {
                (itemNode as? ChatMessageItemView)?.bubblesApplyTimeReveal(offset: timeRevealOffset, isSnapshot: true, transition: .immediate)
            }
        } else {
            for itemNode in itemNodes {
                (itemNode as? ChatMessageItemView)?.bubblesSetStatusLabelsHidden(true)
            }
        }
        do {
            // Contents that lay their time out some other way (stickers, round videos).
            func hideTimes(_ view: UIView) {
                for subview in view.subviews {
                    if subview.asyncdisplaykit_node is ChatMessageDateAndStatusNode {
                        subview.isHidden = true
                    } else {
                        hideTimes(subview)
                    }
                }
            }
            hideTimes(containerNode.view)
        }

        // Text and media draw asynchronously: give them a moment, as `DrawingMessageRenderer` does.
        Queue.mainQueue().after(0.4, { [weak self] in
            guard let self, self.renderId == renderId, let rootView = self.rootView else {
                return
            }
            let _ = wallpaperNode
            // Names and times take their colours from the wallpaper, which has loaded only now.
            for itemNode in itemNodes {
                (itemNode as? ChatMessageItemView)?.bubblesRestyleBareText()
            }
            let format = UIGraphicsImageRendererFormat()
            // The GPU draws nothing past 16384 pixels: a long conversation comes out at a lower scale instead.
            format.scale = min(3.0, 16000.0 / max(size.width, size.height))
            format.opaque = options.showBackground
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                rootView.drawHierarchy(in: CGRect(origin: CGPoint(), size: size), afterScreenUpdates: true)
            }
            completion(image)
        })
    }
}

/// Bubbles' look out of the box (blue bubbles and grey ones), by day or by night, whatever theme the chat has.
private func bubblesSnapshotTheme(context: AccountContext, reference: PresentationThemeReference) -> PresentationTheme? {
    let colors = PresentationThemeSettings.defaultSettings.themeSpecificAccentColors[reference.index]
    return makePresentationTheme(mediaBox: context.sharedContext.accountManager.mediaBox, themeReference: reference, accentColor: colors?.color, bubbleColors: colors?.customBubbleColors ?? [], wallpaper: colors?.wallpaper, baseColor: colors?.baseColor)
}

/// The author an incoming message of a group shows an avatar for; nil in private chats and channels, and for one's
/// own messages.
private func bubblesSnapshotAvatarAuthor(_ message: EngineMessage) -> EnginePeer? {
    let namespace = message.id.peerId.namespace
    guard message.flags.contains(.Incoming), namespace != Namespaces.Peer.CloudUser, namespace != Namespaces.Peer.SecretChat else {
        return nil
    }
    // A channel's posts are signed by the channel itself and show no avatar.
    guard let author = message.author, author.id != message.id.peerId else {
        return nil
    }
    return author
}

// MARK: - Screen

private final class BubblesSnapshotArguments {
    let setTheme: (BubblesSnapshotOptions.Theme) -> Void
    let toggleBackground: (Bool) -> Void
    let toggleTime: (Bool) -> Void
    let copy: () -> Void
    let save: () -> Void
    let share: () -> Void

    let toggleNames: (Bool) -> Void

    init(setTheme: @escaping (BubblesSnapshotOptions.Theme) -> Void, toggleBackground: @escaping (Bool) -> Void, toggleTime: @escaping (Bool) -> Void, toggleNames: @escaping (Bool) -> Void, copy: @escaping () -> Void, save: @escaping () -> Void, share: @escaping () -> Void) {
        self.setTheme = setTheme
        self.toggleBackground = toggleBackground
        self.toggleTime = toggleTime
        self.toggleNames = toggleNames
        self.copy = copy
        self.save = save
        self.share = share
    }
}

private enum BubblesSnapshotSection: Int32 {
    case preview
    case settings
    case actions
}

private enum BubblesSnapshotEntry: ItemListNodeEntry {
    case previewHeader(String)
    case preview(UIImage?, Int)
    case settingsHeader(String)
    case theme(String, BubblesSnapshotOptions.Theme, String)
    case background(String, Bool)
    case time(String, Bool)
    case names(String, Bool)
    case copy(String)
    case save(String)
    case share(String)

    var section: ItemListSectionId {
        switch self {
        case .previewHeader, .preview:
            return BubblesSnapshotSection.preview.rawValue
        case .settingsHeader, .theme, .background, .time, .names:
            return BubblesSnapshotSection.settings.rawValue
        case .copy, .save, .share:
            return BubblesSnapshotSection.actions.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case .previewHeader: return 0
        case .preview: return 1
        case .settingsHeader: return 2
        case .theme: return 3
        case .background: return 4
        case .time: return 5
        case .names: return 6
        case .copy: return 7
        case .save: return 8
        case .share: return 9
        }
    }

    static func ==(lhs: BubblesSnapshotEntry, rhs: BubblesSnapshotEntry) -> Bool {
        switch (lhs, rhs) {
        case let (.previewHeader(a), .previewHeader(b)): return a == b
        case let (.preview(_, a), .preview(_, b)): return a == b
        case let (.settingsHeader(a), .settingsHeader(b)): return a == b
        case let (.theme(a, va, la), .theme(b, vb, lb)): return a == b && va == vb && la == lb
        case let (.background(a, va), .background(b, vb)): return a == b && va == vb
        case let (.time(a, va), .time(b, vb)): return a == b && va == vb
        case let (.names(a, va), .names(b, vb)): return a == b && va == vb
        case let (.copy(a), .copy(b)): return a == b
        case let (.save(a), .save(b)): return a == b
        case let (.share(a), .share(b)): return a == b
        default: return false
        }
    }

    static func <(lhs: BubblesSnapshotEntry, rhs: BubblesSnapshotEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesSnapshotArguments
        switch self {
        case let .previewHeader(text), let .settingsHeader(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .preview(image, _):
            return BubblesSnapshotPreviewItem(theme: presentationData.theme, image: image, sectionId: self.section)
        case let .theme(title, current, lang):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: title, label: bubblesSnapshotThemeName(current, lang: lang), sectionId: self.section, style: .blocks, disclosureStyle: .optionArrows, action: nil, menu: {
                let themes: [(BubblesSnapshotOptions.Theme, String)] = [(.chat, "bubble.left.and.bubble.right"), (.day, "sun.max"), (.night, "moon")]
                return UIMenu(children: themes.map { theme, symbol in
                    return UIAction(title: bubblesSnapshotThemeName(theme, lang: lang), image: UIImage(systemName: symbol), state: theme == current ? .on : .off, handler: { _ in
                        arguments.setTheme(theme)
                    })
                })
            })
        case let .background(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggleBackground(value)
            })
        case let .time(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggleTime(value)
            })
        case let .names(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.toggleNames(value)
            })
        case let .copy(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.copy()
            })
        case let .save(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.save()
            })
        case let .share(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.share()
            })
        }
    }
}

private func bubblesSnapshotThemeName(_ theme: BubblesSnapshotOptions.Theme, lang: String) -> String {
    switch theme {
    case .chat:
        return bubblesSnapshotL(lang, "Как в чате", "Як у чаті", "As in Chat")
    case .day:
        return bubblesSnapshotL(lang, "Дневная", "Денна", "Day")
    case .night:
        return bubblesSnapshotL(lang, "Ночная", "Нічна", "Night")
    }
}

func bubblesMessageSnapshotController(context: AccountContext, messages: [EngineMessage], chatPresentationData: PresentationData, chatWallpaper: TelegramWallpaper) -> ViewController {
    let options = ValuePromise(BubblesSnapshotOptions(), ignoreRepeated: true)
    let optionsState = Atomic(value: BubblesSnapshotOptions())
    let updateOptions: ((inout BubblesSnapshotOptions) -> Void) -> Void = { f in
        options.set(optionsState.modify { current in
            var current = current
            f(&current)
            return current
        })
    }

    // The rendered picture: its revision changes with every render, so the preview row updates.
    let image = Promise<(UIImage?, Int)>((nil, 0))
    var currentImage: UIImage?

    var dismissImpl: (() -> Void)?
    var copyImpl: (() -> Void)?
    var saveImpl: (() -> Void)?
    var shareImpl: (() -> Void)?

    let arguments = BubblesSnapshotArguments(
        setTheme: { value in
            updateOptions { $0.theme = value }
        },
        toggleBackground: { value in
            updateOptions { $0.showBackground = value }
        },
        toggleTime: { value in
            updateOptions { $0.showTime = value }
        },
        toggleNames: { value in
            updateOptions { $0.showNames = value }
        },
        copy: {
            copyImpl?()
        },
        save: {
            saveImpl?()
        },
        share: {
            shareImpl?()
        }
    )

    let isPrivateChat = messages.first.flatMap { $0.id.peerId.namespace == Namespaces.Peer.CloudUser || $0.id.peerId.namespace == Namespaces.Peer.SecretChat } ?? false

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, options.get(), image.get())
    |> map { presentationData, options, image -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesSnapshotL(lang, "Снимок", "Знімок", "Snapshot")), leftNavigationButton: ItemListNavigationButton(content: .text(presentationData.strings.Common_Close), style: .regular, enabled: true, action: {
            dismissImpl?()
        }), rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        var entries: [BubblesSnapshotEntry] = []
        entries.append(.previewHeader(bubblesSnapshotL(lang, "ПРЕВЬЮ", "ПРЕВ'Ю", "PREVIEW")))
        entries.append(.preview(image.0, image.1))
        entries.append(.settingsHeader(bubblesSnapshotL(lang, "НАСТРОЙКИ", "НАЛАШТУВАННЯ", "SETTINGS")))
        entries.append(.theme(bubblesSnapshotL(lang, "Тема", "Тема", "Theme"), options.theme, lang))
        entries.append(.background(bubblesSnapshotL(lang, "Показывать фон", "Показувати фон", "Show Background"), options.showBackground))
        entries.append(.time(bubblesSnapshotL(lang, "Показывать время", "Показувати час", "Show Time"), options.showTime))
        if isPrivateChat {
            entries.append(.names(bubblesSnapshotL(lang, "Показывать имена", "Показувати імена", "Show Names"), options.showNames))
        }
        entries.append(.copy(bubblesSnapshotL(lang, "Скопировать", "Скопіювати", "Copy")))
        entries.append(.save(bubblesSnapshotL(lang, "Сохранить в Фото", "Зберегти у Фото", "Save to Photos")))
        entries.append(.share(bubblesSnapshotL(lang, "Поделиться", "Поділитися", "Share")))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.navigationPresentation = .modal

    var renderer: BubblesMessageSnapshotRenderer?
    var revision = 0
    let renderDisposable = MetaDisposable()
    controller.didAppear = { [weak controller] firstTime in
        guard firstTime, let controller else {
            return
        }
        renderer = BubblesMessageSnapshotRenderer(context: context, messages: messages, chatPresentationData: chatPresentationData, chatWallpaper: chatWallpaper, hostView: controller.view)
        renderDisposable.set((options.get() |> deliverOnMainQueue).start(next: { options in
            renderer?.render(options: options, completion: { result in
                currentImage = result
                revision += 1
                image.set(.single((result, revision)))
            })
        }))
    }
    controller.willDisappear = { _ in
        renderDisposable.set(nil)
    }

    dismissImpl = { [weak controller] in
        controller?.dismiss()
    }

    let lang = chatPresentationData.strings.baseLanguageCode
    let toast: (String) -> Void = { [weak controller] text in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller?.present(UndoOverlayController(presentationData: presentationData, content: .info(title: nil, text: text, timeout: 2.0, customUndoText: nil), elevatedLayout: false, action: { _ in return true }), in: .current)
    }

    copyImpl = {
        guard let image = currentImage else {
            return
        }
        // PNG keeps the transparency of a snapshot without background.
        if let data = image.pngData() {
            UIPasteboard.general.setData(data, forPasteboardType: "public.png")
        } else {
            UIPasteboard.general.image = image
        }
        toast(bubblesSnapshotL(lang, "Снимок скопирован", "Знімок скопійовано", "Snapshot copied"))
    }

    saveImpl = {
        guard let image = currentImage, let data = image.pngData() else {
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly, handler: { status in
            guard status == .authorized || status == .limited else {
                Queue.mainQueue().async {
                    toast(bubblesSnapshotL(lang, "Нет доступа к Фото", "Немає доступу до Фото", "No access to Photos"))
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }, completionHandler: { success, _ in
                Queue.mainQueue().async {
                    if success {
                        toast(bubblesSnapshotL(lang, "Снимок сохранён в Фото", "Знімок збережено у Фото", "Snapshot saved to Photos"))
                    }
                }
            })
        })
    }

    shareImpl = { [weak controller] in
        guard let image = currentImage, let controller else {
            return
        }
        let activityController = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        if let popover = activityController.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.maxY - 60.0, width: 1.0, height: 1.0)
        }
        controller.view.window?.rootViewController?.present(activityController, animated: true)
    }

    return controller
}


// MARK: - Preview row

private final class BubblesSnapshotPreviewItem: ListViewItem, ItemListItem {
    let theme: PresentationTheme
    let image: UIImage?
    let sectionId: ItemListSectionId

    init(theme: PresentationTheme, image: UIImage?, sectionId: ItemListSectionId) {
        self.theme = theme
        self.image = image
        self.sectionId = sectionId
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = BubblesSnapshotPreviewItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply() })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            if let nodeValue = node() as? BubblesSnapshotPreviewItemNode {
                let makeLayout = nodeValue.asyncLayout()
                async {
                    let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                    Queue.mainQueue().async {
                        completion(layout, { _ in
                            apply()
                        })
                    }
                }
            }
        }
    }
}

private final class BubblesSnapshotPreviewItemNode: ListViewItemNode {
    private let backgroundNode: ASDisplayNode
    private let maskNode: ASImageNode
    private let imageNode: ASImageNode
    private let activityIndicator: UIActivityIndicatorView

    init() {
        self.backgroundNode = ASDisplayNode()
        self.backgroundNode.isLayerBacked = true
        self.maskNode = ASImageNode()
        self.imageNode = ASImageNode()
        self.imageNode.contentMode = .scaleToFill
        self.imageNode.displaysAsynchronously = false
        self.imageNode.clipsToBounds = true
        self.imageNode.cornerRadius = 18.0
        self.activityIndicator = UIActivityIndicatorView(style: .medium)

        super.init(layerBacked: false)

        self.addSubnode(self.backgroundNode)
        self.addSubnode(self.imageNode)
        self.addSubnode(self.maskNode)
    }

    override func didLoad() {
        super.didLoad()
        self.view.addSubview(self.activityIndicator)
    }

    func asyncLayout() -> (_ item: BubblesSnapshotPreviewItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        return { [weak self] item, params, neighbors in
            let inset: CGFloat = 12.0
            let availableWidth = params.width - params.leftInset - params.rightInset - inset * 2.0
            // The node takes the picture's own shape, so its rounded corners are the picture's.
            var imageSize = CGSize(width: availableWidth, height: 160.0)
            if let image = item.image, image.size.width > 0.0, image.size.height > 0.0 {
                let maxHeight: CGFloat = 420.0
                let height = availableWidth * image.size.height / image.size.width
                if height > maxHeight {
                    imageSize = CGSize(width: floor(maxHeight * image.size.width / image.size.height), height: maxHeight)
                } else {
                    imageSize = CGSize(width: availableWidth, height: floor(height))
                }
            }
            let contentSize = CGSize(width: params.width, height: imageSize.height + inset * 2.0)
            let insets = itemListNeighborsGroupedInsets(neighbors, params)
            let layout = ListViewItemNodeLayout(contentSize: contentSize, insets: insets)

            return (layout, { [weak self] in
                guard let self else {
                    return
                }
                self.backgroundNode.backgroundColor = item.theme.list.itemBlocksBackgroundColor
                self.backgroundNode.frame = CGRect(origin: CGPoint(), size: contentSize)
                let hasCorners = itemListHasRoundedBlockLayout(params)
                self.maskNode.image = hasCorners ? PresentationResourcesItemList.cornersImage(item.theme, top: true, bottom: true, glass: true) : nil
                self.maskNode.frame = CGRect(origin: CGPoint(), size: contentSize).inset(by: UIEdgeInsets(top: 0.0, left: params.leftInset, bottom: 0.0, right: params.rightInset))

                self.imageNode.image = item.image
                self.imageNode.backgroundColor = .clear
                self.imageNode.frame = CGRect(origin: CGPoint(x: floor((params.width - imageSize.width) / 2.0), y: inset), size: imageSize)

                self.activityIndicator.color = item.theme.list.itemSecondaryTextColor
                self.activityIndicator.center = CGPoint(x: contentSize.width / 2.0, y: contentSize.height / 2.0)
                if item.image == nil {
                    self.activityIndicator.startAnimating()
                } else {
                    self.activityIndicator.stopAnimating()
                }
            })
        }
    }
}
