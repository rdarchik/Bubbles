import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import LocalizedPeerData

/// Bubbles: the account's own card at the top of the chat list, as Contacts shows "My Card": the photo, the name and
/// the username. A tap opens the account's profile. Shown in place of the search field over the chats when
/// Settings ▸ Bubbles ▸ My Card Above Chats is on.
public final class BubblesMyCardItem: ListViewItem {
    public var neighborDescriptor: AnyEquatable {
        return AnyEquatable.noNeighborInfluence
    }

    public let selectable: Bool = false

    let context: AccountContext
    let peer: EnginePeer
    let presentationData: ChatListPresentationData
    /// Folded, the card has no height and is transparent; a pull on the list reveals it, as the hidden archive.
    let isRevealed: Bool
    let action: () -> Void
    /// A long press: the account switcher, anchored on the card's view, driven by the press's context gesture.
    let longPressAction: ((UIView, ContextGesture?) -> Void)?

    public init(context: AccountContext, peer: EnginePeer, presentationData: ChatListPresentationData, isRevealed: Bool, action: @escaping () -> Void, longPressAction: ((UIView, ContextGesture?) -> Void)? = nil) {
        self.context = context
        self.peer = peer
        self.presentationData = presentationData
        self.isRevealed = isRevealed
        self.action = action
        self.longPressAction = longPressAction
    }

    static let fullHeight: CGFloat = 84.0

    var height: CGFloat {
        return BubblesMyCardItem.fullHeight
    }

    public func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            Queue.mainQueue().async {
                let node = BubblesMyCardItemNode()
                node.contentSize = CGSize(width: params.width, height: self.height)
                node.insets = UIEdgeInsets()
                completion(node, {
                    return (nil, { _ in
                        node.apply(item: self, params: params, synchronousLoads: synchronousLoads, animated: false)
                    })
                })
            }
        }
    }

    public func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let nodeValue = node() as? BubblesMyCardItemNode else {
                return
            }
            let layout = ListViewItemNodeLayout(contentSize: CGSize(width: params.width, height: self.height), insets: UIEdgeInsets())
            completion(layout, { _ in
                nodeValue.apply(item: self, params: params, synchronousLoads: false, animated: animation.isAnimated)
            })
        }
    }
}

final class BubblesMyCardItemNode: ListViewItemNode {
    /// Holds the card; its context gesture (the one chat rows use) opens the account switcher on a hold, since the
    /// list's own row gestures take a plain long tap.
    private let contextSourceView = ContextControllerSourceView()
    /// Everything the card draws: it fades and settles in as the row unfolds.
    private let contentView = UIView()
    private let backgroundView = UIView()
    private let avatarNode: AvatarNode
    private let titleNode = ImmediateTextNode()
    private let subtitleNode = ImmediateTextNode()
    private let arrowView = UIImageView()
    private var item: BubblesMyCardItem?
    private var didAppear = false

    required init() {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 24.0))
        super.init(layerBacked: false)
        self.titleNode.maximumNumberOfLines = 1
        self.subtitleNode.maximumNumberOfLines = 1
        self.backgroundView.layer.cornerRadius = 22.0
        self.backgroundView.layer.cornerCurve = .continuous
        self.backgroundView.isUserInteractionEnabled = false
        self.arrowView.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14.0, weight: .semibold))?.withRenderingMode(.alwaysTemplate)
        self.arrowView.contentMode = .center
    }

    override func didLoad() {
        super.didLoad()
        self.view.addSubview(self.contextSourceView)
        self.contextSourceView.addSubview(self.contentView)
        self.contextSourceView.targetViewForActivationProgress = self.backgroundView
        self.contextSourceView.activated = { [weak self] gesture, _ in
            guard let self else {
                gesture.cancel()
                return
            }
            guard let longPressAction = self.item?.longPressAction else {
                gesture.cancel()
                return
            }
            longPressAction(self.backgroundView, gesture)
        }
        self.contentView.addSubview(self.backgroundView)
        self.contentView.addSubview(self.avatarNode.view)
        self.contentView.addSubview(self.titleNode.view)
        self.contentView.addSubview(self.subtitleNode.view)
        self.contentView.addSubview(self.arrowView)
        // A plain tap: a long-tap recognizer here took the hold from the context gesture (the account switcher).
        self.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.cardTapped)))
    }

    override func layout() {
        super.layout()
        // The card's whole row takes the hold, however tall the row is while it unfolds.
        self.contextSourceView.frame = self.bounds
    }

    @objc private func cardTapped() {
        self.item?.action()
    }

    func apply(item: BubblesMyCardItem, params: ListViewItemLayoutParams, synchronousLoads: Bool, animated: Bool) {
        self.item = item
        self.contextSourceView.frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: BubblesMyCardItem.fullHeight)
        self.contentView.frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: BubblesMyCardItem.fullHeight)
        if !self.didAppear {
            self.didAppear = true
            if animated || !synchronousLoads {
                // Comes in from under the header: fades in, settling from a little smaller and higher.
                self.contentView.alpha = 0.0
                self.contentView.transform = CGAffineTransform(translationX: 0.0, y: -18.0).scaledBy(x: 0.94, y: 0.94)
                UIView.animate(withDuration: 0.45, delay: 0.0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
                    self.contentView.alpha = 1.0
                    self.contentView.transform = .identity
                })
            }
        }

        let theme = item.presentationData.theme
        let strings = item.presentationData.strings
        let isRussian = strings.baseLanguageCode.hasPrefix("ru")
        let isUkrainian = strings.baseLanguageCode.hasPrefix("uk")

        let sideInset: CGFloat = 16.0
        let cardFrame = CGRect(x: params.leftInset + sideInset, y: 8.0, width: params.width - params.leftInset - params.rightInset - sideInset * 2.0, height: BubblesMyCardItem.fullHeight - 16.0)
        self.backgroundView.frame = cardFrame
        self.backgroundView.backgroundColor = theme.overallDarkAppearance ? UIColor(rgb: 0x1c1c1e) : UIColor(rgb: 0xf2f2f7)

        let avatarSize = CGSize(width: 48.0, height: 48.0)
        let avatarFrame = CGRect(origin: CGPoint(x: cardFrame.minX + 10.0, y: cardFrame.minY + floor((cardFrame.height - avatarSize.height) / 2.0)), size: avatarSize)
        self.avatarNode.frame = avatarFrame
        self.avatarNode.updateSize(size: avatarSize)
        self.avatarNode.setPeer(context: item.context, theme: theme, peer: item.peer, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: synchronousLoads, displayDimensions: avatarSize)

        let name = item.peer.displayTitle(strings: strings, displayOrder: item.presentationData.nameDisplayOrder)
        let cardTitle = isRussian ? "Моя карточка" : (isUkrainian ? "Моя картка" : "My Card")
        var subtitle = cardTitle
        if let username = item.peer.addressName, !username.isEmpty {
            subtitle = "\(cardTitle) · @\(username)"
        }

        let textX = avatarFrame.maxX + 12.0
        let arrowWidth: CGFloat = 24.0
        let textWidth = max(1.0, cardFrame.maxX - 10.0 - arrowWidth - textX)
        self.titleNode.attributedText = NSAttributedString(string: name, font: Font.semibold(17.0), textColor: theme.list.itemPrimaryTextColor)
        self.subtitleNode.attributedText = NSAttributedString(string: subtitle, font: Font.regular(14.0), textColor: theme.list.itemSecondaryTextColor)
        let titleSize = self.titleNode.updateLayout(CGSize(width: textWidth, height: 30.0))
        let subtitleSize = self.subtitleNode.updateLayout(CGSize(width: textWidth, height: 30.0))
        let spacing: CGFloat = 2.0
        let textTop = cardFrame.minY + floor((cardFrame.height - titleSize.height - spacing - subtitleSize.height) / 2.0)
        self.titleNode.frame = CGRect(origin: CGPoint(x: textX, y: textTop), size: titleSize)
        self.subtitleNode.frame = CGRect(origin: CGPoint(x: textX, y: textTop + titleSize.height + spacing), size: subtitleSize)

        self.arrowView.tintColor = theme.list.disclosureArrowColor
        self.arrowView.frame = CGRect(x: cardFrame.maxX - 10.0 - arrowWidth, y: cardFrame.minY, width: arrowWidth, height: cardFrame.height)
    }
}

