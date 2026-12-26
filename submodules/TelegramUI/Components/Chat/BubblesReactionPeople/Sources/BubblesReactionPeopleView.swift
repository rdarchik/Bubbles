import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import ComponentFlow
import ContextUI
import EmojiTextAttachmentView
import GlassBackgroundComponent
import TextFormat

/// Bubbles: who reacted, as Messages shows it over a message held down. A glass card with each reaction in a bubble over the
/// faces of who left it; a tap on one opens it into those people with their names, and the arrow goes back.
public final class BubblesReactionPeopleView: UIView, ContextControllerTopCardView {
    private static let collapsedHeight: CGFloat = 122.0
    private static let columnWidth: CGFloat = 88.0
    private static let avatarSize: CGFloat = 42.0
    private static let stackedAvatarSize: CGFloat = 29.0
    private static let stackedStep: CGFloat = 16.0
    private static let maxStacked = 3
    private static let bubbleSize: CGFloat = 50.0
    private static let headerBubbleScale: CGFloat = 0.74

    private let context: AccountContext
    private let openPeer: (EnginePeer) -> Void
    private var groups: [BubblesReactionGroup]
    private var openReaction: MessageReaction.Reaction?

    private let listContext: EngineMessageReactionListContext
    private var listDisposable: Disposable?
    private var canLoadMore = false

    private let glassView = GlassBackgroundView()
    private let contentView = UIView()
    private let columnsScrollView = UIScrollView()
    private let peopleScrollView = UIScrollView()
    private var columns: [MessageReaction.Reaction: ReactionBubbleView] = [:]
    private var people: [PersonKey: PersonView] = [:]
    private let backView = UIImageView()
    private let countLabel = UILabel()

    private struct PersonKey: Hashable {
        let reaction: MessageReaction.Reaction
        let peerId: EnginePeer.Id
    }

    private var presentationData: PresentationData?
    private var maxWidth: CGFloat = 0.0

    public var requestUpdate: ((ContainedViewLayoutTransition) -> Void)?

    /// Nil for a message nobody has reacted to.
    public init?(context: AccountContext, message: EngineMessage, accountPeer: EnginePeer?, openPeer: @escaping (EnginePeer) -> Void) {
        let groups = bubblesReactionGroups(message: message, accountPeer: accountPeer)
        guard !groups.isEmpty else {
            return nil
        }
        self.context = context
        self.openPeer = openPeer
        self.groups = groups
        self.listContext = context.engine.messages.messageReactionList(message: message, readStats: nil, reaction: nil)

        super.init(frame: CGRect())

        self.addSubview(self.glassView)
        self.contentView.clipsToBounds = true
        self.glassView.contentView.addSubview(self.contentView)
        for scrollView in [self.columnsScrollView, self.peopleScrollView] {
            scrollView.showsHorizontalScrollIndicator = false
            scrollView.showsVerticalScrollIndicator = false
            scrollView.contentInsetAdjustmentBehavior = .never
            scrollView.clipsToBounds = false
        }
        self.peopleScrollView.delegate = self
        self.contentView.addSubview(self.peopleScrollView)
        self.contentView.addSubview(self.columnsScrollView)
        self.backView.contentMode = .center
        self.backView.alpha = 0.0
        self.contentView.addSubview(self.backView)
        self.countLabel.font = UIFont.systemFont(ofSize: 20.0, weight: .medium)
        self.countLabel.alpha = 0.0
        self.contentView.addSubview(self.countLabel)

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped(_:))))

        self.listDisposable = (self.listContext.state
        |> deliverOnMainQueue).startStrict(next: { [weak self] state in
            guard let self else {
                return
            }
            self.canLoadMore = state.canLoadMore
            let groups = bubblesReactionGroups(self.groups, adding: state.items.map { ($0.peer, $0.reaction) })
            if groups != self.groups {
                self.groups = groups
                self.requestUpdate?(.animated(duration: 0.3, curve: .spring))
            }
        })
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    deinit {
        self.listDisposable?.dispose()
    }

    public var restingHeight: CGFloat {
        return BubblesReactionPeopleView.collapsedHeight
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: self.contentView)
        if let openReaction = self.openReaction {
            for (key, view) in self.people where key.reaction == openReaction && view.isUserInteractionEnabled {
                if point.y > BubblesReactionPeopleGrid.headerHeight - 4.0, view.convert(view.bounds.insetBy(dx: -10.0, dy: 0.0), to: self.contentView).contains(point) {
                    self.openPeer(view.peer)
                    return
                }
            }
            self.setOpen(nil)
        } else {
            let x = recognizer.location(in: self.columnsScrollView).x
            let index = min(self.groups.count - 1, max(0, Int(floor((x - self.columnsInset) / BubblesReactionPeopleView.columnWidth))))
            self.setOpen(self.groups[index].reaction)
        }
    }

    private func setOpen(_ reaction: MessageReaction.Reaction?) {
        self.openReaction = reaction
        self.peopleScrollView.contentOffset = CGPoint()
        self.requestUpdate?(.animated(duration: 0.4, curve: .spring))
    }

    private var columnsInset: CGFloat {
        return self.groups.count == 1 ? 18.0 : 14.0
    }

    private var collapsedSize: CGSize {
        let width = self.columnsInset * 2.0 + CGFloat(self.groups.count) * BubblesReactionPeopleView.columnWidth
        return CGSize(width: min(self.maxWidth, width), height: BubblesReactionPeopleView.collapsedHeight)
    }

    public func update(presentationData: PresentationData, maxWidth: CGFloat, transition: ContainedViewLayoutTransition) -> CGSize {
        let isDark = presentationData.theme.overallDarkAppearance
        let textColor = presentationData.theme.contextMenu.primaryColor
        if self.presentationData?.theme !== presentationData.theme {
            self.backView.image = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18.0, weight: .medium))?.withTintColor(textColor.withAlphaComponent(0.6), renderingMode: .alwaysOriginal)
            self.countLabel.textColor = textColor.withAlphaComponent(0.6)
        }
        self.presentationData = presentationData
        self.maxWidth = maxWidth

        let openGroup = self.groups.first(where: { $0.reaction == self.openReaction })
        let size: CGSize
        var grid: BubblesReactionPeopleGrid?
        if let openGroup {
            let value = BubblesReactionPeopleGrid(count: openGroup.peers.count, maxWidth: maxWidth)
            grid = value
            size = value.cardSize
        } else {
            size = self.collapsedSize
        }
        let componentTransition = ComponentTransition(transition)
        let fadeTransition: ComponentTransition = transition.isAnimated ? .easeInOut(duration: 0.2) : .immediate

        componentTransition.setFrame(view: self.glassView, frame: CGRect(origin: CGPoint(), size: size))
        self.glassView.update(size: size, cornerRadius: 30.0, isDark: isDark, tintColor: .init(kind: .panel), isInteractive: true, transition: componentTransition)
        componentTransition.setFrame(view: self.contentView, frame: CGRect(origin: CGPoint(), size: size))
        self.contentView.layer.cornerRadius = 30.0

        let contentWidth = self.columnsInset * 2.0 + CGFloat(self.groups.count) * BubblesReactionPeopleView.columnWidth
        componentTransition.setFrame(view: self.columnsScrollView, frame: CGRect(origin: CGPoint(), size: size))
        self.columnsScrollView.contentSize = CGSize(width: contentWidth, height: 1.0)
        self.columnsScrollView.isScrollEnabled = openGroup == nil && contentWidth > size.width + 0.5
        self.columnsScrollView.isUserInteractionEnabled = openGroup == nil
        let columnsOffset = self.columnsScrollView.contentOffset.x

        // The header of the open reaction: its bubble a little left of the middle, the count beside it.
        componentTransition.setFrame(view: self.backView, frame: CGRect(x: 12.0, y: 11.0, width: 32.0, height: 32.0))
        fadeTransition.setAlpha(view: self.backView, alpha: openGroup == nil ? 0.0 : 1.0)
        if let openGroup {
            self.countLabel.text = "\(max(openGroup.count, openGroup.peers.count))"
        }
        let countSize = self.countLabel.sizeThatFits(CGSize(width: 100.0, height: 30.0))
        componentTransition.setFrame(view: self.countLabel, frame: CGRect(x: size.width / 2.0 + 14.0, y: 27.0 - countSize.height / 2.0, width: ceil(countSize.width), height: ceil(countSize.height)))
        fadeTransition.setAlpha(view: self.countLabel, alpha: openGroup == nil ? 0.0 : 1.0)

        self.peopleScrollView.isScrollEnabled = grid.map { $0.contentHeight + BubblesReactionPeopleGrid.headerHeight > size.height + 0.5 } ?? false
        self.peopleScrollView.isUserInteractionEnabled = openGroup != nil
        componentTransition.setFrame(view: self.peopleScrollView, frame: CGRect(x: 0.0, y: BubblesReactionPeopleGrid.headerHeight, width: size.width, height: max(1.0, size.height - BubblesReactionPeopleGrid.headerHeight)))
        self.peopleScrollView.contentSize = CGSize(width: 1.0, height: grid?.contentHeight ?? 1.0)
        // Scrolled people go under the header, not over it.
        self.peopleScrollView.clipsToBounds = self.peopleScrollView.isScrollEnabled

        var usedPeople = Set<PersonKey>()
        for (index, group) in self.groups.enumerated() {
            let isOpen = group.reaction == openGroup?.reaction
            let isHidden = openGroup != nil && !isOpen
            let columnX = self.columnsInset + (CGFloat(index) + 0.5) * BubblesReactionPeopleView.columnWidth

            let bubble: ReactionBubbleView
            var bubbleTransition = componentTransition
            if let current = self.columns[group.reaction] {
                bubble = current
            } else {
                bubble = ReactionBubbleView(context: self.context, reaction: group.reaction, size: BubblesReactionPeopleView.bubbleSize)
                self.columns[group.reaction] = bubble
                self.columnsScrollView.addSubview(bubble)
                bubbleTransition = .immediate
            }
            bubble.update(isMine: group.isMine, isDark: isDark, myColor: presentationData.theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x058eff))
            let bubbleCenter = isOpen ? CGPoint(x: columnsOffset + size.width / 2.0 - 12.0, y: 27.0) : CGPoint(x: columnX, y: 34.0)
            bubbleTransition.setPosition(view: bubble, position: bubbleCenter)
            bubbleTransition.setTransform(view: bubble, transform: isOpen ? CATransform3DMakeScale(BubblesReactionPeopleView.headerBubbleScale, BubblesReactionPeopleView.headerBubbleScale, 1.0) : CATransform3DIdentity)
            bubble.updateTail(isOpen: isOpen, transition: bubbleTransition)
            fadeTransition.setAlpha(view: bubble, alpha: isHidden ? 0.0 : 1.0)

            let stackedCount = min(BubblesReactionPeopleView.maxStacked, group.peers.count)
            let stackWidth = BubblesReactionPeopleView.stackedAvatarSize + CGFloat(max(0, stackedCount - 1)) * BubblesReactionPeopleView.stackedStep
            for (personIndex, peer) in group.peers.enumerated() where personIndex < stackedCount || isOpen {
                let key = PersonKey(reaction: group.reaction, peerId: peer.id)
                usedPeople.insert(key)
                let stackIndex = min(personIndex, max(0, stackedCount - 1))
                let stackedCenter = CGPoint(
                    x: columnX - columnsOffset - stackWidth / 2.0 + BubblesReactionPeopleView.stackedAvatarSize / 2.0 + CGFloat(stackIndex) * BubblesReactionPeopleView.stackedStep,
                    y: 95.0 - BubblesReactionPeopleGrid.headerHeight
                )
                let stackedScale = BubblesReactionPeopleView.stackedAvatarSize / BubblesReactionPeopleView.avatarSize

                let person: PersonView
                var personTransition = componentTransition
                if let current = self.people[key] {
                    person = current
                } else {
                    person = PersonView(context: self.context, peer: peer, avatarSize: BubblesReactionPeopleView.avatarSize, width: BubblesReactionPeopleGrid.cellSize.width)
                    self.people[key] = person
                    self.peopleScrollView.insertSubview(person, at: 0)
                    personTransition = .immediate
                    // It comes out of the stack, where it was under the others.
                    person.center = stackedCenter
                    person.layer.transform = CATransform3DMakeScale(stackedScale, stackedScale, 1.0)
                    if transition.isAnimated {
                        person.alpha = 0.0
                        personTransition = componentTransition
                    }
                }
                person.update(theme: presentationData.theme, textColor: textColor)
                person.layer.zPosition = CGFloat(-personIndex)
                if isOpen, let grid {
                    personTransition.setPosition(view: person, position: grid.avatarCenter(index: personIndex, count: group.peers.count))
                    personTransition.setTransform(view: person, transform: CATransform3DIdentity)
                } else {
                    personTransition.setPosition(view: person, position: stackedCenter)
                    personTransition.setTransform(view: person, transform: CATransform3DMakeScale(stackedScale, stackedScale, 1.0))
                }
                person.isUserInteractionEnabled = isOpen
                if let grid, isOpen {
                    // A person alone in the card has all of its width for the name.
                    person.updateNameWidth(grid.columns == 1 ? size.width - 24.0 : BubblesReactionPeopleGrid.cellSize.width - 4.0)
                }
                person.updateName(isVisible: isOpen, transition: fadeTransition)
                person.updateRing(isVisible: !isOpen && stackedCount > 1, color: isDark ? UIColor(rgb: 0x3a3a3c) : UIColor(rgb: 0xe4e4e8))
                fadeTransition.setAlpha(view: person, alpha: isHidden ? 0.0 : 1.0)
            }
        }
        for (key, person) in self.people where !usedPeople.contains(key) {
            self.people.removeValue(forKey: key)
            // Back into the stack it came out of.
            let index = self.groups.firstIndex(where: { $0.reaction == key.reaction }) ?? 0
            let columnX = self.columnsInset + (CGFloat(index) + 0.5) * BubblesReactionPeopleView.columnWidth - columnsOffset
            componentTransition.setPosition(view: person, position: CGPoint(x: columnX, y: 95.0 - BubblesReactionPeopleGrid.headerHeight))
            person.updateName(isVisible: false, transition: fadeTransition)
            fadeTransition.setAlpha(view: person, alpha: 0.0, completion: { [weak person] _ in
                person?.removeFromSuperview()
            })
        }
        return size
    }

    public func animateIn() {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.25, delay: 0.08)
        self.layer.animateSpring(from: 0.8 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.5, delay: 0.08, damping: 100.0)
        self.animateBlur(from: 14.0, to: 0.0, duration: 0.35, delay: 0.08)
    }

    public func animateOut() {
        self.isUserInteractionEnabled = false
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false)
        self.layer.animateScale(from: 1.0, to: 0.85, duration: 0.2, removeOnCompletion: false)
        self.animateBlur(from: 0.0, to: 14.0, duration: 0.2, delay: 0.0)
    }

    private func animateBlur(from: CGFloat, to: CGFloat, duration: Double, delay: Double) {
        guard let blur = CALayer.blur() else {
            return
        }
        let layer = self.contentView.layer
        blur.setValue(to as NSNumber, forKey: "inputRadius")
        layer.filters = [blur]
        layer.animate(from: from as NSNumber, to: to as NSNumber, keyPath: "filters.gaussianBlur.inputRadius", timingFunction: CAMediaTimingFunctionName.easeOut.rawValue, duration: duration, delay: delay, removeOnCompletion: true, completion: { [weak layer] _ in
            if to == 0.0 {
                layer?.filters = nil
            }
        })
    }
}

extension BubblesReactionPeopleView: UIScrollViewDelegate {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if self.canLoadMore && scrollView.bounds.maxY > scrollView.contentSize.height - 100.0 && self.openReaction != nil {
            self.canLoadMore = false
            self.listContext.loadMore()
        }
    }
}

/// A reaction in a round bubble with two dots under it, towards the faces.
private final class ReactionBubbleView: UIView {
    private let circleView = UIView()
    private let dotViews = [UIView(), UIView()]
    private let label = UILabel()
    private var customLayer: InlineStickerItemLayer?
    private let size: CGFloat

    init(context: AccountContext, reaction: MessageReaction.Reaction, size: CGFloat) {
        self.size = size
        super.init(frame: CGRect(x: 0.0, y: 0.0, width: size, height: size))
        self.isUserInteractionEnabled = false

        for view in self.dotViews {
            self.addSubview(view)
        }
        self.circleView.frame = self.bounds
        self.circleView.layer.cornerRadius = size / 2.0
        self.addSubview(self.circleView)

        let text: String?
        switch reaction {
        case let .builtin(value):
            text = value
        case .stars:
            text = "⭐️"
        case let .custom(fileId):
            text = nil
            let side: CGFloat = 30.0
            let layer = InlineStickerItemLayer(context: context, userLocation: .other, attemptSynchronousLoad: false, emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: fileId, file: nil, custom: nil), file: nil, cache: context.animationCache, renderer: context.animationRenderer, placeholderColor: UIColor(white: 1.0, alpha: 0.1), pointSize: CGSize(width: side * 2.0, height: side * 2.0))
            layer.frame = CGRect(x: (size - side) / 2.0, y: (size - side) / 2.0, width: side, height: side)
            layer.isVisibleForAnimations = context.sharedContext.energyUsageSettings.loopEmoji
            self.layer.addSublayer(layer)
            self.customLayer = layer
        }
        if let text {
            self.label.font = UIFont.systemFont(ofSize: 27.0)
            self.label.text = text
            let labelSize = self.label.sizeThatFits(CGSize(width: 60.0, height: 60.0))
            self.label.frame = CGRect(x: (size - labelSize.width) / 2.0, y: (size - labelSize.height) / 2.0, width: labelSize.width, height: labelSize.height)
            self.addSubview(self.label)
        }
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func update(isMine: Bool, isDark: Bool, myColor: UIColor) {
        // Your own reaction is in your bubbles' colour, as on the message.
        let color = isMine ? myColor : (isDark ? UIColor(rgb: 0x232326) : UIColor(rgb: 0xffffff))
        self.circleView.backgroundColor = color
        for view in self.dotViews {
            view.backgroundColor = color
        }
    }

    func updateTail(isOpen: Bool, transition: ComponentTransition) {
        // Straight down over the stack of faces, aside in the header.
        let middle = self.size / 2.0
        let places: [(center: CGPoint, diameter: CGFloat)] = isOpen
            ? [(CGPoint(x: middle + 14.0, y: self.size - 5.0), 11.0), (CGPoint(x: middle + 20.0, y: self.size + 3.0), 5.0)]
            : [(CGPoint(x: middle, y: self.size - 1.0), 12.0), (CGPoint(x: middle, y: self.size + 10.0), 5.0)]
        for (view, place) in zip(self.dotViews, places) {
            transition.setFrame(view: view, frame: CGRect(x: place.center.x - place.diameter / 2.0, y: place.center.y - place.diameter / 2.0, width: place.diameter, height: place.diameter))
            view.layer.cornerRadius = place.diameter / 2.0
        }
    }
}

/// A face, and the name under it while its reaction is open. The view's middle is the face's.
private final class PersonView: UIView {
    let peer: EnginePeer
    private let context: AccountContext
    private let avatarNode: AvatarNode
    private let ringView = UIView()
    private let nameLabel = UILabel()
    private weak var theme: PresentationTheme?

    init(context: AccountContext, peer: EnginePeer, avatarSize: CGFloat, width: CGFloat) {
        self.context = context
        self.peer = peer
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 17.0))
        super.init(frame: CGRect(x: 0.0, y: 0.0, width: avatarSize, height: avatarSize))

        self.ringView.frame = self.bounds.insetBy(dx: -2.0, dy: -2.0)
        self.ringView.layer.cornerRadius = self.ringView.bounds.width / 2.0
        self.addSubview(self.ringView)
        self.avatarNode.frame = self.bounds
        self.avatarNode.isUserInteractionEnabled = false
        self.addSubview(self.avatarNode.view)

        self.nameLabel.font = UIFont.systemFont(ofSize: 11.0)
        self.nameLabel.textAlignment = .center
        self.nameLabel.text = peer.compactDisplayTitle
        self.nameLabel.alpha = 0.0
        self.nameLabel.frame = CGRect(x: (avatarSize - width) / 2.0 + 2.0, y: avatarSize + 5.0, width: width - 4.0, height: 14.0)
        self.addSubview(self.nameLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.accessibilityLabel = peer.compactDisplayTitle
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    func update(theme: PresentationTheme, textColor: UIColor) {
        self.nameLabel.textColor = textColor
        if self.theme !== theme {
            self.theme = theme
            self.avatarNode.setPeer(context: self.context, theme: theme, peer: self.peer, displayDimensions: self.bounds.size)
        }
    }

    func updateNameWidth(_ width: CGFloat) {
        self.nameLabel.frame = CGRect(x: (self.bounds.width - width) / 2.0, y: self.bounds.height + 5.0, width: width, height: 14.0)
    }

    func updateName(isVisible: Bool, transition: ComponentTransition) {
        transition.setAlpha(view: self.nameLabel, alpha: isVisible ? 1.0 : 0.0)
    }

    func updateRing(isVisible: Bool, color: UIColor) {
        self.ringView.backgroundColor = color
        self.ringView.isHidden = !isVisible
    }
}
