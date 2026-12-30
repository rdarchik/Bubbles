import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AvatarNode
import AccountContext
import ContextUI
import TextFormat
import TextNodeWithEntities
import TelegramUIPreferences

/// Bubbles: the pinned chats as Messages shows its pins: a grid of large avatars with their names under them, three in a
/// row, at the top of the list. Each tile is the pinned chat's own `ChatListItem`: a tap does what a tap on its row does
/// (`activate`), a long press opens its row's preview and menu (`activateChatPreview`).
public final class BubblesPinnedGridItem: ListViewItem {
    public var neighborDescriptor: AnyEquatable {
        return AnyEquatable.noNeighborInfluence
    }

    public let selectable: Bool = false

    let items: [ChatListItem]

    public init(items: [ChatListItem]) {
        self.items = items
    }

    /// Whether `item` is a pinned chat that goes into the grid.
    public static func isPinnedChat(_ item: ChatListItem) -> Bool {
        guard case let .chatList(index) = item.index, index.pinningIndex != nil else {
            return false
        }
        guard case let .peer(peerData) = item.content, !peerData.isSideListAllThreadsItem, peerData.peer.peer != nil else {
            return false
        }
        return !item.editing
    }

    public func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = BubblesPinnedGridItemNode()
            let layout = BubblesPinnedGridItemNode.layout(item: self, params: params)
            node.contentSize = layout.contentSize
            node.insets = layout.insets
            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in
                        node.apply(item: self, params: params, layout: layout, synchronousLoads: synchronousLoads)
                    })
                })
            }
        }
    }

    public func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let nodeValue = node() as? BubblesPinnedGridItemNode else {
                return
            }
            let layout = BubblesPinnedGridItemNode.layout(item: self, params: params)
            completion(layout, { _ in
                nodeValue.apply(item: self, params: params, layout: layout, synchronousLoads: false)
            })
        }
    }
}

private struct BubblesPinnedGridMetrics {
    static let columns = 3
    static let sideInset: CGFloat = 9.0
    static let topInset: CGFloat = 14.0
    static let bottomInset: CGFloat = 12.0
    static let maxAvatarDiameter: CGFloat = 92.0
    static let titleSpacing: CGFloat = 7.0
    static let titleHeight: CGFloat = 18.0
    static let rowSpacing: CGFloat = 14.0

    static func tileWidth(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        return floor((width - leftInset - rightInset - sideInset * 2.0) / CGFloat(columns))
    }

    static func avatarDiameter(tileWidth: CGFloat) -> CGFloat {
        return min(maxAvatarDiameter, tileWidth - 30.0)
    }

    static func rowHeight(avatarDiameter: CGFloat) -> CGFloat {
        return avatarDiameter + titleSpacing + titleHeight
    }
}

final class BubblesPinnedGridItemNode: ListViewItemNode, UIGestureRecognizerDelegate {
    private var tiles: [BubblesPinnedGridTileNode] = []
    private var currentItem: BubblesPinnedGridItem?
    private var currentParams: ListViewItemLayoutParams?

    // Drag to reorder, as Messages moves its pins: press, then move before the menu opens.
    private var dragTile: BubblesPinnedGridTileNode?
    private var dragOrder: [Int] = []
    private var dragStartLocation = CGPoint()
    private var dragStartCenter = CGPoint()
    private var pressedTile: BubblesPinnedGridTileNode?

    required init() {
        super.init(layerBacked: false)
    }

    override func didLoad() {
        super.didLoad()
        // Bubbles: pins are changed only from Edit (the list's reorder handles), so the tiles no longer drag.
        if !"".isEmpty {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.dragGesture(_:)))
        recognizer.minimumPressDuration = 0.15
        recognizer.allowableMovement = .greatestFiniteMagnitude
        recognizer.delegate = self
        self.view.addGestureRecognizer(recognizer)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    private func slotFrame(index: Int, params: ListViewItemLayoutParams) -> CGRect {
        let tileWidth = BubblesPinnedGridMetrics.tileWidth(width: params.width, leftInset: params.leftInset, rightInset: params.rightInset)
        let avatarDiameter = BubblesPinnedGridMetrics.avatarDiameter(tileWidth: tileWidth)
        let rowHeight = BubblesPinnedGridMetrics.rowHeight(avatarDiameter: avatarDiameter)
        let row = index / BubblesPinnedGridMetrics.columns
        let column = index % BubblesPinnedGridMetrics.columns
        // One or two pins stand centred, as in Messages; from three on the rows fill from the left.
        let count = self.currentItem?.items.count ?? BubblesPinnedGridMetrics.columns
        let centeringOffset = floor(CGFloat(max(0, BubblesPinnedGridMetrics.columns - count)) * tileWidth / 2.0)
        return CGRect(
            x: params.leftInset + BubblesPinnedGridMetrics.sideInset + centeringOffset + CGFloat(column) * tileWidth,
            y: BubblesPinnedGridMetrics.topInset + CGFloat(row) * (rowHeight + BubblesPinnedGridMetrics.rowSpacing),
            width: tileWidth,
            height: rowHeight
        )
    }

    @objc private func dragGesture(_ recognizer: UILongPressGestureRecognizer) {
        guard let params = self.currentParams, let item = self.currentItem else {
            return
        }
        let location = recognizer.location(in: self.view)
        switch recognizer.state {
        case .began:
            self.pressedTile = self.tiles.first(where: { $0.frame.contains(location) })
            self.pressedTile?.isContextActivated = false
            self.dragStartLocation = location
        case .changed:
            if let dragTile = self.dragTile {
                dragTile.position = CGPoint(x: self.dragStartCenter.x + location.x - self.dragStartLocation.x, y: self.dragStartCenter.y + location.y - self.dragStartLocation.y)
                // The slot under the finger takes the dragged pin; the others close up around it.
                var target = self.dragOrder.count - 1
                for i in 0 ..< self.dragOrder.count {
                    if self.slotFrame(index: i, params: params).contains(location) {
                        target = i
                        break
                    }
                }
                guard let dragIndex = self.tiles.firstIndex(where: { $0 === dragTile }), let current = self.dragOrder.firstIndex(of: dragIndex), current != target else {
                    return
                }
                self.dragOrder.remove(at: current)
                self.dragOrder.insert(dragIndex, at: target)
                UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                    for (slot, tileIndex) in self.dragOrder.enumerated() where tileIndex != dragIndex {
                        self.tiles[tileIndex].frame = self.slotFrame(index: slot, params: params)
                    }
                })
            } else if let tile = self.pressedTile, !tile.isContextActivated, hypot(location.x - self.dragStartLocation.x, location.y - self.dragStartLocation.y) > 8.0 {
                tile.cancelContextGesture()
                cancelParentGestures(view: self.view, ignore: [recognizer])
                self.dragTile = tile
                self.dragOrder = Array(0 ..< self.tiles.count)
                self.dragStartLocation = location
                self.dragStartCenter = tile.position
                tile.layer.zPosition = 10.0
                UIView.animate(withDuration: 0.2, animations: {
                    tile.view.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
                    tile.alpha = 0.92
                })
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        case .ended, .cancelled, .failed:
            self.pressedTile = nil
            guard let dragTile = self.dragTile, let dragIndex = self.tiles.firstIndex(where: { $0 === dragTile }) else {
                return
            }
            self.dragTile = nil
            let order = self.dragOrder
            let slot = order.firstIndex(of: dragIndex) ?? dragIndex
            UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.beginFromCurrentState], animations: {
                dragTile.view.transform = .identity
                dragTile.frame = self.slotFrame(index: slot, params: params)
                dragTile.alpha = 1.0
            }, completion: { _ in
                dragTile.layer.zPosition = 0.0
            })
            if order != Array(0 ..< order.count) {
                // The tiles keep their new places; the next update brings the items in that order.
                self.tiles = order.map { self.tiles[$0] }
                let peerIds = order.compactMap { index -> EnginePeer.Id? in
                    guard index < item.items.count, case let .chatList(chatListIndex) = item.items[index].index else {
                        return nil
                    }
                    return chatListIndex.messageIndex.id.peerId
                }
                let engine = item.items[0].context.engine
                let location: TogglePeerChatPinnedLocation = .group(EngineChatList.Group.root._asGroup())
                let _ = (engine.peers.getPinnedItemIds(location: location)
                |> mapToSignal { itemIds -> Signal<Bool, NoError> in
                    let moved = peerIds.map { EngineChatList.PinnedItem.Id.peer($0) }
                    let rest = itemIds.filter { !moved.contains($0) }
                    return engine.peers.reorderPinnedItemIds(location: location, itemIds: moved + rest)
                }).startStandalone()
            }
        default:
            break
        }
    }

    static func layout(item: BubblesPinnedGridItem, params: ListViewItemLayoutParams) -> ListViewItemNodeLayout {
        let tileWidth = BubblesPinnedGridMetrics.tileWidth(width: params.width, leftInset: params.leftInset, rightInset: params.rightInset)
        let avatarDiameter = BubblesPinnedGridMetrics.avatarDiameter(tileWidth: tileWidth)
        let rows = (item.items.count + BubblesPinnedGridMetrics.columns - 1) / BubblesPinnedGridMetrics.columns
        let rowHeight = BubblesPinnedGridMetrics.rowHeight(avatarDiameter: avatarDiameter)
        var height = BubblesPinnedGridMetrics.topInset + BubblesPinnedGridMetrics.bottomInset
        if rows > 0 {
            height += CGFloat(rows) * rowHeight + CGFloat(rows - 1) * BubblesPinnedGridMetrics.rowSpacing
        }
        return ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: height), insets: UIEdgeInsets())
    }

    override func layoutForParams(_ params: ListViewItemLayoutParams, item: ListViewItem, neighbors: ListViewItemNeighbors) {
        guard let item = item as? BubblesPinnedGridItem else {
            return
        }
        let layout = BubblesPinnedGridItemNode.layout(item: item, params: params)
        self.apply(item: item, params: params, layout: layout, synchronousLoads: false)
    }

    func apply(item: BubblesPinnedGridItem, params: ListViewItemLayoutParams, layout: ListViewItemNodeLayout, synchronousLoads: Bool) {
        self.contentSize = layout.contentSize
        self.insets = layout.insets
        self.currentItem = item
        self.currentParams = params
        if self.dragTile != nil {
            return
        }

        while self.tiles.count > item.items.count {
            self.tiles.removeLast().removeFromSupernode()
        }
        while self.tiles.count < item.items.count {
            let tile = BubblesPinnedGridTileNode()
            self.tiles.append(tile)
            self.addSubnode(tile)
        }

        let tileWidth = BubblesPinnedGridMetrics.tileWidth(width: params.width, leftInset: params.leftInset, rightInset: params.rightInset)
        let avatarDiameter = BubblesPinnedGridMetrics.avatarDiameter(tileWidth: tileWidth)
        for (index, chatItem) in item.items.enumerated() {
            let frame = self.slotFrame(index: index, params: params)
            let tile = self.tiles[index]
            tile.frame = frame
            tile.update(item: chatItem, size: frame.size, avatarDiameter: avatarDiameter, synchronousLoads: synchronousLoads)
        }
    }
}

final class BubblesPinnedGridTileNode: ASDisplayNode {
    private let contextContainer: ContextControllerSourceNode
    private let avatarNode: AvatarNode
    private let titleNode: ImmediateTextNode
    private let unreadDotNode: ASImageNode
    private let previewBubbleNode: ASDisplayNode
    private let previewTailLayer = CAShapeLayer()
    /// The preview's text, premium emoji included.
    private let previewTextNode: ImmediateTextNodeWithEntities
    private var typingView: BubblesTypingBubbleView?
    private var item: ChatListItem?

    /// The people around an unread group's avatar, the one whose message the bubble shows first.
    private var authorNodes: [EnginePeer.Id: AvatarNode] = [:]
    private var recentAuthors: [EnginePeer] = []
    private var recentAuthorsKey: (peerId: EnginePeer.Id, messageId: EngineMessage.Id, unreadCount: Int32)?
    private let recentAuthorsDisposable = MetaDisposable()
    private var updateAuthors: (() -> Void)?
    /// The message whose bubble is on screen: another one in the same chat comes out of its author.
    private var shownMessage: (peerId: EnginePeer.Id, messageId: EngineMessage.Id)?
    private static let typingScale: CGFloat = 0.62

    override init() {
        self.contextContainer = ContextControllerSourceNode()
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 36.0))
        self.titleNode = ImmediateTextNode()
        self.titleNode.maximumNumberOfLines = 1
        self.titleNode.truncationMode = .byTruncatingTail
        self.titleNode.textAlignment = .center
        self.unreadDotNode = ASImageNode()
        self.unreadDotNode.displaysAsynchronously = false
        self.previewBubbleNode = ASDisplayNode()
        self.previewBubbleNode.cornerRadius = 12.0
        self.previewBubbleNode.isUserInteractionEnabled = false
        self.previewTextNode = ImmediateTextNodeWithEntities()
        self.previewTextNode.displaysAsynchronously = false
        self.previewTextNode.maximumNumberOfLines = 2
        self.previewTextNode.truncationMode = .byTruncatingTail
        self.previewTextNode.textAlignment = .center

        super.init()

        self.addSubnode(self.contextContainer)
        self.contextContainer.addSubnode(self.avatarNode)
        self.contextContainer.addSubnode(self.titleNode)
        self.contextContainer.addSubnode(self.unreadDotNode)
        self.contextContainer.addSubnode(self.previewBubbleNode)
        self.previewBubbleNode.addSubnode(self.previewTextNode)

        self.contextContainer.activated = { [weak self] gesture, _ in
            guard let self, let item = self.item else {
                gesture.cancel()
                return
            }
            self.isContextActivated = true
            item.interaction.activateChatPreview?(item, nil, self.contextContainer, gesture, nil)
        }
    }

    var isContextActivated = false

    func cancelContextGesture() {
        self.contextContainer.isGestureEnabled = false
        self.contextContainer.isGestureEnabled = true
    }

    deinit {
        self.recentAuthorsDisposable.dispose()
    }

    override func didLoad() {
        super.didLoad()
        self.previewTailLayer.isHidden = true
        self.contextContainer.layer.insertSublayer(self.previewTailLayer, below: self.previewBubbleNode.layer)
        self.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    override func didEnterHierarchy() {
        super.didEnterHierarchy()
        // Off screen Core Animation may drop what was running.
        for (id, node) in self.authorNodes {
            self.startFloating(node, id: id)
        }
    }

    @objc private func tapped() {
        self.item?.activate()
    }

    func update(item: ChatListItem, size: CGSize, avatarDiameter: CGFloat, synchronousLoads: Bool) {
        self.item = item
        let theme = item.presentationData.theme
        let strings = item.presentationData.strings

        self.contextContainer.frame = CGRect(origin: CGPoint(), size: size)

        guard case let .peer(peerData) = item.content, let peer = peerData.peer.peer else {
            return
        }
        let avatarPeer = peerData.avatarPeer?.peer ?? peerData.peer.chatMainPeer ?? peer
        let isSavedMessages = peer.id == item.context.account.peerId

        let avatarFrame = CGRect(x: floor((size.width - avatarDiameter) * 0.5), y: 0.0, width: avatarDiameter, height: avatarDiameter)
        self.avatarNode.frame = avatarFrame
        self.avatarNode.updateSize(size: avatarFrame.size)
        let fontSize = floor(avatarDiameter * 26.0 / 60.0)
        if self.avatarNode.font.pointSize != fontSize {
            self.avatarNode.font = avatarPlaceholderFont(size: fontSize)
        }
        var clipStyle: AvatarNodeClipStyle = .round
        if case let .channel(channel) = peer, channel.isForum {
            clipStyle = .roundedRect
        }
        self.avatarNode.setPeer(context: item.context, theme: theme, peer: avatarPeer, overrideImage: isSavedMessages ? .savedMessagesIcon : nil, emptyColor: theme.list.mediaPlaceholderColor, clipStyle: clipStyle, synchronousLoad: synchronousLoads, displayDimensions: avatarFrame.size)

        let title: String
        if isSavedMessages {
            title = strings.DialogList_SavedMessages
        } else if case let .user(user) = peer, let firstName = user.firstName, !firstName.isEmpty {
            title = firstName
        } else {
            title = peer.displayTitle(strings: strings, displayOrder: item.presentationData.nameDisplayOrder)
        }
        self.titleNode.attributedText = NSAttributedString(string: title, font: Font.regular(13.0), textColor: theme.list.itemSecondaryTextColor)

        // Unread: Messages' dot, before the name.
        let isUnread = (peerData.combinedReadState?.isUnread ?? false) || peerData.hasUnseenMentions
        let dotDiameter: CGFloat = 10.0
        let dotWidth: CGFloat = isUnread ? dotDiameter + 3.0 : 0.0
        let titleSize = self.titleNode.updateLayout(CGSize(width: size.width - 8.0 - dotWidth, height: 100.0))
        let titleX = floor((size.width - titleSize.width - dotWidth) * 0.5) + dotWidth
        self.titleNode.frame = CGRect(x: titleX, y: avatarFrame.maxY + BubblesPinnedGridMetrics.titleSpacing, width: titleSize.width, height: titleSize.height)
        if isUnread {
            let isMuted = peerData.isRemovedFromTotalUnreadCount && !peerData.hasUnseenMentions
            let color = isMuted ? theme.chatList.unreadBadgeInactiveBackgroundColor : theme.chatList.unreadBadgeActiveBackgroundColor
            self.unreadDotNode.image = generateFilledCircleImage(diameter: dotDiameter, color: color)
            self.unreadDotNode.isHidden = false
            self.unreadDotNode.frame = CGRect(x: titleX - dotWidth, y: self.titleNode.frame.midY - dotDiameter * 0.5, width: dotDiameter, height: dotDiameter)
        } else {
            self.unreadDotNode.isHidden = true
        }

        self.updatePreview(item: item, peerData: peerData, size: size, avatarFrame: avatarFrame)

        self.accessibilityLabel = title
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    /// Messages' preview over a pinned chat: the unread incoming message, or a typing bubble, above the avatar. In a group
    /// it comes out of its author, who sits on the avatar's edge with up to two more people whose messages are unread too.
    private func updatePreview(item: ChatListItem, peerData: ChatListItemContent.PeerData, size: CGSize, avatarFrame: CGRect) {
        let theme = item.presentationData.theme
        // Messages' gray (systemGray5): lighter than the dark list, darker than the light one.
        let colors = BubblesTypingBubbleView.distinctColors(fillColor: theme.overallDarkAppearance ? UIColor(rgb: 0x3a3a3c) : UIColor(rgb: 0xe9e9eb), dotColor: theme.list.itemSecondaryTextColor, background: theme.chatList.backgroundColor)
        let isLocked = BubblesChatLock.isLocked(accountPeerId: item.context.account.peerId.toInt64(), peerId: peerData.peer.peerId.toInt64())

        var activities = peerData.inputActivities ?? []
        if activities.isEmpty, let bubblesFakeInputActivity, let author = peerData.messages.last?.author {
            activities = [(author, bubblesFakeInputActivity)]
        }
        let typingActivity = bubblesTypingBubbleActivity(activities.map { $0.1 })

        var unreadMessage: EngineMessage?
        if !isLocked, let readState = peerData.combinedReadState, readState.isUnread, readState.count > 0, let message = peerData.messages.last, message.flags.contains(.Incoming) {
            unreadMessage = message
        }

        var text: String?
        var textEntities: [MessageTextEntity] = []
        if typingActivity == nil, unreadMessage != nil {
            let strings = chatListItemStrings(strings: item.presentationData.strings, nameDisplayOrder: item.presentationData.nameDisplayOrder, dateTimeFormat: item.presentationData.dateTimeFormat, contentSettings: item.context.currentContentSettings.with { $0 }, messages: peerData.messages, chatPeer: peerData.peer, accountPeerId: item.context.account.peerId)
            // Line breaks become spaces one for one, so the premium emoji's ranges still match.
            let value = strings.messageText.replacingOccurrences(of: "\n", with: " ")
            if !value.trimmingCharacters(in: .whitespaces).isEmpty {
                text = value
                textEntities = strings.messageEntities.filter { entity in
                    if case .CustomEmoji = entity.type {
                        return true
                    }
                    return false
                }
            }
        }

        var isGroup = false
        if let peer = peerData.peer.peer {
            switch peer {
            case .legacyGroup:
                isGroup = true
            case let .channel(channel):
                if case .group = channel.info {
                    isGroup = true
                }
            default:
                break
            }
        }

        // Who the bubble comes from.
        var speaker: EnginePeer?
        if isGroup && !isLocked {
            if typingActivity != nil {
                speaker = activities.first?.0
            } else if text != nil {
                speaker = unreadMessage?.author
            }
        }
        if speaker != nil, let unreadMessage {
            self.loadRecentAuthors(context: item.context, peerId: peerData.peer.peerId, messageId: unreadMessage.id, unreadCount: peerData.combinedReadState?.count ?? 0)
        } else {
            self.recentAuthorsKey = nil
            self.recentAuthors = []
            self.recentAuthorsDisposable.set(nil)
        }

        var isNextMessage = false
        if text != nil, let unreadMessage {
            if let shownMessage = self.shownMessage, shownMessage.peerId == peerData.peer.peerId, shownMessage.messageId != unreadMessage.id {
                isNextMessage = true
            }
            self.shownMessage = (peerData.peer.peerId, unreadMessage.id)
        } else if typingActivity == nil || self.shownMessage?.peerId != peerData.peer.peerId {
            self.shownMessage = nil
        }

        guard typingActivity != nil || text != nil else {
            self.previewBubbleNode.isHidden = true
            self.previewTailLayer.isHidden = true
            self.typingView?.removeFromSuperview()
            self.typingView = nil
            self.updateAuthors = nil
            self.layoutAuthors(context: item.context, theme: theme, authors: [], center: avatarFrame.center, radius: avatarFrame.width * 0.5, speakerY: 0.0, isOnRight: false)
            return
        }
        self.previewBubbleNode.isHidden = false
        self.previewTailLayer.isHidden = false
        self.previewBubbleNode.backgroundColor = colors.fill

        let bubbleSize: CGSize
        if let typingActivity {
            self.previewTextNode.isHidden = true
            let typingView: BubblesTypingBubbleView
            if let current = self.typingView {
                typingView = current
            } else {
                typingView = BubblesTypingBubbleView()
                typingView.layer.anchorPoint = CGPoint()
                typingView.transform = CGAffineTransform(scaleX: Self.typingScale, y: Self.typingScale)
                self.typingView = typingView
                self.previewBubbleNode.view.addSubview(typingView)
                typingView.startAnimating()
            }
            // Only its icon and dots: the bubble is this tile's own. Its view leaves 8pt for a tail on the left.
            typingView.update(fillColor: .clear, dotColor: colors.dot, activity: typingActivity)
            let typingWidth = BubblesTypingBubbleView.width(for: typingActivity)
            typingView.bounds = CGRect(origin: CGPoint(), size: CGSize(width: typingWidth + 8.0, height: BubblesTypingBubbleView.size.height))
            bubbleSize = CGSize(width: ceil(typingWidth * Self.typingScale) + 6.0, height: 26.0)
            typingView.center = CGPoint(x: 3.0 - 8.0 * Self.typingScale, y: (bubbleSize.height - BubblesTypingBubbleView.size.height * Self.typingScale) * 0.5)
        } else {
            self.typingView?.removeFromSuperview()
            self.typingView = nil
            self.previewTextNode.isHidden = false
            // The message's premium emoji drawn as they are, as the row's own preview draws them.
            let text = text ?? ""
            let textFont = Font.regular(12.0)
            let textColor = theme.list.itemPrimaryTextColor
            if textEntities.isEmpty {
                self.previewTextNode.attributedText = NSAttributedString(string: text, font: textFont, textColor: textColor, paragraphAlignment: .center)
            } else {
                self.previewTextNode.attributedText = stringWithAppliedEntities(text, entities: textEntities, baseColor: textColor, linkColor: textColor, baseFont: textFont, linkFont: textFont, boldFont: textFont, italicFont: textFont, boldItalicFont: textFont, fixedFont: textFont, blockQuoteFont: textFont, underlineLinks: false, message: peerData.messages.last?._asMessage())
            }
            self.previewTextNode.arguments = TextNodeWithEntities.Arguments(context: item.context, cache: item.context.animationCache, renderer: item.context.animationRenderer, placeholderColor: textColor.withAlphaComponent(0.2), attemptSynchronous: false)
            self.previewTextNode.visibility = true
            let textSize = self.previewTextNode.updateLayout(CGSize(width: size.width - 4.0 - 20.0, height: 100.0))
            // Never narrower than it is tall with a tail under it: one letter is a round bubble.
            bubbleSize = CGSize(width: max(40.0, textSize.width + 20.0), height: textSize.height + 12.0)
            self.previewTextNode.frame = CGRect(origin: CGPoint(x: floor((bubbleSize.width - textSize.width) * 0.5), y: 6.0), size: textSize)
        }

        // The bubble sits over the avatar's top. From a private chat it is centred; in a group it leans to its author, whose
        // face stands on the avatar's edge right under it (measured on Messages' pinned groups).
        let bubbleY = avatarFrame.minY - 10.0
        let bubbleBottom = bubbleY + bubbleSize.height
        let radius = avatarFrame.width * 0.5
        let speakerY = bubbleBottom + 4.0 + Self.speakerDiameter * 0.5
        // The same person is always on the same side.
        let isOnRight = speaker.map { abs($0.id.id._internalGetInt64Value()) % 2 == 1 } ?? false
        let side: CGFloat = isOnRight ? 1.0 : -1.0
        var bubbleX = floor((size.width - bubbleSize.width) * 0.5)
        var tailX = bubbleX + min(18.0, bubbleSize.width * 0.5)
        if speaker != nil {
            let speakerX = avatarFrame.midX + side * sqrt(max(0.0, radius * radius - pow(speakerY - avatarFrame.midY, 2.0)))
            let leaning = isOnRight ? speakerX + Self.speakerDiameter * 0.5 - 5.0 - bubbleSize.width : speakerX - Self.speakerDiameter * 0.5 + 5.0
            bubbleX = floor(min(max(leaning, min(2.0, bubbleX)), max(size.width - 2.0 - bubbleSize.width, bubbleX)))
            tailX = speakerX - side * 12.0
        }
        let bubbleFrame = CGRect(x: bubbleX, y: bubbleY, width: bubbleSize.width, height: bubbleSize.height)
        let cornerRadius = min(14.0, bubbleSize.height * 0.5)
        self.previewBubbleNode.frame = bubbleFrame
        self.previewBubbleNode.cornerRadius = cornerRadius
        tailX = min(max(tailX, bubbleFrame.minX + cornerRadius), bubbleFrame.maxX - cornerRadius)

        // A short curl from the bubble's bottom edge, bent towards the one who speaks.
        let tail = UIBezierPath()
        tail.move(to: CGPoint(x: tailX - side * 7.0, y: bubbleBottom - 3.0))
        tail.addQuadCurve(to: CGPoint(x: tailX + side * 5.0, y: bubbleBottom + 6.0), controlPoint: CGPoint(x: tailX - side * 3.0, y: bubbleBottom + 4.0))
        tail.addQuadCurve(to: CGPoint(x: tailX + side * 7.0, y: bubbleBottom - 3.0), controlPoint: CGPoint(x: tailX + side * 2.0, y: bubbleBottom + 1.0))
        tail.close()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.previewTailLayer.path = tail.cgPath
        self.previewTailLayer.fillColor = colors.fill.cgColor
        CATransaction.commit()

        let context = item.context
        let showsOthers = unreadMessage != nil
        let update: () -> Void = { [weak self] in
            guard let self else {
                return
            }
            var authors: [EnginePeer] = []
            if let speaker {
                authors.append(speaker)
                if showsOthers {
                    authors.append(contentsOf: self.recentAuthors.filter { $0.id != speaker.id }.prefix(2))
                }
            }
            self.layoutAuthors(context: context, theme: theme, authors: authors, center: avatarFrame.center, radius: radius, speakerY: speakerY, isOnRight: isOnRight)
        }
        self.updateAuthors = update
        update()
        if isNextMessage, let speaker, let speakerNode = self.authorNodes[speaker.id] {
            self.animateNextMessage(from: speakerNode, source: CGPoint(x: tailX + side * 5.0, y: bubbleBottom + 6.0), bubbleFrame: bubbleFrame)
        }
    }

    /// The author hops and the bubble grows out of their picture.
    private func animateNextMessage(from speakerNode: AvatarNode, source: CGPoint, bubbleFrame: CGRect) {
        guard self.isInHierarchy, !UIAccessibility.isReduceMotionEnabled else {
            return
        }
        let hop = CAKeyframeAnimation(keyPath: "position.y")
        hop.values = [0.0, -7.0, 0.0, -2.0, 0.0]
        hop.keyTimes = [0.0, 0.3, 0.62, 0.8, 1.0]
        hop.timingFunctions = [.easeOut, .easeIn, .easeOut, .easeIn].map { CAMediaTimingFunction(name: $0) }
        hop.duration = 0.6
        hop.isAdditive = true
        speakerNode.layer.add(hop, forKey: "bubblesHop")

        let layer = self.previewBubbleNode.layer
        let scale = CASpringAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.2 as NSNumber
        scale.toValue = 1.0 as NSNumber
        scale.damping = 17.0
        scale.stiffness = 260.0
        scale.duration = scale.settlingDuration
        layer.add(scale, forKey: "bubblesGrow")
        let shift = CASpringAnimation(keyPath: "position")
        shift.fromValue = NSValue(cgPoint: CGPoint(x: (source.x - bubbleFrame.midX) * 0.8, y: (source.y - bubbleFrame.midY) * 0.8))
        shift.toValue = NSValue(cgPoint: CGPoint())
        shift.isAdditive = true
        shift.damping = 17.0
        shift.stiffness = 260.0
        shift.duration = shift.settlingDuration
        layer.add(shift, forKey: "bubblesGrowShift")
        for layer in [layer, self.previewTailLayer] {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0 as NSNumber
            fade.toValue = 1.0 as NSNumber
            fade.duration = 0.15
            layer.add(fade, forKey: "bubblesGrowFade")
        }
    }

    /// The people hover by the avatar: up and down with a slight sway, each in a rhythm of their own.
    private func startFloating(_ node: AvatarNode, id: EnginePeer.Id) {
        if UIAccessibility.isReduceMotionEnabled {
            node.layer.removeAnimation(forKey: "bubblesFloat.position.y")
            node.layer.removeAnimation(forKey: "bubblesFloat.position.x")
            return
        }
        let seed = Double(abs(id.id._internalGetInt64Value() % 97)) / 97.0
        func add(_ keyPath: String, amplitude: CGFloat, halfPeriod: Double, phase: Double) {
            let key = "bubblesFloat." + keyPath
            if node.layer.animation(forKey: key) != nil {
                return
            }
            let animation = CABasicAnimation(keyPath: keyPath)
            animation.fromValue = -amplitude as NSNumber
            animation.toValue = amplitude as NSNumber
            animation.duration = halfPeriod
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.timeOffset = phase * halfPeriod * 2.0
            animation.isAdditive = true
            animation.isRemovedOnCompletion = false
            // It never stops, so it goes at half the screen's rate.
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 20.0, maximum: 30.0, preferred: 30.0)
            node.layer.add(animation, forKey: key)
        }
        add("position.y", amplitude: 2.0, halfPeriod: 1.3 + seed * 0.5, phase: seed)
        add("position.x", amplitude: 0.7, halfPeriod: 2.1 + seed * 0.7, phase: 1.0 - seed)
    }

    private static let speakerDiameter: CGFloat = 28.0
    private static let authorDiameter: CGFloat = 16.0

    /// Each new message, or reading some, looks up whose messages are unread; until then the people already known stay.
    private func loadRecentAuthors(context: AccountContext, peerId: EnginePeer.Id, messageId: EngineMessage.Id, unreadCount: Int32) {
        if let key = self.recentAuthorsKey, key.peerId == peerId, key.messageId == messageId, key.unreadCount == unreadCount {
            return
        }
        if self.recentAuthorsKey?.peerId != peerId {
            self.recentAuthors = []
        }
        self.recentAuthorsKey = (peerId, messageId, unreadCount)
        self.recentAuthorsDisposable.set((context.engine.messages.bubblesUnreadAuthors(peerId: peerId, limit: 3)
        |> deliverOnMainQueue).start(next: { [weak self] authors in
            guard let self, !authors.isEmpty, authors.map(\.id) != self.recentAuthors.map(\.id) else {
                return
            }
            self.recentAuthors = authors
            self.updateAuthors?()
        }))
    }

    /// A shadow lifts a person off the chat's picture; a thin light rim does it where both are dark. Both are as wide on
    /// the small ones, which are scaled down.
    private static func setApart(_ node: AvatarNode, scale: CGFloat) {
        let bounds = CGRect(origin: CGPoint(), size: CGSize(width: self.speakerDiameter, height: self.speakerDiameter))
        node.clipsToBounds = false
        node.layer.shadowPath = UIBezierPath(ovalIn: bounds).cgPath
        node.layer.shadowColor = UIColor.black.cgColor
        node.layer.shadowOpacity = 0.45
        node.layer.shadowRadius = 3.0 / scale
        node.layer.shadowOffset = CGSize(width: 0.0, height: 1.5 / scale)

        let lineWidth = 1.0 / scale
        let rim = CAShapeLayer()
        rim.path = UIBezierPath(ovalIn: bounds.insetBy(dx: lineWidth * 0.5, dy: lineWidth * 0.5)).cgPath
        rim.fillColor = UIColor.clear.cgColor
        rim.strokeColor = UIColor(white: 1.0, alpha: 0.55).cgColor
        rim.lineWidth = lineWidth
        rim.zPosition = 1.0
        node.layer.addSublayer(rim)
    }

    /// The first author large under the bubble, the second small further down the same side, the third small on the other.
    private func layoutAuthors(context: AccountContext, theme: PresentationTheme, authors: [EnginePeer], center: CGPoint, radius: CGFloat, speakerY: CGFloat, isOnRight: Bool) {
        for (id, node) in self.authorNodes where !authors.contains(where: { $0.id == id }) {
            self.authorNodes.removeValue(forKey: id)
            UIView.animate(withDuration: 0.2, animations: {
                node.view.alpha = 0.0
                node.view.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
            }, completion: { _ in
                node.removeFromSupernode()
            })
        }
        let speakerAngle = asin(min(1.0, max(-1.0, (speakerY - center.y) / max(1.0, radius))))
        for (index, author) in authors.enumerated() {
            // Down from the horizontal, on the speaker's side or the other.
            let angle: CGFloat
            let onRight: Bool
            switch index {
            case 0:
                angle = speakerAngle
                onRight = isOnRight
            case 1:
                angle = speakerAngle + 0.8
                onRight = isOnRight
            default:
                angle = 0.15
                onRight = !isOnRight
            }
            let position = CGPoint(x: center.x + (onRight ? 1.0 : -1.0) * cos(angle) * radius, y: center.y + sin(angle) * radius)
            let scale = index == 0 ? 1.0 : Self.authorDiameter / Self.speakerDiameter
            let transform = CGAffineTransform(scaleX: scale, y: scale)

            let node: AvatarNode
            var isNew = false
            if let current = self.authorNodes[author.id] {
                node = current
            } else {
                node = AvatarNode(font: avatarPlaceholderFont(size: 12.0))
                node.isUserInteractionEnabled = false
                node.frame = CGRect(origin: CGPoint(), size: CGSize(width: Self.speakerDiameter, height: Self.speakerDiameter))
                Self.setApart(node, scale: scale)
                self.authorNodes[author.id] = node
                self.contextContainer.insertSubnode(node, belowSubnode: self.previewBubbleNode)
                isNew = true
            }
            node.setPeer(context: context, theme: theme, peer: author, emptyColor: theme.list.mediaPlaceholderColor, displayDimensions: CGSize(width: Self.speakerDiameter, height: Self.speakerDiameter))
            if isNew {
                node.view.center = position
                node.view.alpha = 0.0
                node.view.transform = CGAffineTransform(scaleX: scale * 0.3, y: scale * 0.3)
            }
            self.startFloating(node, id: author.id)
            if isNew || node.view.center != position || node.view.transform != transform {
                UIView.animate(withDuration: 0.4, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    node.view.center = position
                    node.view.alpha = 1.0
                    node.view.transform = transform
                })
            }
        }
    }
}
