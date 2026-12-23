import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode

/// Bubbles: who is typing in a group, left of the typing bubble (Messages): one person's avatar, or a cluster of up to
/// three avatars of different sizes in a translucent circle.
final class BubblesTypingAvatarsView: UIView {
    /// How far the avatars move the bubble right.
    static let columnWidth: CGFloat = 38.0

    private let circleView = UIView()
    private var avatarNodes: [AvatarNode] = []

    static func size(count: Int) -> CGSize {
        let side: CGFloat = count > 1 ? 38.0 : 28.0
        return CGSize(width: side, height: side)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.addSubview(self.circleView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Where the avatars lie in the view, the largest first.
    private static func avatarFrames(count: Int) -> [CGRect] {
        switch count {
        case 0:
            return []
        case 1:
            return [CGRect(x: 0.0, y: 0.0, width: 28.0, height: 28.0)]
        case 2:
            return [CGRect(x: 4.0, y: 4.0, width: 19.0, height: 19.0), CGRect(x: 20.0, y: 20.0, width: 13.0, height: 13.0)]
        default:
            return [CGRect(x: 5.0, y: 4.0, width: 17.0, height: 17.0), CGRect(x: 22.0, y: 15.0, width: 13.0, height: 13.0), CGRect(x: 11.0, y: 23.0, width: 10.0, height: 10.0)]
        }
    }

    func update(context: AccountContext, theme: PresentationTheme, peers: [EnginePeer]) {
        let peers = Array(peers.prefix(3))
        self.circleView.isHidden = peers.count < 2
        self.circleView.frame = self.bounds
        self.circleView.layer.cornerRadius = self.bounds.height / 2.0
        self.circleView.backgroundColor = (theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0x262628)).withMultipliedAlpha(0.55)

        while self.avatarNodes.count > peers.count {
            self.avatarNodes.removeLast().view.removeFromSuperview()
        }
        for (i, frame) in BubblesTypingAvatarsView.avatarFrames(count: peers.count).enumerated() {
            let node: AvatarNode
            if i < self.avatarNodes.count {
                node = self.avatarNodes[i]
            } else {
                node = AvatarNode(font: avatarPlaceholderFont(size: 11.0))
                self.avatarNodes.append(node)
                self.addSubview(node.view)
            }
            node.font = avatarPlaceholderFont(size: floor(frame.width * 0.42))
            node.frame = frame
            node.updateSize(size: frame.size)
            node.setPeer(context: context, theme: theme, peer: peers[i], displayDimensions: frame.size)
        }
    }
}
