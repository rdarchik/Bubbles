import Foundation
import UIKit
import Display
import ComponentFlow
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import LocalizedPeerData

/// Bubbles: the account's card at the top of Settings, as in iOS Settings: the photo, the name over the phone number and
/// the username, and a chevron. It stands for Telegram's header with the big avatar and for the My Profile row: a tap opens
/// the profile.
final class BubblesAccountCardContent: ProfileInfoRowCustomContent {
    struct State {
        var context: AccountContext
        var presentationData: PresentationData
        var peer: EnginePeer
        var subtitle: String
    }

    var state: State?

    private let avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 26.0))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let arrowView = UIImageView()

    /// Where the emoji status picker opens from, without the header's badge.
    var titleView: UIView {
        return self.titleLabel
    }

    override init() {
        super.init()
        self.titleLabel.font = UIFont.systemFont(ofSize: 20.0, weight: .semibold)
        self.subtitleLabel.font = UIFont.systemFont(ofSize: 14.0)
        self.arrowView.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14.0, weight: .semibold))?.withRenderingMode(.alwaysTemplate)
        self.arrowView.contentMode = .center
        self.view.addSubview(self.avatarNode.view)
        self.view.addSubview(self.titleLabel)
        self.view.addSubview(self.subtitleLabel)
        self.view.addSubview(self.arrowView)
    }

    override var accessibilityValue: String? {
        return self.state?.subtitle
    }

    override func measure(width: CGFloat, transition: ComponentTransition) -> CGFloat {
        guard let state = self.state else {
            return 0.0
        }
        let theme = state.presentationData.theme
        let height: CGFloat = 84.0
        let avatarSize = CGSize(width: 60.0, height: 60.0)
        let avatarFrame = CGRect(origin: CGPoint(x: 14.0, y: floor((height - avatarSize.height) / 2.0)), size: avatarSize)
        self.avatarNode.frame = avatarFrame
        self.avatarNode.updateSize(size: avatarSize)
        self.avatarNode.setPeer(context: state.context, theme: theme, peer: state.peer, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: false, displayDimensions: avatarSize)

        self.titleLabel.text = state.peer.displayTitle(strings: state.presentationData.strings, displayOrder: state.presentationData.nameDisplayOrder)
        self.titleLabel.textColor = theme.list.itemPrimaryTextColor
        self.subtitleLabel.text = state.subtitle
        self.subtitleLabel.textColor = theme.list.itemSecondaryTextColor
        self.arrowView.tintColor = theme.list.disclosureArrowColor

        let arrowWidth: CGFloat = 24.0
        let arrowFrame = CGRect(x: width - 10.0 - arrowWidth, y: 0.0, width: arrowWidth, height: height)
        self.arrowView.frame = arrowFrame

        let textX = avatarFrame.maxX + 12.0
        let textWidth = max(1.0, arrowFrame.minX - 4.0 - textX)
        let titleHeight = ceil(self.titleLabel.font.lineHeight)
        let subtitleHeight = state.subtitle.isEmpty ? 0.0 : ceil(self.subtitleLabel.font.lineHeight)
        let spacing: CGFloat = state.subtitle.isEmpty ? 0.0 : 2.0
        let textY = floor((height - titleHeight - spacing - subtitleHeight) / 2.0)
        self.titleLabel.frame = CGRect(x: textX, y: textY, width: min(textWidth, ceil(self.titleLabel.sizeThatFits(CGSize(width: 1000.0, height: titleHeight)).width)), height: titleHeight)
        self.subtitleLabel.frame = CGRect(x: textX, y: textY + titleHeight + spacing, width: textWidth, height: subtitleHeight)
        return height
    }
}
