import Foundation
import TelegramCore

/// One reaction of a message and who left it, as far as is known.
struct BubblesReactionGroup: Equatable {
    let reaction: MessageReaction.Reaction
    let count: Int
    let isMine: Bool
    var peers: [EnginePeer]
}

/// The message's reactions, the most frequent first, with the people the message itself names (the latest ones).
func bubblesReactionGroups(message: EngineMessage, accountPeer: EnginePeer?) -> [BubblesReactionGroup] {
    guard let reactions = message.effectiveReactions(isTags: false) else {
        return []
    }
    let recent = message.attributes.lazy.compactMap({ $0 as? ReactionsMessageAttribute }).first?.recentPeers ?? []
    return reactions.filter({ $0.count > 0 }).sorted(by: { $0.count > $1.count }).map { reaction in
        var peers: [EnginePeer] = []
        if reaction.chosenOrder != nil, let accountPeer {
            peers.append(accountPeer)
        }
        for item in recent where item.value == reaction.value {
            if let peer = message.enginePeers[item.peerId], !peers.contains(where: { $0.id == item.peerId }) {
                peers.append(peer)
            }
        }
        // In a private chat there are only two who can react, and the message does not always name them.
        if peers.count < Int(reaction.count), message.id.peerId.namespace == Namespaces.Peer.CloudUser, let peer = message.enginePeers[message.id.peerId], !peers.contains(where: { $0.id == peer.id }) {
            peers.append(peer)
        }
        return BubblesReactionGroup(reaction: reaction.value, count: Int(reaction.count), isMine: reaction.chosenOrder != nil, peers: Array(peers.prefix(Int(reaction.count))))
    }
}

/// The groups with the people of the loaded list added after those already shown, who keep their places.
func bubblesReactionGroups(_ groups: [BubblesReactionGroup], adding items: [(peer: EnginePeer, reaction: MessageReaction.Reaction?)]) -> [BubblesReactionGroup] {
    return groups.map { group in
        var group = group
        for item in items where item.reaction == group.reaction && !group.peers.contains(where: { $0.id == item.peer.id }) {
            group.peers.append(item.peer)
        }
        return group
    }
}

/// Where the people of an open reaction stand: rows of up to `columns` in a card no wider than `maxWidth`.
struct BubblesReactionPeopleGrid: Equatable {
    static let cellSize = CGSize(width: 64.0, height: 74.0)
    static let headerHeight: CGFloat = 51.0
    /// Two rows and the top of a third, which shows that there is more.
    static let maxVisibleRows: CGFloat = 2.4

    let columns: Int
    let rows: Int
    let cardSize: CGSize
    let contentHeight: CGFloat

    init(count: Int, maxWidth: CGFloat) {
        let sideInset: CGFloat = 16.0
        let fitting = max(1, Int(floor((maxWidth - sideInset * 2.0) / BubblesReactionPeopleGrid.cellSize.width)))
        self.columns = max(1, min(fitting, count))
        self.rows = max(1, (count + self.columns - 1) / self.columns)
        self.contentHeight = CGFloat(self.rows) * BubblesReactionPeopleGrid.cellSize.height
        // Never narrower than the header needs.
        let width = max(160.0, CGFloat(self.columns) * BubblesReactionPeopleGrid.cellSize.width + sideInset * 2.0)
        self.cardSize = CGSize(width: min(maxWidth, width), height: BubblesReactionPeopleGrid.headerHeight + min(CGFloat(self.rows), BubblesReactionPeopleGrid.maxVisibleRows) * BubblesReactionPeopleGrid.cellSize.height)
    }

    /// The middle of a person's avatar, from the top of the list.
    func avatarCenter(index: Int, count: Int) -> CGPoint {
        let row = index / self.columns
        let inRow = min(self.columns, count - row * self.columns)
        let rowWidth = CGFloat(inRow) * BubblesReactionPeopleGrid.cellSize.width
        let x = (self.cardSize.width - rowWidth) / 2.0 + (CGFloat(index % self.columns) + 0.5) * BubblesReactionPeopleGrid.cellSize.width
        return CGPoint(x: x, y: CGFloat(row) * BubblesReactionPeopleGrid.cellSize.height + 27.0)
    }
}
