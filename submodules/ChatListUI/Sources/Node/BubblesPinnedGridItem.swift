import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AvatarNode
import ContextUI
import TextFormat
import TextNodeWithEntities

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
        return CGRect(
            x: params.leftInset + BubblesPinnedGridMetrics.sideInset + CGFloat(column) * tileWidth,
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
        let rowHeight = BubblesPinnedGridMetrics.rowHeight(avatarDiameter: avatarDiameter)
        for (index, chatItem) in item.items.enumerated() {
            let row = index / BubblesPinnedGridMetrics.columns
            let column = index % BubblesPinnedGridMetrics.columns
            let frame = CGRect(
                x: params.leftInset + BubblesPinnedGridMetrics.sideInset + CGFloat(column) * tileWidth,
                y: BubblesPinnedGridMetrics.topInset + CGFloat(row) * (rowHeight + BubblesPinnedGridMetrics.rowSpacing),
                width: tileWidth,
                height: rowHeight
            )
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
    private let previewTailNode: ASDisplayNode
    /// The preview's text, premium emoji included.
    private let previewTextNode: ImmediateTextNodeWithEntities
    private var typingDotNodes: [ASDisplayNode] = []
    private var item: ChatListItem?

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
        self.previewTailNode = ASDisplayNode()
        self.previewTailNode.isUserInteractionEnabled = false
        self.previewTextNode = ImmediateTextNodeWithEntities()
        self.previewTextNode.displaysAsynchronously = false
        self.previewTextNode.maximumNumberOfLines = 2
        self.previewTextNode.truncationMode = .byTruncatingTail
        self.previewTextNode.textAlignment = .left

        super.init()

        self.addSubnode(self.contextContainer)
        self.contextContainer.addSubnode(self.avatarNode)
        self.contextContainer.addSubnode(self.titleNode)
        self.contextContainer.addSubnode(self.unreadDotNode)
        self.contextContainer.addSubnode(self.previewTailNode)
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

    override func didLoad() {
        super.didLoad()
        self.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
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
        let titleSize = self.titleNode.updateLayout(CGSize(width: size.width - 8.0, height: 100.0))
        self.titleNode.frame = CGRect(x: floor((size.width - titleSize.width) * 0.5), y: avatarFrame.maxY + BubblesPinnedGridMetrics.titleSpacing, width: titleSize.width, height: titleSize.height)

        // Unread: Messages' dot, at the avatar's upper left.
        let isUnread = (peerData.combinedReadState?.isUnread ?? false) || peerData.hasUnseenMentions
        if isUnread {
            let isMuted = peerData.isRemovedFromTotalUnreadCount && !peerData.hasUnseenMentions
            let color = isMuted ? theme.chatList.unreadBadgeInactiveBackgroundColor : theme.chatList.unreadBadgeActiveBackgroundColor
            self.unreadDotNode.image = generateFilledCircleImage(diameter: 14.0, color: color)
            self.unreadDotNode.isHidden = false
            let dotOffset = avatarDiameter * 0.5 * (1.0 - 0.7071)
            self.unreadDotNode.frame = CGRect(x: avatarFrame.minX + dotOffset - 7.0, y: avatarFrame.minY + dotOffset - 7.0, width: 14.0, height: 14.0)
        } else {
            self.unreadDotNode.isHidden = true
        }

        self.updatePreview(item: item, peerData: peerData, size: size, avatarFrame: avatarFrame)

        self.accessibilityLabel = title
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    /// Messages' preview over a pinned chat: the unread incoming message, or a typing bubble, above the avatar.
    private func updatePreview(item: ChatListItem, peerData: ChatListItemContent.PeerData, size: CGSize, avatarFrame: CGRect) {
        let theme = item.presentationData.theme
        // Messages' gray (systemGray5): lighter than the dark list, darker than the light one.
        let bubbleColor = theme.overallDarkAppearance ? UIColor(rgb: 0x3a3a3c) : UIColor(rgb: 0xe9e9eb)
        let isTyping = !(peerData.inputActivities ?? []).isEmpty
        var text: String?
        var textEntities: [MessageTextEntity] = []
        if !isTyping, let readState = peerData.combinedReadState, readState.isUnread, readState.count > 0, let message = peerData.messages.last, message.flags.contains(.Incoming) {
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
        guard isTyping || text != nil else {
            self.previewBubbleNode.isHidden = true
            self.previewTailNode.isHidden = true
            for dot in self.typingDotNodes {
                dot.removeFromSupernode()
            }
            self.typingDotNodes = []
            return
        }
        self.previewBubbleNode.isHidden = false
        self.previewTailNode.isHidden = false
        self.previewBubbleNode.backgroundColor = bubbleColor
        self.previewTailNode.backgroundColor = bubbleColor

        let bubbleSize: CGSize
        if let text {
            for dot in self.typingDotNodes {
                dot.removeFromSupernode()
            }
            self.typingDotNodes = []
            self.previewTextNode.isHidden = false
            // The message's premium emoji drawn as they are, as the row's own preview draws them.
            let textFont = Font.regular(12.0)
            let textColor = theme.list.itemPrimaryTextColor
            if textEntities.isEmpty {
                self.previewTextNode.attributedText = NSAttributedString(string: text, font: textFont, textColor: textColor)
            } else {
                self.previewTextNode.attributedText = stringWithAppliedEntities(text, entities: textEntities, baseColor: textColor, linkColor: textColor, baseFont: textFont, linkFont: textFont, boldFont: textFont, italicFont: textFont, boldItalicFont: textFont, fixedFont: textFont, blockQuoteFont: textFont, underlineLinks: false, message: peerData.messages.last?._asMessage())
            }
            self.previewTextNode.arguments = TextNodeWithEntities.Arguments(context: item.context, cache: item.context.animationCache, renderer: item.context.animationRenderer, placeholderColor: textColor.withAlphaComponent(0.2), attemptSynchronous: false)
            self.previewTextNode.visibility = true
            let textSize = self.previewTextNode.updateLayout(CGSize(width: size.width - 4.0 - 20.0, height: 100.0))
            bubbleSize = CGSize(width: textSize.width + 20.0, height: textSize.height + 12.0)
            self.previewTextNode.frame = CGRect(origin: CGPoint(x: 10.0, y: 6.0), size: textSize)
        } else {
            self.previewTextNode.isHidden = true
            bubbleSize = CGSize(width: 44.0, height: 26.0)
            if self.typingDotNodes.isEmpty {
                for i in 0 ..< 3 {
                    let dot = ASDisplayNode()
                    dot.cornerRadius = 3.0
                    self.previewBubbleNode.addSubnode(dot)
                    self.typingDotNodes.append(dot)
                    let animation = CABasicAnimation(keyPath: "opacity")
                    animation.fromValue = 1.0
                    animation.toValue = 0.3
                    animation.duration = 0.6
                    animation.autoreverses = true
                    animation.repeatCount = .infinity
                    animation.beginTime = CACurrentMediaTime() + Double(i) * 0.2
                    dot.layer.add(animation, forKey: "typing")
                }
            }
            for (i, dot) in self.typingDotNodes.enumerated() {
                dot.backgroundColor = theme.list.itemSecondaryTextColor
                dot.frame = CGRect(x: 9.0 + CGFloat(i) * 10.0, y: 10.0, width: 6.0, height: 6.0)
            }
        }
        // The bubble sits over the avatar's top, its tail toward the avatar's centre.
        let bubbleFrame = CGRect(x: floor((size.width - bubbleSize.width) * 0.5), y: avatarFrame.minY - 10.0, width: bubbleSize.width, height: bubbleSize.height)
        self.previewBubbleNode.frame = bubbleFrame
        self.previewBubbleNode.cornerRadius = min(12.0, bubbleSize.height * 0.5)
        self.previewTailNode.frame = CGRect(x: bubbleFrame.minX + 10.0, y: bubbleFrame.maxY - 1.0, width: 7.0, height: 7.0)
        self.previewTailNode.cornerRadius = 3.5
    }
}
