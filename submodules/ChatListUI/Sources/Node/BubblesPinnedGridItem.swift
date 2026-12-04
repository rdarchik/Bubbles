import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AvatarNode
import ContextUI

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
    static let topInset: CGFloat = 6.0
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

final class BubblesPinnedGridItemNode: ListViewItemNode {
    private var tiles: [BubblesPinnedGridTileNode] = []

    required init() {
        super.init(layerBacked: false)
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

private final class BubblesPinnedGridTileNode: ASDisplayNode {
    private let contextContainer: ContextControllerSourceNode
    private let avatarNode: AvatarNode
    private let titleNode: ImmediateTextNode
    private let unreadDotNode: ASImageNode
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

        super.init()

        self.addSubnode(self.contextContainer)
        self.contextContainer.addSubnode(self.avatarNode)
        self.contextContainer.addSubnode(self.titleNode)
        self.contextContainer.addSubnode(self.unreadDotNode)

        self.contextContainer.activated = { [weak self] gesture, _ in
            guard let self, let item = self.item else {
                gesture.cancel()
                return
            }
            item.interaction.activateChatPreview?(item, nil, self.contextContainer, gesture, nil)
        }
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

        self.accessibilityLabel = title
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }
}
