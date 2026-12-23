import Foundation
import UIKit
import SwiftSignalKit
import Display
import ComponentFlow
import AvatarNode
import TelegramPresentationData
import AccountContext
import BubblesNickBadge
import TelegramUIPreferences
import TelegramCore
import PeerPresenceStatusManager
import ChatTitleActivityNode
import AnimatedTextComponent
import PhoneNumberFormat
import TelegramStringFormatting
import EmojiStatusComponent
import GlassBackgroundComponent
import NewsFeedSupport

/// The pill's labels as an expansion borrows them: frames in the content container's coordinates, and the colours they
/// are drawn in.
public final class ChatTitleExpansionLabels {
    public let title: UIView
    public let titleFrame: CGRect
    public let titleColor: UIColor
    /// The layers the title's text is coloured through (its emoji drawn apart, untinted): an expansion runs the ink on
    /// them rather than recolouring the whole title.
    public let titleTintLayers: [CALayer]
    /// The status line in a wrapper the size of its text (the status node itself has no width).
    public let status: UIView?
    public let statusFrame: CGRect
    public let statusColor: UIColor
    /// The content container itself, holding the icons once the title and status are out of it.
    public let rest: UIView
    public let restFrame: CGRect

    init(title: UIView, titleFrame: CGRect, titleColor: UIColor, titleTintLayers: [CALayer], status: UIView?, statusFrame: CGRect, statusColor: UIColor, rest: UIView, restFrame: CGRect) {
        self.title = title
        self.titleFrame = titleFrame
        self.titleColor = titleColor
        self.titleTintLayers = titleTintLayers
        self.status = status
        self.statusFrame = statusFrame
        self.statusColor = statusColor
        self.rest = rest
        self.restFrame = restFrame
    }
}

/// The colour a status line is drawn in: its text's, or its activity's.
private func chatTitleActivityColor(_ state: ChatTitleActivityNodeState) -> UIColor? {
    switch state {
    case .none:
        return nil
    case let .info(text, _), let .interactingWithEmoji(text, _):
        return text.length == 0 ? nil : text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
    case let .typingText(_, color), let .uploading(_, color), let .recordingVoice(_, color), let .recordingVideo(_, color), let .playingGame(_, color), let .choosingSticker(_, color):
        return color
    }
}

/// An icon before a chat's title, standing in for the avatar the header has no room for.
public enum ChatTitleLeadingIcon: Equatable {
    /// Saved Messages' avatar (its own chat, not My Notes).
    case savedMessages
    /// A topic's or thread's icon.
    case emojiStatus(EmojiStatusComponent.Content)
    /// A peer's avatar: the other side of a Saved Messages or direct-messages chat.
    case peer(EnginePeer, imageOverride: AvatarNodeImageOverride?)
}

/// The wrapper a navigation transition is lent the pill's contents in (`lendGlassPillContent`). The title lays them out
/// about its centre, and the transition gives it the size of the capsule it makes, which can come after the title's last
/// layout (lent at the wide pill a chat header has before its right button, the capsule made at the narrow one): it keeps
/// them on its centre whatever size it is given, instead of half a width change off the pill until the hand-over.
private final class ChatTitleGlassPillContentWrapperView: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()

        let center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        for subview in self.subviews {
            subview.center = center
        }
    }
}

func makeChatTitleGlassPillContentWrapper(size: CGSize) -> UIView {
    return ChatTitleGlassPillContentWrapperView(frame: CGRect(origin: CGPoint(), size: size))
}

public final class ChatNavigationBarTitleView: UIView, NavigationBarGlassPillTitleView {
    private final class ContentData: Equatable {
        let context: AccountContext
        let theme: PresentationTheme
        let preferClearGlass: Bool
        let wallpaper: TelegramWallpaper
        let strings: PresentationStrings
        let dateTimeFormat: PresentationDateTimeFormat
        let nameDisplayOrder: PresentationPersonNameOrder
        let content: ChatTitleContent
        let labelsWithoutGlass: Bool
        let leadingIcon: ChatTitleLeadingIcon?
        
        init(context: AccountContext, theme: PresentationTheme, preferClearGlass: Bool, wallpaper: TelegramWallpaper, strings: PresentationStrings, dateTimeFormat: PresentationDateTimeFormat, nameDisplayOrder: PresentationPersonNameOrder, content: ChatTitleContent, labelsWithoutGlass: Bool, leadingIcon: ChatTitleLeadingIcon?) {
            self.context = context
            self.theme = theme
            self.preferClearGlass = preferClearGlass
            self.wallpaper = wallpaper
            self.strings = strings
            self.dateTimeFormat = dateTimeFormat
            self.nameDisplayOrder = nameDisplayOrder
            self.content = content
            self.labelsWithoutGlass = labelsWithoutGlass
            self.leadingIcon = leadingIcon
        }
        
        static func ==(lhs: ContentData, rhs: ContentData) -> Bool {
            if lhs.context !== rhs.context {
                return false
            }
            if lhs.theme !== rhs.theme {
                return false
            }
            if lhs.preferClearGlass != rhs.preferClearGlass {
                return false
            }
            if lhs.wallpaper != rhs.wallpaper {
                return false
            }
            if lhs.strings !== rhs.strings {
                return false
            }
            if lhs.dateTimeFormat != rhs.dateTimeFormat {
                return false
            }
            if lhs.nameDisplayOrder != rhs.nameDisplayOrder {
                return false
            }
            if lhs.content != rhs.content {
                return false
            }
            if lhs.labelsWithoutGlass != rhs.labelsWithoutGlass {
                return false
            }
            if lhs.leadingIcon != rhs.leadingIcon {
                return false
            }
            return true
        }
    }
    
    private let parentTitleState = ComponentState()
    private let title = ComponentView<Empty>()
    
    private var contentData: ContentData?
    private var activities: ChatTitleComponent.Activities?
    private var networkState: AccountNetworkState?
    
    private var ignoreParentTransitionRequests: Bool = false
    public var requestUpdate: ((ContainedViewLayoutTransition) -> Void)?
    
    public var tapAction: (() -> Void)?
    public var longTapAction: (() -> Void)?
    
    override public init(frame: CGRect) {
        super.init(frame: frame)
    }
    
    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public func animateLayoutTransition() {
    }

    // MARK: Bubbles — Messages-style header: the peer's avatar centered in the bar's row, the name pill under it.

    /// The avatar's side.
    public static let bubblesAvatarSize: CGFloat = 56.0
    /// How far the title view tucks under the avatar's bottom. The pill sits 11 pt down in the title view, so 16 makes
    /// the avatar overlap the pill by 5 pt, as in Messages, clear of the name (11 left them edge to edge).
    public static let bubblesPillOverlap: CGFloat = 16.0
    /// How far the avatar sits below the bar row's top: room between it and the Dynamic Island.
    public static let bubblesAvatarTopGap: CGFloat = 4.0
    /// What the bar grows by to hold the pill under the avatar (and the gap above the avatar).
    public static let bubblesExtraHeight: CGFloat = 42.0 + 8.0 - 5.0

    private var bubblesAvatarNode: AvatarNode?
    /// The same avatar inside the pill's glass content. The bar's glass container draws every glass shape over the
    /// rest of its content, so the avatar itself shows under the pill; this copy draws its overlap over it.
    private var bubblesAvatarMirror: AvatarNode?
    /// The green dot in the avatar's corner while the other person is online.
    private var bubblesOnlineDot: UIView?
    /// The same dot on the avatar's copy in the pill, for the part of the dot the pill would cover.
    private var bubblesMirrorOnlineDot: UIView?

    private func bubblesUpdateOnlineDot(isOnline: Bool, theme: PresentationTheme, avatarNode: AvatarNode) {
        Self.bubblesPlaceOnlineDot(&self.bubblesOnlineDot, isOnline: isOnline, theme: theme, avatarNode: avatarNode)
        if let mirror = self.bubblesAvatarMirror {
            Self.bubblesPlaceOnlineDot(&self.bubblesMirrorOnlineDot, isOnline: isOnline, theme: theme, avatarNode: mirror)
        }
    }

    private static func bubblesPlaceOnlineDot(_ dotRef: inout UIView?, isOnline: Bool, theme: PresentationTheme, avatarNode: AvatarNode) {
        guard isOnline else {
            dotRef?.removeFromSuperview()
            dotRef = nil
            return
        }
        let dot: UIView
        if let current = dotRef {
            dot = current
        } else {
            dot = UIView()
            dot.isUserInteractionEnabled = false
            dot.backgroundColor = UIColor(rgb: 0x34c759)
            dot.layer.borderWidth = 2.0
            dotRef = dot
        }
        // On the avatar's own view: it goes with the avatar into the profile.
        if dot.superview !== avatarNode.view {
            avatarNode.view.addSubview(dot)
        }
        let side: CGFloat = 15.0
        dot.layer.borderColor = theme.list.plainBackgroundColor.cgColor
        dot.layer.cornerRadius = side * 0.5
        // In the bottom right corner of the avatar's square, past its circle.
        let origin = ChatNavigationBarTitleView.bubblesAvatarSize - side + 1.0
        dot.frame = CGRect(x: origin, y: origin, width: side, height: side)
    }

    public var hasBubblesAvatar: Bool {
        return self.bubblesAvatarNode != nil
    }

    /// The avatar over the pill: the chat → profile expansion flies it into the profile's avatar.
    public var bubblesAvatar: AvatarNode? {
        return self.bubblesAvatarNode
    }

    public func setBubblesAvatar(context: AccountContext, theme: PresentationTheme, peer: EnginePeer?, overrideImage: AvatarNodeImageOverride?, synchronousLoad: Bool) {
        let avatarNode: AvatarNode
        if let current = self.bubblesAvatarNode {
            avatarNode = current
        } else {
            avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 22.0))
            avatarNode.view.isUserInteractionEnabled = true
            avatarNode.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.bubblesAvatarTapped)))
            let holdRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.bubblesAvatarHeld(_:)))
            holdRecognizer.minimumPressDuration = bubblesStatusHoldDuration
            avatarNode.view.addGestureRecognizer(holdRecognizer)
            self.bubblesAvatarNode = avatarNode
            // Over the name pill, which tucks under its bottom, as in Messages.
            self.addSubview(avatarNode.view)
        }
        let size = ChatNavigationBarTitleView.bubblesAvatarSize
        avatarNode.setPeer(context: context, theme: theme, peer: peer, overrideImage: overrideImage, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: synchronousLoad, displayDimensions: CGSize(width: size, height: size))
        let mirror: AvatarNode
        if let current = self.bubblesAvatarMirror {
            mirror = current
        } else {
            mirror = AvatarNode(font: avatarPlaceholderFont(size: 22.0))
            mirror.view.isUserInteractionEnabled = false
            self.bubblesAvatarMirror = mirror
        }
        if self.bubblesTouchRecognizer == nil {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.bubblesTouchChanged(_:)))
            recognizer.minimumPressDuration = 0.0
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = BubblesSimultaneousDelegate.shared
            self.addGestureRecognizer(recognizer)
            self.bubblesTouchRecognizer = recognizer
        }
        mirror.setPeer(context: context, theme: theme, peer: peer, overrideImage: overrideImage, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: synchronousLoad, displayDimensions: CGSize(width: size, height: size))
        self.bubblesTheme = theme
        self.bubblesPeerArguments = (context, peer, overrideImage)
        if let copy = self.bubblesTransitionAvatar {
            copy.setPeer(context: context, theme: theme, peer: peer, overrideImage: overrideImage, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: synchronousLoad, displayDimensions: CGSize(width: size, height: size))
        }
    }

    private var bubblesTheme: PresentationTheme?
    private var bubblesPeerArguments: (AccountContext, EnginePeer?, AvatarNodeImageOverride?)?

    private var bubblesTouchRecognizer: UILongPressGestureRecognizer?

    /// Under a finger the pill's glass swells, drawn by the system with everything in it, the avatar's copy too, beside
    /// the avatar: the copy steps out while a finger is on the header and comes back once the pill has settled.
    @objc private func bubblesTouchChanged(_ recognizer: UILongPressGestureRecognizer) {
        guard let mirror = self.bubblesAvatarMirror else {
            return
        }
        switch recognizer.state {
        case .began:
            mirror.layer.removeAnimation(forKey: "opacity")
            mirror.alpha = 0.0
        case .ended, .cancelled, .failed:
            mirror.alpha = 1.0
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 0.0 as NSNumber
            animation.toValue = 1.0 as NSNumber
            animation.beginTime = CACurrentMediaTime() + 0.35
            animation.duration = 0.2
            animation.fillMode = .backwards
            mirror.layer.add(animation, forKey: "opacity")
        default:
            break
        }
    }

    /// While an expansion (the pill growing into the profile) has the pill's content, the copy stays out of it: the
    /// avatar itself flies into the profile.
    private var bubblesMirrorSuspended = false

    /// The copy of the avatar in the pill's content container (under the title and the status). The container goes with
    /// the pill's content into a navigation transition, which draws it over the pill's glass, so the avatar overlaps the
    /// pill during the transition as well, not only once it ends.
    private func bubblesPlaceAvatarMirror() {
        guard let mirror = self.bubblesAvatarMirror else {
            return
        }
        if !self.bubblesMirrorSuspended, !self.isGlassPillDetached, let pill = (self.title.view as? ChatTitleComponent.View)?.bubblesPillContent {
            if mirror.view.superview !== pill.view {
                pill.view.insertSubview(mirror.view, at: 0)
            }
            mirror.view.isHidden = false
            // The pill and the avatar animate on their own curves (a hold for the status springs the pill, a navigation
            // transition carries the pill's content on its own): the copy follows what is on screen each frame until they
            // settle, or it shows beside the avatar.
            self.bubblesFollowAvatar(for: 0.8)
        } else {
            mirror.view.isHidden = true
        }
    }

    private var bubblesFollowLink: CADisplayLink?
    private var bubblesFollowUntil: Double = 0.0

    private func bubblesFollowAvatar(for duration: Double) {
        self.bubblesFollowUntil = max(self.bubblesFollowUntil, CACurrentMediaTime() + duration)
        self.bubblesSyncAvatarMirror()
        self.bubblesSyncTransitionAvatar()
        if self.bubblesFollowLink == nil {
            let link = CADisplayLink(target: BubblesWeakTarget(self), selector: #selector(BubblesWeakTarget.tick))
            link.add(to: .main, forMode: .common)
            self.bubblesFollowLink = link
        }
    }

    /// The pill's content (or the avatar) came back from a transition and no frame has shown it here yet: what was on
    /// screen last is still in the transition's place, and the copy placed by it drew a piece of a second avatar in the
    /// pill for a frame. For the next display frames the copy goes by the layout (more than one: a display link's tick
    /// may come in the same pass as the return, before it is on screen).
    private var bubblesPillReturnedFrames = 0

    fileprivate func bubblesFollowTick() {
        self.bubblesPillReturnedFrames = max(0, self.bubblesPillReturnedFrames - 1)
        self.bubblesSyncAvatarMirror()
        self.bubblesSyncTransitionAvatar(fromTick: true)
        if self.isGlassPillDetached {
            // As long as the transition has the pill.
            self.bubblesFollowUntil = max(self.bubblesFollowUntil, CACurrentMediaTime() + 0.1)
        }
        if CACurrentMediaTime() > self.bubblesFollowUntil {
            self.bubblesFollowLink?.invalidate()
            self.bubblesFollowLink = nil
            self.bubblesSyncAvatarMirror()
        }
    }

    /// Puts the copy where the avatar is on screen, in the pill content's on-screen coordinates.
    private func bubblesSyncAvatarMirror() {
        guard let avatarNode = self.bubblesAvatarNode, let mirror = self.bubblesAvatarMirror, !mirror.view.isHidden, let pillView = mirror.view.superview else {
            return
        }
        let fromModel = self.bubblesPillReturnedFrames > 0
        let avatarLayer = (fromModel ? nil : avatarNode.layer.presentation()) ?? avatarNode.layer
        let pillLayer = (fromModel ? nil : pillView.layer.presentation()) ?? pillView.layer
        let selfLayer = (fromModel ? nil : self.layer.presentation()) ?? self.layer
        let frameInSelf = selfLayer.convert(avatarLayer.bounds, from: avatarLayer)
        let frame = selfLayer.convert(frameInSelf, to: pillLayer)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mirror.layer.removeAllAnimations()
        mirror.frame = frame
        CATransaction.commit()
    }

    public func removeBubblesAvatar() {
        if let avatarNode = self.bubblesAvatarNode {
            self.bubblesAvatarNode = nil
            self.bubblesOnlineDot = nil
            self.bubblesMirrorOnlineDot = nil
            avatarNode.view.removeFromSuperview()
        }
        if let mirror = self.bubblesAvatarMirror {
            self.bubblesAvatarMirror = nil
            mirror.view.removeFromSuperview()
        }
        self.bubblesRemoveTransitionAvatar()
        self.bubblesFollowLink?.invalidate()
        self.bubblesFollowLink = nil
        if let recognizer = self.bubblesTouchRecognizer {
            self.removeGestureRecognizer(recognizer)
            self.bubblesTouchRecognizer = nil
        }
    }

    /// Holding the avatar shows the status, as holding the pill does.
    @objc private func bubblesAvatarHeld(_ recognizer: UILongPressGestureRecognizer) {
        (self.title.view as? ChatTitleComponent.View)?.bubblesHoldGesture(recognizer)
    }

    @objc private func bubblesAvatarTapped() {
        self.lastTapTime = CACurrentMediaTime()
        self.tapAction?()
    }

    override public func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if super.point(inside: point, with: event) {
            return true
        }
        for subview in self.subviews where !subview.isHidden && subview.alpha > 0.01 {
            if subview.frame.contains(point) {
                return true
            }
        }
        return false
    }

    /// The header's glass pill: in a navigation transition it is the bar's second right platter, which the transition
    /// draws (showing what it shows, lent live) while this view hides it.
    /// Bubbles: the pill's height under the avatar, as last laid out.
    public var bubblesPillHeight: CGFloat? {
        return (self.title.view as? ChatTitleComponent.View)?.bubblesPillHeight
    }

    /// Bubbles: called when the pill under the avatar changes height (the status line shown or hidden, the pill held).
    public var bubblesPillHeightChanged: ((ComponentTransition) -> Void)?

    public var glassPillFrame: CGRect? {
        guard let titleView = self.title.view as? ChatTitleComponent.View, let frame = titleView.glassPillFrame else {
            return nil
        }
        return titleView.convert(frame, to: self)
    }

    public var isGlassPillDetached: Bool = false {
        didSet {
            (self.title.view as? ChatTitleComponent.View)?.isGlassPillDetached = self.isGlassPillDetached
            if self.isGlassPillDetached != oldValue {
                if self.isGlassPillDetached {
                    self.bubblesFollowAvatar(for: 1.0)
                } else {
                    self.bubblesLentWrapper = nil
                    self.bubblesPillReturnedFrames = 4
                    self.bubblesRemoveTransitionAvatar()
                    self.bubblesPlaceAvatarMirror()
                }
            }
        }
    }

    /// The pill's content while a navigation transition has it, to find where the transition draws its glass.
    private weak var bubblesLentWrapper: UIView?
    /// A whole copy of the avatar over the transition's glass while the pill is detached: the transition draws the pill
    /// over the bar's content, the avatar too, and the avatar is meant to overlap the pill. It follows the avatar on
    /// screen each frame, at the avatar's own opacity.
    private var bubblesTransitionAvatar: AvatarNode?
    private var bubblesTransitionOnlineDot: UIView?
    private var bubblesTransitionAvatarTicks = 0
    /// The pill's opacity in the transition at the last display frame, and since when it has been going (media time).
    private var bubblesTransitionPillOpacity: Float?
    private var bubblesTransitionLeaveStart: Double?

    /// The view the transition's glass is in, the copy's parent: the ancestor that holds the transition's capsules.
    private func bubblesTransitionHost() -> (host: UIView, above: UIView)? {
        var current = self.bubblesLentWrapper
        while let view = current, let parent = view.superview {
            if NSStringFromClass(type(of: view)).contains("PlatterTransitionView") {
                return (parent, view)
            }
            current = parent
        }
        return nil
    }

    private func bubblesRemoveTransitionAvatar() {
        if self.bubblesTransitionAvatar != nil {
            self.bubblesAvatarNode?.view.isHidden = false
        }
        self.bubblesTransitionAvatar?.view.removeFromSuperview()
        self.bubblesTransitionAvatar = nil
        self.bubblesTransitionAvatarTicks = 0
        self.bubblesTransitionPillOpacity = nil
        self.bubblesTransitionLeaveStart = nil
        self.bubblesTransitionOnlineDot = nil
    }

    private func bubblesSyncTransitionAvatar(fromTick: Bool = false) {
        guard self.isGlassPillDetached, !self.bubblesMirrorSuspended, let avatarNode = self.bubblesAvatarNode, let window = self.window, let (host, above) = self.bubblesTransitionHost() else {
            self.bubblesRemoveTransitionAvatar()
            return
        }
        let copy: AvatarNode
        if let current = self.bubblesTransitionAvatar {
            copy = current
        } else {
            copy = AvatarNode(font: avatarPlaceholderFont(size: 22.0))
            copy.view.isUserInteractionEnabled = false
            // Shown from the first display frame on: when the transition takes the pill the bar is not laid out yet, and
            // the avatar is not where the transition will put it.
            copy.view.isHidden = true
            if let theme = self.bubblesTheme, let (context, peer, overrideImage) = self.bubblesPeerArguments {
                let size = ChatNavigationBarTitleView.bubblesAvatarSize
                copy.setPeer(context: context, theme: theme, peer: peer, overrideImage: overrideImage, emptyColor: theme.list.mediaPlaceholderColor, synchronousLoad: true, displayDimensions: CGSize(width: size, height: size))
            }
            self.bubblesTransitionAvatar = copy
        }
        if copy.view.superview !== host {
            host.insertSubview(copy.view, aboveSubview: above)
        } else if host.subviews.last !== copy.view {
            host.bringSubviewToFront(copy.view)
        }
        let windowLayer = window.layer
        var frame: CGRect
        var opacity: Float
        if let wrapper = self.bubblesLentWrapper, let relative = self.bubblesAvatarInPill, wrapper.bounds.width > 0.0, wrapper.bounds.height > 0.0, let wrapperLayer = wrapper.layer.presentation(), let hostLayer = host.layer.presentation() {
            // On the pill itself: the transition moves the pill's content on its own path (keyframes on the render
            // server), and the bar the avatar sits in goes another way, so an avatar following its own place splits from
            // the pill. Where the content is this frame, and at its scale, the avatar keeps the place it has over the pill
            // at rest.
            let rect = hostLayer.convert(wrapperLayer.bounds, from: wrapperLayer)
            let scaleX = rect.width / wrapper.bounds.width
            let scaleY = rect.height / wrapper.bounds.height
            let scale = sqrt(max(0.0, scaleX * scaleY))
            let center = CGPoint(x: rect.minX + relative.midX * scaleX, y: rect.minY + relative.midY * scaleY)
            let size = CGSize(width: relative.width * scale, height: relative.height * scale)
            frame = CGRect(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5, width: size.width, height: size.height)
            // As visible as the pill's content: the opacities from it up to the copy's parent.
            opacity = 1.0
            var layer: CALayer? = wrapper.layer
            while let current = layer, current !== host.layer {
                opacity *= (current.presentation() ?? current).opacity
                if current.isHidden {
                    opacity = 0.0
                }
                layer = current.superlayer
            }
            // Leaving the chat, the pill blurs as it goes while the avatar would stay sharp over the other screen's
            // title: it fades out quickly once the pill begins to go. Not from the transition's start: under a swipe the
            // pill stays whole until the finger lets go, and for good if the swipe is cancelled.
            if fromTick {
                let previous = self.bubblesTransitionPillOpacity ?? opacity
                self.bubblesTransitionPillOpacity = opacity
                if opacity > 0.995 || opacity > previous + 0.001 {
                    self.bubblesTransitionLeaveStart = nil
                } else if opacity < previous - 0.001, self.bubblesTransitionLeaveStart == nil {
                    self.bubblesTransitionLeaveStart = CACurrentMediaTime()
                }
            }
            if let start = self.bubblesTransitionLeaveStart {
                opacity *= Float(max(0.0, 1.0 - (CACurrentMediaTime() - start) / 0.05))
            }
        } else {
            // Where the avatar is on screen, and how visible: the opacities of everything from it up to the window.
            let avatarLayer = avatarNode.layer.presentation() ?? avatarNode.layer
            let frameInWindow = avatarLayer.convert(avatarLayer.bounds, to: windowLayer)
            let hostLayer = host.layer.presentation() ?? host.layer
            frame = windowLayer.convert(frameInWindow, to: hostLayer)
            // The copy's opacity is the avatar's own and that of everything above it.
            opacity = (avatarNode.layer.presentation() ?? avatarNode.layer).opacity
            var layer: CALayer? = avatarNode.layer.superlayer
            while let current = layer, current !== windowLayer {
                opacity *= (current.presentation() ?? current).opacity
                if current.isHidden {
                    opacity = 0.0
                }
                layer = current.superlayer
            }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        copy.layer.removeAllAnimations()
        copy.frame = frame
        copy.layer.opacity = opacity
        if fromTick {
            // The first display frame still has the bar where it will end, before the transition moves it.
            self.bubblesTransitionAvatarTicks += 1
            if self.bubblesTransitionAvatarTicks >= 2 {
                copy.view.isHidden = false
                // The copy stands in for the avatar: it follows a frame behind, so both at once would show double.
                avatarNode.view.isHidden = true
            }
        }
        if self.bubblesTransitionAvatarTicks < 2 {
            // Until the copy shows: coming in, the bar slides in from the side while the pill is already where it will
            // rest, and the avatar flashed at the screen's edge before the copy showed over the pill.
            let hostLayer = host.layer.presentation() ?? host.layer
            let avatarLayer = avatarNode.layer.presentation() ?? avatarNode.layer
            let own = hostLayer.convert(CGPoint(x: avatarLayer.bounds.midX, y: avatarLayer.bounds.midY), from: avatarLayer)
            if hypot(own.x - frame.midX, own.y - frame.midY) > 8.0 {
                avatarNode.view.isHidden = true
            }
        }
        CATransaction.commit()
        let isOnline = (self.title.view as? ChatTitleComponent.View)?.bubblesIsPeerOnline ?? false
        if let theme = self.bubblesTheme {
            Self.bubblesPlaceOnlineDot(&self.bubblesTransitionOnlineDot, isOnline: isOnline, theme: theme, avatarNode: copy)
        }
    }

    /// The avatar's frame over the pill at rest, in the pill's own space (its origin at the pill's top left).
    private var bubblesAvatarInPill: CGRect?

    public func lendGlassPillContent() -> UIView? {
        if let titleView = self.title.view as? ChatTitleComponent.View, let pillFrame = titleView.glassPillFrame, let avatarNode = self.bubblesAvatarNode {
            // Read before the content is lent, while the layout still has both where they rest.
            let pillInSelf = pillFrame.offsetBy(dx: titleView.frame.minX, dy: titleView.frame.minY)
            self.bubblesAvatarInPill = avatarNode.frame.offsetBy(dx: -pillInSelf.minX, dy: -pillInSelf.minY)
        }
        let wrapper = (self.title.view as? ChatTitleComponent.View)?.lendGlassPillContent()
        if wrapper != nil {
            // The lent content is blurred, faded and scaled by the transition on the pill's own path, so the copy of the
            // avatar's overlap stays out of it; a whole copy of the avatar goes over the transition's glass instead.
            self.bubblesLentWrapper = wrapper
            self.bubblesPlaceAvatarMirror()
            // The copy inside the pill's content would ride the transition with it, blurred over the other screen's
            // title; the whole copy over the glass stands in for it until the pill is back.
            self.bubblesAvatarMirror?.view.isHidden = true
            self.bubblesFollowAvatar(for: 1.0)
        }
        return wrapper
    }

    /// The title and the status line, lent separately to an expansion (the pill growing into the profile); only while
    /// the pill is detached.
    public func lendExpansionLabels() -> ChatTitleExpansionLabels? {
        let labels = (self.title.view as? ChatTitleComponent.View)?.lendExpansionLabels()
        if labels != nil {
            self.bubblesMirrorSuspended = true
            self.bubblesPlaceAvatarMirror()
        }
        return labels
    }

    /// The bar was laid out while the avatar was away in a flight.
    private var bubblesNeedsAvatarLayout = false

    public func reclaimExpansionLabels() {
        (self.title.view as? ChatTitleComponent.View)?.reclaimExpansionLabels()
        self.bubblesPillReturnedFrames = 4
        if self.bubblesNeedsAvatarLayout, self.bubblesAvatarNode?.view.superview === self {
            self.bubblesNeedsAvatarLayout = false
            self.update(transition: .immediate)
        }
        if self.bubblesMirrorSuspended {
            self.bubblesMirrorSuspended = false
            self.bubblesPlaceAvatarMirror()
        }
    }

    /// When the pill was last tapped (media time): an expansion carries the press on from there.
    public private(set) var lastTapTime: Double?

    public func prepareSnapshotState() -> ChatTitleView.SnapshotState? {
        //return titleView.contentView?.snapshotView(afterScreenUpdates: false)
        return nil
    }
    
    public func animateFromSnapshot(_ snapshotState: ChatTitleView.SnapshotState, direction: ChatTitleView.AnimateFromSnapshotDirection) {
        guard let titleView = self.title.view as? ChatTitleComponent.View else {
            return
        }
        //titleView.contentView?.animateFromSnapshot(snapshotState, direction: direction)
        titleView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
    }
    
    public func update(
        context: AccountContext,
        theme: PresentationTheme,
        preferClearGlass: Bool,
        wallpaper: TelegramWallpaper,
        strings: PresentationStrings,
        dateTimeFormat: PresentationDateTimeFormat,
        nameDisplayOrder: PresentationPersonNameOrder,
        content: ChatTitleContent,
        labelsWithoutGlass: Bool = false,
        leadingIcon: ChatTitleLeadingIcon? = nil,
        transition: ComponentTransition,
        ignoreParentTransitionRequests: Bool = false
    ) -> Bool {
        self.ignoreParentTransitionRequests = ignoreParentTransitionRequests
        let contentData = ContentData(
            context: context,
            theme: theme,
            preferClearGlass: preferClearGlass,
            wallpaper: wallpaper,
            strings: strings,
            dateTimeFormat: dateTimeFormat,
            nameDisplayOrder: nameDisplayOrder,
            content: content,
            labelsWithoutGlass: labelsWithoutGlass,
            leadingIcon: leadingIcon
        )
        let isUpdated = self.contentData != contentData
        self.contentData = contentData
        self.update(transition: transition)
        self.ignoreParentTransitionRequests = false
        
        return isUpdated
    }
    
    public func updateActivities(activities: ChatTitleComponent.Activities?, transition: ComponentTransition) {
        if self.activities != activities {
            self.activities = activities
            self.update(transition: transition)
        }
    }
    
    public func updateNetworkState(networkState: AccountNetworkState, transition: ComponentTransition) {
        if self.networkState != networkState {
            self.networkState = networkState
            self.update(transition: transition)
        }
    }
    
    private func update(transition: ComponentTransition) {
        if !self.ignoreParentTransitionRequests {
            self.requestUpdate?(transition.containedViewLayoutTransition)
        }
    }
    
    public func updateLayout(availableSize: CGSize, transition: ContainedViewLayoutTransition) -> CGSize {
        let transition = ComponentTransition(transition)
        
        if let contentData = self.contentData {
            let displayBackground: Bool = true
            
            let titleSize = self.title.update(
                transition: transition,
                component: AnyComponent(ChatTitleComponent(
                    context: contentData.context,
                    theme: contentData.theme,
                    preferClearGlass: contentData.preferClearGlass,
                    strings: contentData.strings,
                    dateTimeFormat: contentData.dateTimeFormat,
                    nameDisplayOrder: contentData.nameDisplayOrder,
                    displayBackground: displayBackground,
                    content: contentData.content,
                    labelsWithoutGlass: contentData.labelsWithoutGlass,
                    leadingIcon: contentData.leadingIcon,
                    activities: self.activities,
                    networkState: self.networkState,
                    bubblesChevron: self.bubblesAvatarNode != nil,
                    tapped: { [weak self] in
                        guard let self else {
                            return
                        }
                        self.lastTapTime = CACurrentMediaTime()
                        self.tapAction?()
                    },
                    longTapped: { [weak self] in
                        guard let self else {
                            return
                        }
                        self.longTapAction?()
                    }
                )),
                environment: {},
                containerSize: availableSize
            )
            if let titleView = self.title.view {
                if titleView.superview == nil {
                    // The title view names itself (its label is the title); the title text keeps its earlier, unlisted state.
                    titleView.isAccessibilityElement = false
                    self.title.parentState = self.parentTitleState
                    self.parentTitleState._updated = { [weak self] transition, _ in
                        guard let self else {
                            return
                        }
                        self.requestUpdate?(transition.containedViewLayoutTransition)
                    }
                    self.addSubview(titleView)
                }
                (titleView as? ChatTitleComponent.View)?.isGlassPillDetached = self.isGlassPillDetached
                (titleView as? ChatTitleComponent.View)?.bubblesPillHeightChanged = { [weak self] transition in
                    self?.bubblesPillHeightChanged?(transition)
                }
                // Bubbles: the bar centres this view on its row; with an avatar the avatar takes the row's top and the
                // pill hangs below it.
                var titleY: CGFloat = 0.0
                if let avatarNode = self.bubblesAvatarNode {
                    let rowOriginY = floorToScreenPixels((availableSize.height - titleSize.height) / 2.0)
                    let avatarSize = ChatNavigationBarTitleView.bubblesAvatarSize
                    let avatarY: CGFloat = -rowOriginY + ChatNavigationBarTitleView.bubblesAvatarTopGap
                    titleY = avatarY + avatarSize - ChatNavigationBarTitleView.bubblesPillOverlap
                    let avatarFrame = CGRect(origin: CGPoint(x: floorToScreenPixels((titleSize.width - avatarSize) / 2.0), y: avatarY), size: CGSize(width: avatarSize, height: avatarSize))
                    if avatarNode.view.superview === self {
                        transition.containedViewLayoutTransition.updateFrame(node: avatarNode, frame: avatarFrame)
                    } else {
                        // Lent to the flight into the profile, which places it in its own space: this frame there drew
                        // it shifted over the profile's photo, two avatars at once. Laid out once it is back.
                        self.bubblesNeedsAvatarLayout = true
                    }
                    // The avatar over the pill: its copy in the pill's glass content, where the pill would cover it.
                    self.bubblesPlaceAvatarMirror()
                    self.bubblesUpdateOnlineDot(isOnline: (titleView as? ChatTitleComponent.View)?.bubblesIsPeerOnline ?? false, theme: contentData.theme, avatarNode: avatarNode)
                }
                transition.setFrame(view: titleView, frame: CGRect(origin: CGPoint(x: 0.0, y: titleY), size: titleSize))
                // Now that the pill is where this layout puts it: the copy's first frame is already in place.
                self.bubblesSyncAvatarMirror()
                if let avatarNode = self.bubblesAvatarNode {
                    self.bringSubviewToFront(avatarNode.view)
                }
            }
            return titleSize
        } else {
            return availableSize
        }
    }
}


/// Bubbles: Messages' narrow chevron after the name.
private let bubblesTitleChevronImage: UIImage? = {
    let size = CGSize(width: 5.0, height: 13.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 1.3, y: 1.3))
        path.addLine(to: CGPoint(x: 3.7, y: 6.5))
        path.addLine(to: CGPoint(x: 1.3, y: 11.7))
        path.lineWidth = 2.4
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        UIColor.white.setStroke()
        path.stroke()
    }.withRenderingMode(.alwaysTemplate)
}()

/// How far a tap on the chat title may drift (UIKit's own tap tolerance) before it is not a tap.
private let chatTitleTapMovement: CGFloat = 10.0
/// Bubbles: how long a touch holds the header before the status shows, and how long the status stays after it.
private let bubblesStatusHoldDuration: Double = 0.2

/// Lets the header's touch tracking run beside every other recognizer.
private final class BubblesSimultaneousDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = BubblesSimultaneousDelegate()

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}

/// A display link's target that does not keep the title view alive.
private final class BubblesWeakTarget: NSObject {
    private weak var view: ChatNavigationBarTitleView?

    init(_ view: ChatNavigationBarTitleView) {
        self.view = view
    }

    @objc func tick() {
        self.view?.bubblesFollowTick()
    }
}
private let bubblesStatusLingerDuration: Double = 1.2

public final class ChatTitleComponent: Component {
    public struct Activities: Equatable {
        public struct Item: Equatable {
            public let peer: EnginePeer
            public let activity: PeerInputActivity
            
            public init(peer: EnginePeer, activity: PeerInputActivity) {
                self.peer = peer
                self.activity = activity
            }
        }
        
        public let peerId: EnginePeer.Id
        public let items: [Item]
        
        public init(peerId: EnginePeer.Id, items: [Item]) {
            self.peerId = peerId
            self.items = items
        }
    }
    
    public let context: AccountContext
    public let theme: PresentationTheme
    public let preferClearGlass: Bool
    public let strings: PresentationStrings
    public let dateTimeFormat: PresentationDateTimeFormat
    public let nameDisplayOrder: PresentationPersonNameOrder
    public let displayBackground: Bool
    public let content: ChatTitleContent
    /// Bubble mode off: a title that is only a label (how many messages are selected, forward options…) is not a
    /// button, so it stands without the glass a tappable title has.
    public let labelsWithoutGlass: Bool
    /// An icon before the title, as the chat side list's chats show it (the right avatar gives way to its button).
    public let leadingIcon: ChatTitleLeadingIcon?
    public let activities: Activities?
    public let networkState: AccountNetworkState?
    /// Bubbles: Messages' chevron after the name, saying the pill opens the profile.
    public let bubblesChevron: Bool
    public let tapped: () -> Void
    public let longTapped: () -> Void
    
    public init(
        context: AccountContext,
        theme: PresentationTheme,
        preferClearGlass: Bool,
        strings: PresentationStrings,
        dateTimeFormat: PresentationDateTimeFormat,
        nameDisplayOrder: PresentationPersonNameOrder,
        displayBackground: Bool,
        content: ChatTitleContent,
        labelsWithoutGlass: Bool = false,
        leadingIcon: ChatTitleLeadingIcon? = nil,
        activities: Activities?,
        networkState: AccountNetworkState?,
        bubblesChevron: Bool = false,
        tapped: @escaping () -> Void,
        longTapped: @escaping () -> Void
    ) {
        self.context = context
        self.theme = theme
        self.preferClearGlass = preferClearGlass
        self.strings = strings
        self.dateTimeFormat = dateTimeFormat
        self.nameDisplayOrder = nameDisplayOrder
        self.displayBackground = displayBackground
        self.content = content
        self.labelsWithoutGlass = labelsWithoutGlass
        self.leadingIcon = leadingIcon
        self.activities = activities
        self.networkState = networkState
        self.bubblesChevron = bubblesChevron
        self.tapped = tapped
        self.longTapped = longTapped
    }
    
    public static func ==(lhs: ChatTitleComponent, rhs: ChatTitleComponent) -> Bool {
        if lhs.context !== rhs.context {
            return false
        }
        if lhs.theme !== rhs.theme {
            return false
        }
        if lhs.preferClearGlass != rhs.preferClearGlass {
            return false
        }
        if lhs.strings !== rhs.strings {
            return false
        }
        if lhs.dateTimeFormat != rhs.dateTimeFormat {
            return false
        }
        if lhs.nameDisplayOrder != rhs.nameDisplayOrder {
            return false
        }
        if lhs.displayBackground != rhs.displayBackground {
            return false
        }
        if lhs.labelsWithoutGlass != rhs.labelsWithoutGlass {
            return false
        }
        if lhs.content != rhs.content {
            return false
        }
        if lhs.leadingIcon != rhs.leadingIcon {
            return false
        }
        if lhs.activities != rhs.activities {
            return false
        }
        if lhs.networkState != rhs.networkState {
            return false
        }
        if lhs.bubblesChevron != rhs.bubblesChevron {
            return false
        }
        return true
    }
    
    public final class View: UIView, InteractiveTransitionGestureRecognizerTapTarget, UIGestureRecognizerDelegate {
        // A tap on the title may drift this far, and a back swipe that starts on it takes the touch only past it.
        public var interactiveTransitionMinimumMovement: CGFloat {
            return chatTitleTapMovement
        }
        
        private var backgroundView: GlassBackgroundView?

        /// Bubbles: the pill's glass content (drawn over the glass) and the pill's frame in this view, for the header
        /// avatar's part that overlaps the pill.
        /// Where the avatar's copy goes: the pill's content container, also while it is lent to a navigation transition.
        var bubblesPillContent: (view: UIView, frame: CGRect)? {
            guard let backgroundView = self.backgroundView, self.lentExpansionLabels == nil else {
                return nil
            }
            return (self.contentContainer, backgroundView.frame)
        }
        private let contentContainer: UIView
        /// While a navigation transition draws the pill, the pill is hidden and what it shows is lent to the transition
        /// (`lendGlassPillContent`); it is taken back when the pill is attached again.
        var isGlassPillDetached: Bool = false {
            didSet {
                if self.isGlassPillDetached != oldValue {
                    self.backgroundView?.isHidden = self.isGlassPillDetached || self.lentExpansionLabels != nil
                    if !self.isGlassPillDetached {
                        self.reclaimGlassPillContent()
                    }
                }
            }
        }
        /// The wrapper the content container is lent in while the pill is detached.
        private var lentContentWrapper: UIView?

        /// The pill's frame in this view, nil without one.
        public var glassPillFrame: CGRect? {
            guard let backgroundView = self.backgroundView, !backgroundView.frame.isEmpty else {
                return nil
            }
            return backgroundView.frame
        }

        /// What the pill shows (the title, its icons, the status line), live, in a wrapper the transition places and
        /// animates: the content container itself, so an animated emoji status or a typing indicator goes on moving. Only
        /// while the pill is detached; the same wrapper for the whole detachment.
        func lendGlassPillContent() -> UIView? {
            guard self.isGlassPillDetached, let frame = self.glassPillFrame else {
                return nil
            }
            if let current = self.lentContentWrapper {
                return current
            }
            let wrapper = makeChatTitleGlassPillContentWrapper(size: frame.size)
            wrapper.isUserInteractionEnabled = false
            wrapper.addSubview(self.contentContainer)
            self.contentContainer.frame = CGRect(origin: CGPoint(), size: frame.size)
            self.lentContentWrapper = wrapper
            return wrapper
        }

        /// The title's and the status's frames in the content container, the status's text size and the container's own
        /// frame, as the last layout set them: lent labels are not moved by a layout, and go back to these.
        private struct ExpansionLayout {
            var titleFrame: CGRect
            var statusFrame: CGRect
            var statusTextSize: CGSize
            var containerFrame: CGRect
        }
        private var expansionLayout: ExpansionLayout?
        private var lentExpansionLabels: ChatTitleExpansionLabels?

        /// For an expansion (the pill growing into the profile): the title and the status line lent live, each on its own,
        /// with the content container (the emoji status, verified and other icons) riding with the title. The pill's glass
        /// hides while they are lent, since the expansion draws the pill: the bars detach it only once their transition
        /// assigns roles, after the expansion has borrowed. The expansion's end returns them (`reclaimExpansionLabels`);
        /// the pill's re-attachment does not, because the bars' transition ends before the expansion's and the
        /// expansion's end takes its views out.
        public func lendExpansionLabels() -> ChatTitleExpansionLabels? {
            guard self.lentExpansionLabels == nil, self.lentContentWrapper == nil, let component = self.component, let layout = self.expansionLayout, let titleView = self.title.view, titleView.superview === self.contentContainer else {
                return nil
            }
            var status: UIView?
            var statusFrame = CGRect()
            if let subtitleNode = self.subtitleNode, subtitleNode.view.superview === self.contentContainer, layout.statusTextSize.width > 0.0 {
                // The status node has no width of its own (its text is centred on its origin), so it is lent in a wrapper
                // the size of its text.
                let size = layout.statusTextSize
                statusFrame = CGRect(x: layout.statusFrame.minX - size.width * 0.5, y: layout.statusFrame.minY, width: size.width, height: layout.statusFrame.height)
                let wrapper = UIView(frame: statusFrame)
                wrapper.isUserInteractionEnabled = false
                subtitleNode.view.frame = CGRect(x: size.width * 0.5, y: 0.0, width: 0.0, height: layout.statusFrame.height)
                wrapper.addSubview(subtitleNode.view)
                self.contentContainer.addSubview(wrapper)
                status = wrapper
            }
            let statusColor = self.subtitleNode.flatMap { chatTitleActivityColor($0.state) } ?? component.theme.chat.inputPanel.inputControlColor
            let titleTintLayers = (titleView as? AnimatedTextComponent.View)?.textTintLayers ?? []
            let labels = ChatTitleExpansionLabels(title: titleView, titleFrame: layout.titleFrame, titleColor: component.theme.chat.inputPanel.panelControlColor, titleTintLayers: titleTintLayers, status: status, statusFrame: statusFrame, statusColor: statusColor, rest: self.contentContainer, restFrame: self.contentContainer.frame)
            self.lentExpansionLabels = labels
            self.backgroundView?.isHidden = true
            return labels
        }

        public func reclaimExpansionLabels() {
            guard let labels = self.lentExpansionLabels else {
                return
            }
            self.lentExpansionLabels = nil
            labels.title.frame = self.expansionLayout?.titleFrame ?? labels.titleFrame
            self.contentContainer.addSubview(labels.title)
            if let wrapper = labels.status {
                if let subtitleNode = self.subtitleNode {
                    if let layout = self.expansionLayout {
                        subtitleNode.view.frame = layout.statusFrame
                    }
                    self.contentContainer.addSubview(subtitleNode.view)
                }
                wrapper.removeFromSuperview()
            }
            if let backgroundView = self.backgroundView {
                backgroundView.contentView.addSubview(self.contentContainer)
            } else {
                self.addSubview(self.contentContainer)
            }
            self.contentContainer.frame = self.expansionLayout?.containerFrame ?? labels.restFrame
            self.backgroundView?.isHidden = self.isGlassPillDetached
        }

        private func reclaimGlassPillContent() {
            guard self.lentContentWrapper != nil else {
                return
            }
            self.lentContentWrapper = nil
            if let backgroundView = self.backgroundView {
                backgroundView.contentView.addSubview(self.contentContainer)
                self.contentContainer.frame = CGRect(origin: CGPoint(), size: backgroundView.bounds.size)
            } else {
                self.addSubview(self.contentContainer)
            }
        }
        private let title = ComponentView<Empty>()
        private var subtitleNode: ChatTitleActivityNode?
        private var activityMeasureSubtitleNode: ChatTitleActivityNode?
        private var leftIcon: ComponentView<Empty>?
        private enum LeftIconKind {
            case icon
            case emojiStatus
            case avatar
        }
        private var leftIconKind: LeftIconKind = .icon
        private var rightIcon: ComponentView<Empty>?
        private var bubblesChevronView: UIImageView?
        /// Bubbles: whether the private chat's other person is online, as of the last update.
        private(set) var bubblesIsPeerOnline = false
        private var bubblesNickBadgeView: BubblesNickBadgeView?
        /// Bubbles: the pill keeps a person's status ("online", "last seen…") to itself until it is held, as the tab bar does
        /// its titles; a setting shows it always.
        private var bubblesCanHoldForStatus = false
        private var bubblesIsHeld = false
        private var bubblesHoldEndTimer: Foundation.Timer?
        /// Bubbles: the pill's height under the avatar (taller with the status line, taller still while held), and who
        /// to tell when it changes: the chat's top panels hang from the pill and move with it.
        private(set) var bubblesPillHeight: CGFloat?
        var bubblesPillHeightChanged: ((ComponentTransition) -> Void)?
        private var credibilityIcon: ComponentView<Empty>?
        private var verifiedIcon: ComponentView<Empty>?
        private var statusIcon: ComponentView<Empty>?
        
        private var presenceManager: PeerPresenceStatusManager?
        
        private var component: ChatTitleComponent?
        private weak var state: EmptyComponentState?
        
        /// An agent bot's chat shows the agent's model under the title, and follows it when it changes.
        private var isObservingAgentSettings = false
        private var agentModelName: String?
        private let agentSettingsDisposable = MetaDisposable()
        
        override init(frame: CGRect) {
            self.contentContainer = UIView()
            self.contentContainer.clipsToBounds = true
            
            super.init(frame: frame)
            
            self.presenceManager = PeerPresenceStatusManager(update: { [weak self] in
                guard let self else {
                    return
                }
                self.state?.updated(transition: .spring(duration: 0.4))
            })
            
            let recognizer = TapLongTapOrDoubleTapGestureRecognizer(target: self, action: #selector(self.onTapGesture(_:)))
            recognizer.tapActionAtPoint = { _ in
                return .waitForSingleTap
            }
            // The title is not in a scrolling list: a tap may drift as far as UIKit's own (`chatTitleTapMovement`). With the
            // recognizer's 2pt, and the back swipe taking a touch after 2pt to the right, a finger that moved 3pt lost the
            // tap, and the profile opened only some of the time.
            recognizer.maximumTapMovement = chatTitleTapMovement
            self.contentContainer.addGestureRecognizer(recognizer)
            
            let holdRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.bubblesHoldGesture(_:)))
            holdRecognizer.minimumPressDuration = bubblesStatusHoldDuration
            holdRecognizer.cancelsTouchesInView = false
            holdRecognizer.delegate = self
            self.addGestureRecognizer(holdRecognizer)
            
            NotificationCenter.default.addObserver(self, selector: #selector(self.bubblesSettingsChanged), name: BubblesTabSettings.didChangeNotification, object: nil)
        }
        
        public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            return otherGestureRecognizer is TapLongTapOrDoubleTapGestureRecognizer
        }
        
        @objc private func bubblesSettingsChanged() {
            if self.component?.bubblesChevron == true {
                self.state?.updated(transition: .immediate)
            }
        }
        
        @objc func bubblesHoldGesture(_ recognizer: UILongPressGestureRecognizer) {
            switch recognizer.state {
            case .began:
                guard self.bubblesCanHoldForStatus else {
                    return
                }
                self.bubblesHoldEndTimer?.invalidate()
                self.bubblesHoldEndTimer = nil
                if !self.bubblesIsHeld {
                    self.bubblesIsHeld = true
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    self.state?.updated(transition: .spring(duration: 0.4))
                }
            case .ended, .cancelled, .failed:
                guard self.bubblesIsHeld, self.bubblesHoldEndTimer == nil else {
                    return
                }
                // The finger covered the status: it stays a moment to be read.
                self.bubblesHoldEndTimer = Foundation.Timer.scheduledTimer(withTimeInterval: bubblesStatusLingerDuration, repeats: false, block: { [weak self] _ in
                    guard let self else {
                        return
                    }
                    self.bubblesHoldEndTimer = nil
                    self.bubblesIsHeld = false
                    self.state?.updated(transition: .spring(duration: 0.4))
                })
            default:
                break
            }
        }
        
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        deinit {
            self.agentSettingsDisposable.dispose()
            self.bubblesHoldEndTimer?.invalidate()
        }
        
        private func observeAgentSettings(context: AccountContext) {
            // While the agent API is parked (`agentApiIsAvailable` false) the title keeps a bot's usual status, not a
            // model name cached before.
            if self.isObservingAgentSettings || !agentApiIsAvailable {
                return
            }
            self.isObservingAgentSettings = true
            self.agentSettingsDisposable.set((context.engine.agent.cachedSettings()
            |> map { settings -> String? in
                return settings?.modelName ?? settings?.model
            }
            |> distinctUntilChanged
            |> deliverOnMainQueue).startStrict(next: { [weak self] modelName in
                guard let self, self.agentModelName != modelName else {
                    return
                }
                self.agentModelName = modelName
                self.state?.updated(transition: .spring(duration: 0.4))
            }))
        }
        
        @objc private func onTapGesture(_ recognizer: TapLongTapOrDoubleTapGestureRecognizer) {
            if let (gesture, location) = recognizer.lastRecognizedGestureAndLocation {
                switch gesture {
                case .tap:
                    if let nickBadgeView = self.bubblesNickBadgeView, nickBadgeView.takesTouch(at: location, in: self.contentContainer) {
                        nickBadgeView.showInfo()
                    } else {
                        self.component?.tapped()
                    }
                case .longTap:
                    // Held, the pill shows the status; search has its own button.
                    if !self.bubblesCanHoldForStatus {
                        self.component?.longTapped()
                    }
                default:
                    break
                }
            }
        }
        
        func update(component: ChatTitleComponent, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
            let statusIconsSpacing: CGFloat = 4.0
            var leftTitleIconSpacing: CGFloat = 3.0
            let rightTitleIconSpacing: CGFloat = 3.0
            let containerSideInset: CGFloat = component.bubblesChevron ? 12.0 : 14.0
            // Typing too: the person is online whatever the subtitle says.
            self.bubblesIsPeerOnline = false
            if case let .peer(peerView, _, _, _, _, _, _, _, _) = component.content, let user = peerView.peer as? TelegramUser, user.id != component.context.account.peerId, user.botInfo == nil, let presence = peerView.peerPresences[user.id] as? TelegramUserPresence {
                if case .online = relativeUserPresenceStatus(EnginePeer.Presence(presence), relativeTo: Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)) {
                    self.bubblesIsPeerOnline = true
                }
            }
            
            let isUpdate = self.component != nil
            self.component = component
            self.state = state
            
            var titleSegments: [AnimatedTextComponent.Item] = []
            var titleLeftIcon: TitleIconComponent.Kind?
            var leadingEmojiStatus: EmojiStatusComponent.Content?
            var leadingAvatar: (peer: EnginePeer, imageOverride: AvatarNodeImageOverride?)?
            var titleRightIcon: TitleIconComponent.Kind?
            var animatesBadgeWithNewsSpring = false
            var titleCredibilityIcon: ChatTitleCredibilityIcon = .none
            var titleVerifiedIcon: ChatTitleCredibilityIcon = .none
            var titleStatusIcon: ChatTitleCredibilityIcon = .none
            var hidesGlass = false
            var isEnabled = true
            switch component.content {
            case let .peer(peerView, customTitle, _, _, isScheduledMessages, isMuted, _, hidePeerStatus, isEnabledValue):
                if peerView.peerId.isReplies {
                    titleSegments = [AnimatedTextComponent.Item(
                        id: AnyHashable(0),
                        isUnbreakable: true,
                        content: .text(component.strings.DialogList_Replies)
                    )]
                    isEnabled = false
                } else if isScheduledMessages {
                    if peerView.peerId == component.context.account.peerId {
                        titleSegments = [AnimatedTextComponent.Item(
                            id: AnyHashable(0),
                            isUnbreakable: true,
                            content: .text(component.strings.ScheduledMessages_RemindersTitle)
                        )]
                    } else {
                        titleSegments = [AnimatedTextComponent.Item(
                            id: AnyHashable(0),
                            isUnbreakable: true,
                            content: .text(component.strings.ScheduledMessages_Title)
                        )]
                    }
                    isEnabled = false
                } else {
                    if let peer = peerView.peer {
                        if let customTitle {
                            titleSegments = [AnimatedTextComponent.Item(
                                id: AnyHashable(0),
                                isUnbreakable: true,
                                content: .text(customTitle)
                            )]
                        } else if peerView.peerId == component.context.account.peerId {
                            if peerView.isSavedMessages {
                                titleSegments = [AnimatedTextComponent.Item(
                                    id: AnyHashable(0),
                                    isUnbreakable: true,
                                    content: .text(component.strings.Conversation_MyNotes)
                                )]
                            } else {
                                titleSegments = [AnimatedTextComponent.Item(
                                    id: AnyHashable(0),
                                    isUnbreakable: true,
                                    content: .text(component.strings.Conversation_SavedMessages)
                                )]
                            }
                        } else if peerView.peerId.isAnonymousSavedMessages {
                            titleSegments = [AnimatedTextComponent.Item(
                                id: AnyHashable(0),
                                isUnbreakable: true,
                                content: .text(component.strings.ChatList_AuthorHidden)
                            )]
                        } else {
                            if !peerView.isContact, let user = peer as? TelegramUser, !user.flags.contains(.isSupport), user.botInfo == nil, let phone = user.phone, !phone.isEmpty {
                                titleSegments = [AnimatedTextComponent.Item(
                                    id: AnyHashable(0),
                                    isUnbreakable: true,
                                    content: .text(formatPhoneNumber(context: component.context, number: phone))
                                )]
                            } else {
                                titleSegments = [AnimatedTextComponent.Item(
                                    id: AnyHashable(0),
                                    isUnbreakable: true,
                                    content: .text(EnginePeer(peer).displayTitle(strings: component.strings, displayOrder: component.nameDisplayOrder))
                                )]
                            }
                        }
                        // A topic's title (its own, with the peer's status hidden) is not the peer's name: its marks don't apply.
                        let isTopicTitle = customTitle != nil && hidePeerStatus
                        if peer.id != component.context.account.peerId, !isTopicTitle {
                            let premiumConfiguration = PremiumConfiguration.with(appConfiguration: component.context.currentAppConfiguration.with({ $0 }))
                            if let cachedData = peerView.cachedData as? CachedUserData, let peerStatusSettings = cachedData.peerStatusSettings, peerStatusSettings.contains(.spam) {
                                titleCredibilityIcon = .spam
                            } else if peer.isFake {
                                titleCredibilityIcon = .fake
                            } else if peer.isScam {
                                titleCredibilityIcon = .scam
                            } else if !hidePeerStatus, let emojiStatus = peer.emojiStatus {
                                titleStatusIcon = .emojiStatus(emojiStatus)
                            } else if peer.isPremium && !premiumConfiguration.isPremiumDisabled {
                                titleCredibilityIcon = .premium
                            }
                            
                            if peer.isVerified {
                                titleCredibilityIcon = .verified
                            }
                            if let verificationIconFileId = peer.verificationIconFileId {
                                titleVerifiedIcon = .emojiStatus(PeerEmojiStatus(content: .emoji(fileId: verificationIconFileId), expirationDate: nil))
                            }
                        }
                    }
                    if peerView.peerId.namespace == Namespaces.Peer.SecretChat {
                        titleLeftIcon = .lock
                    } else if case .savedMessages = component.leadingIcon, customTitle == nil, peerView.peerId == component.context.account.peerId, !peerView.isSavedMessages {
                        titleLeftIcon = .savedMessages
                        leftTitleIconSpacing = 6.0
                    } else if case let .emojiStatus(content) = component.leadingIcon {
                        leadingEmojiStatus = content
                        // General's "#" has room of its own inside its image.
                        if case .image = content {
                            leftTitleIconSpacing = 2.0
                        } else {
                            leftTitleIconSpacing = 6.0
                        }
                    } else if case let .peer(peer, imageOverride) = component.leadingIcon {
                        leadingAvatar = (peer, imageOverride)
                        leftTitleIconSpacing = 6.0
                    }
                    if let isMuted {
                        if isMuted {
                            titleRightIcon = .mute
                        }
                    } else {
                        if let notificationSettings = peerView.notificationSettings {
                            var isMutedNow = false
                            if case let .muted(until) = notificationSettings.muteState, until >= Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970) {
                                isMutedNow = true
                            }
                            var isBroadcast = false
                            var participation: NewsChannelParticipation = .left
                            if let channel = peerView.peer as? TelegramChannel {
                                if case .broadcast = channel.info {
                                    isBroadcast = true
                                }
                                switch channel.participationStatus {
                                case .member:
                                    participation = .member
                                case .left:
                                    participation = .left
                                case .kicked:
                                    participation = .kicked
                                }
                            }
                            let featureEnabled = isNewsFeedEnabled(appConfiguration: component.context.currentAppConfiguration.with { $0 }, isPremium: component.context.isPremium)
                            if newsChatTitleShowsMuteIcon(isBroadcast: isBroadcast, participation: participation, isMuted: isMutedNow, isVerified: titleCredibilityIcon == .verified, featureEnabled: featureEnabled) {
                                titleRightIcon = .mute
                            }
                            animatesBadgeWithNewsSpring = isBroadcast && featureEnabled
                        }
                    }
                    if peerView.peerId.isVerificationCodes {
                        isEnabled = false
                    } else {
                        isEnabled = isEnabledValue
                    }
                }
            case let .replyThread(type, count):
                if count > 0 {
                    var commentsPart: String
                    switch type {
                    case .comments:
                        commentsPart = component.strings.Conversation_TitleComments(Int32(count))
                    case .replies:
                        commentsPart = component.strings.Conversation_TitleReplies(Int32(count))
                    }
                    
                    if commentsPart.contains("[") && commentsPart.contains("]") {
                        if let startIndex = commentsPart.firstIndex(of: "["), let endIndex = commentsPart.firstIndex(of: "]") {
                            commentsPart.removeSubrange(startIndex ... endIndex)
                        }
                    } else {
                        commentsPart = commentsPart.trimmingCharacters(in: CharacterSet(charactersIn: "0123456789-,."))
                    }
                    
                    let rawTextAndRanges: PresentationStrings.FormattedString
                    switch type {
                    case .comments:
                        rawTextAndRanges = component.strings.Conversation_TitleCommentsFormat("\(count)", commentsPart)
                    case .replies:
                        rawTextAndRanges = component.strings.Conversation_TitleRepliesFormat("\(count)", commentsPart)
                    }
                    
                    let rawText = rawTextAndRanges.string
                    
                    var textIndex = 0
                    var latestIndex = 0
                    for indexAndRange in rawTextAndRanges.ranges {
                        let index = indexAndRange.index
                        let range = indexAndRange.range
                        
                        var lowerSegmentIndex = range.lowerBound
                        if index != 0 {
                            lowerSegmentIndex = min(lowerSegmentIndex, latestIndex)
                        } else {
                            if latestIndex < range.lowerBound {
                                let part = String(rawText[rawText.index(rawText.startIndex, offsetBy: latestIndex) ..< rawText.index(rawText.startIndex, offsetBy: range.lowerBound)])
                                
                                titleSegments.append(AnimatedTextComponent.Item(
                                    id: AnyHashable(textIndex),
                                    isUnbreakable: true,
                                    content: .text(part)
                                ))
                                textIndex += 1
                            }
                        }
                        latestIndex = range.upperBound
                        
                        let part = String(rawText[rawText.index(rawText.startIndex, offsetBy: lowerSegmentIndex) ..< rawText.index(rawText.startIndex, offsetBy: min(rawText.count, range.upperBound))])
                        if index == 0 {
                            titleSegments.append(AnimatedTextComponent.Item(
                                id: AnyHashable(textIndex),
                                isUnbreakable: false,
                                content: .text(part)
                            ))
                            textIndex += 1
                        } else {
                            titleSegments.append(AnimatedTextComponent.Item(
                                id: AnyHashable(textIndex),
                                isUnbreakable: true,
                                content: .text(part)
                            ))
                            textIndex += 1
                        }
                    }
                    if latestIndex < rawText.count {
                        let part = String(rawText[rawText.index(rawText.startIndex, offsetBy: latestIndex)...])
                        titleSegments.append(AnimatedTextComponent.Item(
                            id: AnyHashable(textIndex),
                            isUnbreakable: true,
                            content: .text(part)
                        ))
                        textIndex += 1
                    }
                } else {
                    switch type {
                    case .comments:
                        titleSegments = [AnimatedTextComponent.Item(
                            id: AnyHashable(0),
                            isUnbreakable: true,
                            content: .text(component.strings.Conversation_TitleCommentsEmpty)
                        )]
                    case .replies:
                        titleSegments = [AnimatedTextComponent.Item(
                            id: AnyHashable(0),
                            isUnbreakable: true,
                            content: .text(component.strings.Conversation_TitleRepliesEmpty)
                        )]
                    }
                }
                
                isEnabled = false
            case let .custom(textItems, _, enabled):
                titleSegments = textItems.map { item -> AnimatedTextComponent.Item in
                    let mappedContent: AnimatedTextComponent.Item.Content
                    switch item.content {
                    case let .number(value, minDigits):
                        mappedContent = .number(value, minDigits: minDigits)
                    case let .text(text):
                        mappedContent = .text(text)
                    }
                    return AnimatedTextComponent.Item(
                        id: item.id,
                        isUnbreakable: item.isUnbreakable,
                        content: mappedContent
                    )
                }
                isEnabled = enabled
                hidesGlass = component.labelsWithoutGlass && !enabled
            }
            
            var accessibilityText = ""
            for segment in titleSegments {
                switch segment.content {
                case let .number(value, _):
                    accessibilityText.append("\(value)")
                case let .text(string):
                    accessibilityText.append(string)
                case .icon:
                    break
                }
            }
            self.accessibilityLabel = accessibilityText
            
            var inputActivitiesAllowed = true
            switch component.content {
            case let .peer(peerView, _, _, _, isScheduledMessages, _, _, _, _):
                if let peer = peerView.peer {
                    if peer.id == component.context.account.peerId || isScheduledMessages || peer.id.isRepliesOrVerificationCodes {
                        inputActivitiesAllowed = false
                    }
                }
            case .replyThread:
                inputActivitiesAllowed = true
            default:
                inputActivitiesAllowed = false
            }
            
            let subtitleFont = Font.regular(12.0)
            var state: ChatTitleActivityNodeState = .none
            switch component.networkState {
            case .waitingForNetwork, .connecting, .updating:
                var infoText: String
                switch component.networkState {
                case .waitingForNetwork:
                    infoText = component.strings.ChatState_WaitingForNetwork
                case .connecting:
                    infoText = component.strings.ChatState_Connecting
                case .updating:
                    infoText = component.strings.ChatState_Updating
                case .online, .none:
                    infoText = ""
                }
                state = .info(NSAttributedString(string: infoText, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor), .generic)
            case .online, .none:
                if let inputActivities = component.activities, !inputActivities.items.isEmpty, inputActivitiesAllowed {
                    var stringValue = ""
                    var mergedActivity = inputActivities.items[0].activity
                    for item in inputActivities.items {
                        if item.activity != mergedActivity {
                            mergedActivity = .typingText
                            break
                        }
                    }
                    if inputActivities.peerId.namespace == Namespaces.Peer.CloudUser || inputActivities.peerId.namespace == Namespaces.Peer.SecretChat {
                        switch mergedActivity {
                        case .typingText:
                            stringValue = component.strings.Conversation_typing
                        case .uploadingFile:
                            stringValue = component.strings.Activity_UploadingDocument
                        case .recordingVoice:
                            stringValue = component.strings.Activity_RecordingAudio
                        case .uploadingPhoto:
                            stringValue = component.strings.Activity_UploadingPhoto
                        case .uploadingVideo:
                            stringValue = component.strings.Activity_UploadingVideo
                        case .playingGame:
                            stringValue = component.strings.Activity_PlayingGame
                        case .recordingInstantVideo:
                            stringValue = component.strings.Activity_RecordingVideoMessage
                        case .uploadingInstantVideo:
                            stringValue = component.strings.Activity_UploadingVideoMessage
                        case .choosingSticker:
                            stringValue = component.strings.Activity_ChoosingSticker
                        case let .seeingEmojiInteraction(emoticon):
                            stringValue = component.strings.Activity_EnjoyingAnimations(emoticon).string
                        case .speakingInGroupCall, .interactingWithEmoji:
                            stringValue = ""
                        }
                    } else {
                        if inputActivities.items.count > 1 {
                            let peerTitle = inputActivities.items[0].peer.compactDisplayTitle
                            if inputActivities.items.count == 2 {
                                let secondPeerTitle = inputActivities.items[1].peer.compactDisplayTitle
                                stringValue = component.strings.Chat_MultipleTypingPair(peerTitle, secondPeerTitle).string
                            } else {
                                stringValue = component.strings.Chat_MultipleTypingMore(peerTitle, String(inputActivities.items.count - 1)).string
                            }
                        } else if let item = inputActivities.items.first {
                            stringValue = item.peer.compactDisplayTitle
                        }
                    }
                    let color = component.theme.rootController.navigationBar.accentTextColor
                    let string = NSAttributedString(string: stringValue, font: subtitleFont, textColor: color)
                    switch mergedActivity {
                    case .typingText:
                        state = .typingText(string, color)
                    case .recordingVoice:
                        state = .recordingVoice(string, color)
                    case .recordingInstantVideo:
                        state = .recordingVideo(string, color)
                    case .uploadingFile, .uploadingInstantVideo, .uploadingPhoto, .uploadingVideo:
                        state = .uploading(string, color)
                    case .playingGame:
                        state = .playingGame(string, color)
                    case .speakingInGroupCall, .interactingWithEmoji:
                        state = .typingText(string, color)
                    case .choosingSticker:
                        state = .choosingSticker(string, color)
                    case .seeingEmojiInteraction:
                        state = .choosingSticker(string, color)
                    }
                } else {
                    switch component.content {
                    case let .peer(peerView, customTitle, customSubtitle, onlineMemberCount, isScheduledMessages, _, customMessageCount, _, _):
                        if let customSubtitle {
                            let string = NSAttributedString(string: customSubtitle, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                            state = .info(string, .generic)
                        } else if let customMessageCount = customMessageCount, customMessageCount != 0 {
                            let string = NSAttributedString(string: component.strings.Conversation_Messages(Int32(customMessageCount)), font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                            state = .info(string, .generic)
                        } else if let peer = peerView.peer {
                            let servicePeer = isServicePeer(peer)
                            if peer.id == component.context.account.peerId || isScheduledMessages || peer.id.isRepliesOrVerificationCodes {
                                let string = NSAttributedString(string: "", font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                state = .info(string, .generic)
                            } else if let user = peer as? TelegramUser {
                                if user.isDeleted {
                                    state = .none
                                } else if servicePeer {
                                    let string = NSAttributedString(string: "", font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                } else if user.flags.contains(.isSupport) {
                                    let statusText = component.strings.Bot_GenericSupportStatus
                                    let string = NSAttributedString(string: statusText, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                } else if let _ = user.botInfo, isAgentBotPeer(appConfiguration: component.context.currentAppConfiguration.with({ $0 }), peerId: user.id) {
                                    self.observeAgentSettings(context: component.context)
                                    // Until the agent's settings are known, a bot's usual status.
                                    let statusText = self.agentModelName ?? component.strings.Bot_GenericBotStatus
                                    let string = NSAttributedString(string: statusText, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                } else if let _ = user.botInfo {
                                    let statusText: String
                                    if let subscriberCount = user.subscriberCount {
                                        statusText = component.strings.Conversation_StatusBotSubscribers(subscriberCount)
                                    } else {
                                        statusText = component.strings.Bot_GenericBotStatus
                                    }
                                    
                                    let string = NSAttributedString(string: statusText, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                } else if let peer = peerView.peer {
                                    let timestamp = CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970
                                    let userPresence: TelegramUserPresence
                                    if let presence = peerView.peerPresences[peer.id] as? TelegramUserPresence {
                                        userPresence = presence
                                        self.presenceManager?.reset(presence: EnginePeer.Presence(presence))
                                    } else {
                                        userPresence = TelegramUserPresence(status: .none, lastActivity: 0)
                                    }
                                    let (string, activity) = stringAndActivityForUserPresence(strings: component.strings, dateTimeFormat: component.dateTimeFormat, presence: EnginePeer.Presence(userPresence), relativeTo: Int32(timestamp))
                                    let attributedString = NSAttributedString(string: string, font: subtitleFont, textColor: activity ? component.theme.rootController.navigationBar.accentTextColor : component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(attributedString, activity ? .online : .lastSeenTime)
                                } else {
                                    let string = NSAttributedString(string: "", font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                }
                            } else if let group = peer as? TelegramGroup {
                                var onlineCount = 0
                                if let cachedGroupData = peerView.cachedData as? CachedGroupData, let participants = cachedGroupData.participants {
                                    let timestamp = CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970
                                    for participant in participants.participants {
                                        if let presence = peerView.peerPresences[participant.peerId] as? TelegramUserPresence {
                                            let relativeStatus = relativeUserPresenceStatus(EnginePeer.Presence(presence), relativeTo: Int32(timestamp))
                                            switch relativeStatus {
                                            case .online:
                                                onlineCount += 1
                                            default:
                                                break
                                            }
                                        }
                                    }
                                }
                                if onlineCount > 1 {
                                    let string = NSMutableAttributedString()
                                    
                                    string.append(NSAttributedString(string: "\(component.strings.Conversation_StatusMembers(Int32(group.participantCount))), ", font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor))
                                    string.append(NSAttributedString(string: component.strings.Conversation_StatusOnline(Int32(onlineCount)), font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor))
                                    state = .info(string, .generic)
                                } else {
                                    let string = NSAttributedString(string: component.strings.Conversation_StatusMembers(Int32(group.participantCount)), font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                }
                            } else if let channel = peer as? TelegramChannel {
                                if channel.isForumOrMonoForum, customTitle != nil {
                                    let string = NSAttributedString(string: EnginePeer(peer).displayTitle(strings: component.strings, displayOrder: component.nameDisplayOrder), font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                    state = .info(string, .generic)
                                } else if let cachedChannelData = peerView.cachedData as? CachedChannelData, let memberCount = onlineMemberCount.total ?? cachedChannelData.participantsSummary.memberCount {
                                    if memberCount == 0 {
                                        let string: NSAttributedString
                                        if case .group = channel.info {
                                            string = NSAttributedString(string: component.strings.Group_Status, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                        } else {
                                            string = NSAttributedString(string: component.strings.Channel_Status, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                        }
                                        state = .info(string, .generic)
                                    } else {
                                        if case .group = channel.info, let onlineMemberCount = onlineMemberCount.recent, onlineMemberCount > 1 {
                                            let string = NSMutableAttributedString()
                                            
                                            string.append(NSAttributedString(string: "\(component.strings.Conversation_StatusMembers(Int32(memberCount))), ", font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor))
                                            string.append(NSAttributedString(string: component.strings.Conversation_StatusOnline(Int32(onlineMemberCount)), font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor))
                                            state = .info(string, .generic)
                                        } else {
                                            let membersString: String
                                            if case .group = channel.info {
                                                membersString = component.strings.Conversation_StatusMembers(memberCount)
                                            } else {
                                                membersString = component.strings.Conversation_StatusSubscribers(memberCount)
                                            }
                                            let string = NSAttributedString(string: membersString, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                            state = .info(string, .generic)
                                        }
                                    }
                                } else {
                                    switch channel.info {
                                    case .group:
                                        let string = NSAttributedString(string: component.strings.Group_Status, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                        state = .info(string, .generic)
                                    case .broadcast:
                                        let string = NSAttributedString(string: component.strings.Channel_Status, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                                        state = .info(string, .generic)
                                    }
                                }
                            }
                        }
                    case let .custom(_, subtitle?, _):
                        let string = NSAttributedString(string: subtitle, font: subtitleFont, textColor: component.theme.chat.inputPanel.inputControlColor)
                        state = .info(string, .generic)
                    default:
                        break
                    }
                    
                    self.accessibilityValue = state.string
                }
            }
            
            var rightIconSize: CGSize?
            if let titleRightIcon {
                let rightIcon: ComponentView<Empty>
                var rightIconTransition = transition
                if let current = self.rightIcon {
                    rightIcon = current
                } else {
                    rightIconTransition = rightIconTransition.withAnimation(.none)
                    rightIcon = ComponentView()
                    self.rightIcon = rightIcon
                }
                rightIconSize = rightIcon.update(
                    transition: rightIconTransition,
                    component: AnyComponent(TitleIconComponent(
                        kind: titleRightIcon,
                        color: component.theme.chat.inputPanel.inputControlColor
                    )),
                    environment: {},
                    containerSize: CGSize(width: 100.0, height: 100.0)
                )
            } else if let rightIcon = self.rightIcon {
                self.rightIcon = nil
                if let rightIconView = rightIcon.view {
                    if animatesBadgeWithNewsSpring && isUpdate {
                        // `Motion.content`: the badge shrinks to half and fades.
                        let spring = NewsSpring.titleBadge
                        rightIconView.layer.add(spring.makeAnimation(keyPath: "transform.scale", from: 1.0 as NSNumber, to: 0.5 as NSNumber), forKey: "newsBadgeScale")
                        rightIconView.layer.add(spring.makeAnimation(keyPath: "opacity", from: 1.0 as NSNumber, to: 0.0 as NSNumber), forKey: "newsBadgeOpacity")
                        rightIconView.layer.transform = CATransform3DMakeScale(0.5, 0.5, 1.0)
                        rightIconView.alpha = 0.0
                        DispatchQueue.main.asyncAfter(deadline: .now() + spring.settlingDuration, execute: { [weak rightIconView] in
                            rightIconView?.removeFromSuperview()
                        })
                    } else {
                        transition.setScale(view: rightIconView, scale: 0.001)
                        transition.setAlpha(view: rightIconView, alpha: 0.0, completion: { [weak rightIconView] _ in
                            rightIconView?.removeFromSuperview()
                        })
                    }
                }
            }
            
            var leftIconSize: CGSize?
            let leftIconKind: LeftIconKind = leadingEmojiStatus != nil ? .emojiStatus : (leadingAvatar != nil ? .avatar : .icon)
            if let leftIcon = self.leftIcon, self.leftIconKind != leftIconKind {
                // A different kind of view: the old one goes, a new one comes.
                self.leftIcon = nil
                leftIcon.view?.removeFromSuperview()
            }
            self.leftIconKind = leftIconKind
            if titleLeftIcon != nil || leadingEmojiStatus != nil || leadingAvatar != nil {
                let leftIcon: ComponentView<Empty>
                var leftIconTransition = transition
                if let current = self.leftIcon {
                    leftIcon = current
                } else {
                    leftIconTransition = leftIconTransition.withAnimation(.none)
                    leftIcon = ComponentView()
                    self.leftIcon = leftIcon
                }
                let leftIconComponent: AnyComponent<Empty>
                let leftIconContainerSize: CGSize
                if let leadingEmojiStatus {
                    leftIconComponent = AnyComponent(EmojiStatusComponent(
                        context: component.context,
                        animationCache: component.context.animationCache,
                        animationRenderer: component.context.animationRenderer,
                        content: leadingEmojiStatus,
                        isVisibleForAnimations: true,
                        action: nil
                    ))
                    // An image (General's "#") takes its own size, so the spacing to the title is the image's.
                    if case let .image(image, _) = leadingEmojiStatus, let image {
                        leftIconContainerSize = image.size
                    } else {
                        leftIconContainerSize = TitleIconComponent.savedMessagesSize
                    }
                } else if let leadingAvatar {
                    leftIconComponent = AnyComponent(TitleAvatarComponent(
                        context: component.context,
                        theme: component.theme,
                        peer: leadingAvatar.peer,
                        imageOverride: leadingAvatar.imageOverride
                    ))
                    leftIconContainerSize = TitleIconComponent.savedMessagesSize
                } else {
                    leftIconComponent = AnyComponent(TitleIconComponent(
                        kind: titleLeftIcon ?? .lock,
                        color: component.theme.chat.inputPanel.panelControlColor
                    ))
                    leftIconContainerSize = CGSize(width: 100.0, height: 100.0)
                }
                leftIconSize = leftIcon.update(
                    transition: leftIconTransition,
                    component: leftIconComponent,
                    environment: {},
                    containerSize: leftIconContainerSize
                )
            } else if let leftIcon = self.leftIcon {
                self.leftIcon = nil
                if let leftIconView = leftIcon.view {
                    transition.setScale(view: leftIconView, scale: 0.001)
                    transition.setAlpha(view: leftIconView, alpha: 0.0, completion: { [weak leftIconView] _ in
                        leftIconView?.removeFromSuperview()
                    })
                }
            }
            
            let mapTitleIcon: (ChatTitleCredibilityIcon) -> EmojiStatusComponent.Content? = { value in
                switch value {
                case .none:
                    return nil
                case .premium:
                    return .premium(color: component.theme.list.itemAccentColor)
                case .verified:
                    return .verified(fillColor: component.theme.list.itemCheckColors.fillColor, foregroundColor: component.theme.list.itemCheckColors.foregroundColor, sizeType: .large)
                case .fake:
                    return .text(color: component.theme.chat.message.incoming.scamColor, string: component.strings.Message_FakeAccount.uppercased())
                case .scam:
                    return .text(color: component.theme.chat.message.incoming.scamColor, string: component.strings.Message_ScamAccount.uppercased())
                case .spam:
                    return .text(color: component.theme.chat.message.incoming.scamColor, string: component.strings.Chat_SpamBadge.uppercased())
                case let .emojiStatus(emojiStatus):
                    return .animation(content: .customEmoji(fileId: emojiStatus.fileId), size: CGSize(width: 32.0, height: 32.0), placeholderColor: component.theme.list.mediaPlaceholderColor, themeColor: component.theme.list.itemAccentColor, loopMode: .count(2))
                }
            }
            
            var credibilityIconSize: CGSize?
            if let titleCredibilityIcon = mapTitleIcon(titleCredibilityIcon) {
                let credibilityIcon: ComponentView<Empty>
                if let current = self.credibilityIcon {
                    credibilityIcon = current
                } else {
                    credibilityIcon = ComponentView()
                    self.credibilityIcon = credibilityIcon
                }
                credibilityIconSize = credibilityIcon.update(
                    transition: .immediate,
                    component: AnyComponent(EmojiStatusComponent(
                        context: component.context,
                        animationCache: component.context.animationCache,
                        animationRenderer: component.context.animationRenderer,
                        content: titleCredibilityIcon,
                        isVisibleForAnimations: true,
                        action: nil
                    )),
                    environment: {},
                    containerSize: CGSize(width: 20.0, height: 20.0)
                )
            } else if let credibilityIcon = self.credibilityIcon {
                self.credibilityIcon = nil
                if let credibilityIconView = credibilityIcon.view {
                    transition.setScale(view: credibilityIconView, scale: 0.001)
                    transition.setAlpha(view: credibilityIconView, alpha: 0.0, completion: { [weak credibilityIconView] _ in
                        credibilityIconView?.removeFromSuperview()
                    })
                }
            }
            
            var statusIconSize: CGSize?
            if let titleStatusIcon = mapTitleIcon(titleStatusIcon) {
                let statusIcon: ComponentView<Empty>
                if let current = self.statusIcon {
                    statusIcon = current
                } else {
                    statusIcon = ComponentView()
                    self.statusIcon = statusIcon
                }
                statusIconSize = statusIcon.update(
                    transition: .immediate,
                    component: AnyComponent(EmojiStatusComponent(
                        context: component.context,
                        animationCache: component.context.animationCache,
                        animationRenderer: component.context.animationRenderer,
                        content: titleStatusIcon,
                        isVisibleForAnimations: true,
                        action: nil
                    )),
                    environment: {},
                    containerSize: CGSize(width: 20.0, height: 20.0)
                )
            } else if let statusIcon = self.statusIcon {
                self.statusIcon = nil
                if let statusIconView = statusIcon.view {
                    transition.setScale(view: statusIconView, scale: 0.001)
                    transition.setAlpha(view: statusIconView, alpha: 0.0, completion: { [weak statusIconView] _ in
                        statusIconView?.removeFromSuperview()
                    })
                }
            }
            
            var verifiedIconSize: CGSize?
            if let titleVerifiedIcon = mapTitleIcon(titleVerifiedIcon) {
                let verifiedIcon: ComponentView<Empty>
                if let current = self.verifiedIcon {
                    verifiedIcon = current
                } else {
                    verifiedIcon = ComponentView()
                    self.verifiedIcon = verifiedIcon
                }
                verifiedIconSize = verifiedIcon.update(
                    transition: .immediate,
                    component: AnyComponent(EmojiStatusComponent(
                        context: component.context,
                        animationCache: component.context.animationCache,
                        animationRenderer: component.context.animationRenderer,
                        content: titleVerifiedIcon,
                        isVisibleForAnimations: true,
                        action: nil
                    )),
                    environment: {},
                    containerSize: CGSize(width: 20.0, height: 20.0)
                )
            } else if let verifiedIcon = self.verifiedIcon {
                self.verifiedIcon = nil
                if let verifiedIconView = verifiedIcon.view {
                    transition.setScale(view: verifiedIconView, scale: 0.001)
                    transition.setAlpha(view: verifiedIconView, alpha: 0.0, completion: { [weak verifiedIconView] _ in
                        verifiedIconView?.removeFromSuperview()
                    })
                }
            }
            
            let subtitleNode: ChatTitleActivityNode
            if let current = self.subtitleNode {
                subtitleNode = current
            } else {
                subtitleNode = ChatTitleActivityNode()
                self.subtitleNode = subtitleNode
                subtitleNode.isUserInteractionEnabled = false
                self.contentContainer.addSubview(subtitleNode.view)
            }
            
            var titleLeftIconsWidth: CGFloat = 0.0
            if let leftIconSize {
                titleLeftIconsWidth += leftIconSize.width + leftTitleIconSpacing
            }
            if let verifiedIconSize {
                titleLeftIconsWidth += verifiedIconSize.width + statusIconsSpacing
            }
            
            var titleRightIconsWidth: CGFloat = 0.0
            if let rightIconSize {
                titleRightIconsWidth += rightIconSize.width + rightTitleIconSpacing
            }
            if let credibilityIconSize {
                titleRightIconsWidth += credibilityIconSize.width + statusIconsSpacing
            }
            if let statusIconSize {
                titleRightIconsWidth += statusIconSize.width + statusIconsSpacing
            }
            var nickBadgePeerId: EnginePeer.Id?
            if case let .peer(peerView, customTitle, _, _, isScheduledMessages, _, _, _, _) = component.content, customTitle == nil, !isScheduledMessages, let user = peerView.peer as? TelegramUser, user.id != component.context.account.peerId {
                nickBadgePeerId = user.id
            }
            let nickBadgeHeight: CGFloat = 18.0
            titleRightIconsWidth += BubblesNickBadges.reservedWidth(peerId: nickBadgePeerId, height: nickBadgeHeight, spacing: statusIconsSpacing)
            let bubblesChevronSpacing: CGFloat = 5.0
            let bubblesChevronImage: UIImage? = component.bubblesChevron ? bubblesTitleChevronImage : nil
            if let bubblesChevronImage {
                titleRightIconsWidth += bubblesChevronImage.size.width + bubblesChevronSpacing
            }
            
            let maxTitleWidth = availableSize.width - titleLeftIconsWidth - titleRightIconsWidth - containerSideInset * 2.0
            
            let titleSize = self.title.update(
                transition: transition,
                component: AnyComponent(AnimatedTextComponent(
                    font: Font.semibold(17.0),
                    color: component.theme.chat.inputPanel.panelControlColor,
                    items: titleSegments,
                    noDelay: false,
                    animateScale: true,
                    animateSlide: true,
                    blur: true,
                    splitsEmoji: true
                )),
                environment: {},
                containerSize: CGSize(width: maxTitleWidth, height: 100.0)
            )
            
            let _ = subtitleNode.transitionToState(state, animation: transition.animation.isImmediate ? .none : .slide)
            let subtitleSize = subtitleNode.updateLayout(CGSize(width: availableSize.width - containerSideInset * 2.0, height: 100.0), alignment: .center)
            
            var minSubtitleWidth: CGFloat?
            let activityMeasureSubtitleNode: ChatTitleActivityNode
            if let current = self.activityMeasureSubtitleNode {
                activityMeasureSubtitleNode = current
            } else {
                activityMeasureSubtitleNode = ChatTitleActivityNode()
                self.activityMeasureSubtitleNode = activityMeasureSubtitleNode
            }
            let measureTypingTextString = NSAttributedString(string: component.strings.Conversation_typing, font: subtitleFont, textColor: .black)
            let _ = activityMeasureSubtitleNode.transitionToState(.typingText(measureTypingTextString, .black), animation: .none)
            let activityMeasureSubtitleSize = activityMeasureSubtitleNode.updateLayout(CGSize(width: availableSize.width - containerSideInset * 2.0, height: 100.0), alignment: .center)
            minSubtitleWidth = activityMeasureSubtitleSize.width
            
            // Bubbles: only a person's presence hides; typing, connecting and a group's members show as they come.
            var isPresenceStatus = false
            var isStatusEmpty = false
            switch state {
            case .none:
                isStatusEmpty = true
            case let .info(text, type):
                isStatusEmpty = text.length == 0
                switch type {
                case .online, .lastSeenTime:
                    isPresenceStatus = !isStatusEmpty
                default:
                    break
                }
            default:
                break
            }
            self.bubblesCanHoldForStatus = component.bubblesChevron && isPresenceStatus && !BubblesTabSettings.alwaysShowStatus
            let showsStatus = !component.bubblesChevron || (!isStatusEmpty && (!self.bubblesCanHoldForStatus || self.bubblesIsHeld))
            let isInflated = self.bubblesCanHoldForStatus && self.bubblesIsHeld
            
            var contentSize = titleSize
            contentSize.width += titleLeftIconsWidth + titleRightIconsWidth
            if showsStatus {
                contentSize.width = max(contentSize.width, subtitleSize.width)
            }
            if let minSubtitleWidth, showsStatus {
                contentSize.width = max(contentSize.width, minSubtitleWidth)
            }
            // Bubbles: under the avatar the pill hugs the name, as in Messages.
            if !component.bubblesChevron {
                contentSize.width = max(min(150.0, availableSize.width - containerSideInset * 2.0), contentSize.width)
            }
            if showsStatus {
                contentSize.height += subtitleSize.height
            }
            
            var containerSize = CGSize(width: contentSize.width + containerSideInset * 2.0, height: 44.0)
            var containerOriginY = floorToScreenPixels((availableSize.height - containerSize.height) * 0.5)
            if component.bubblesChevron {
                // The pill hangs from the avatar: it grows downwards.
                let statusHeight: CGFloat = 42.0
                containerOriginY = floorToScreenPixels((availableSize.height - 38.0) * 0.5)
                containerSize.height = showsStatus ? statusHeight : 32.0
                if isInflated {
                    containerSize.width = min(availableSize.width, containerSize.width + 16.0)
                    containerSize.height += 6.0
                }
            }
            let containerFrame = CGRect(origin: CGPoint(x: 0.0, y: containerOriginY), size: containerSize)
            
            let titleFrame = CGRect(origin: CGPoint(x: titleLeftIconsWidth + floor((containerFrame.width - titleSize.width - titleLeftIconsWidth - titleRightIconsWidth) * 0.5), y: floor((containerFrame.height - contentSize.height) * 0.5)), size: titleSize)
            if let titleView = self.title.view {
                if titleView.superview == nil {
                    // The title view names itself (its label is the title); the title text keeps its earlier, unlisted state.
                    titleView.isAccessibilityElement = false
                    titleView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(titleView)
                }
                // Not while an expansion has it: the expansion places it.
                if self.lentExpansionLabels == nil {
                    transition.setFrame(view: titleView, frame: titleFrame)
                }
            }
            
            let subtitleFrame = CGRect(origin: CGPoint(x: floor((containerFrame.width - subtitleSize.width) * 0.5), y: titleFrame.maxY), size: subtitleSize)
            // Internally, the status view has zero width
            let subtitleViewFrame = CGRect(origin: CGPoint(x: subtitleFrame.midX, y: subtitleFrame.minY), size: CGSize(width: 0.0, height: subtitleFrame.height))
            if self.lentExpansionLabels?.status == nil {
                transition.setFrame(view: subtitleNode.view, frame: subtitleViewFrame)
            }
            transition.setAlpha(view: subtitleNode.view, alpha: showsStatus ? 1.0 : 0.0)
            self.expansionLayout = ExpansionLayout(titleFrame: titleFrame, statusFrame: subtitleViewFrame, statusTextSize: showsStatus ? subtitleSize : CGSize(), containerFrame: component.displayBackground ? CGRect(origin: CGPoint(), size: containerFrame.size) : containerFrame)
            
            let leadingIconsLayout = chatTitleLeadingIconsLayout(titleFrame: titleFrame, lockIconSize: leftIconSize, lockIconSpacing: leftTitleIconSpacing, verificationIconSize: verifiedIconSize, verificationIconSpacing: statusIconsSpacing, lockIconIsOutermost: leadingEmojiStatus != nil || leadingAvatar != nil)
            
            var leadingLeftIconFrame = leadingIconsLayout.lockIconFrame
            if titleLeftIcon == .savedMessages || leadingEmojiStatus != nil || leadingAvatar != nil, let frame = leadingLeftIconFrame {
                // An avatar sits on the title's centre line, not on the lock's baseline offset.
                leadingLeftIconFrame = CGRect(origin: CGPoint(x: frame.minX, y: floorToScreenPixels(titleFrame.midY - frame.height * 0.5)), size: frame.size)
            }
            if let leftIconFrame = leadingLeftIconFrame, let leftIconView = self.leftIcon?.view {
                if leftIconView.superview == nil {
                    leftIconView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(leftIconView)
                    leftIconView.frame = leftIconFrame
                    ComponentTransition.immediate.setScale(view: leftIconView, scale: 0.001)
                    leftIconView.alpha = 0.0
                }
                transition.setPosition(view: leftIconView, position: leftIconFrame.center)
                transition.setBounds(view: leftIconView, bounds: CGRect(origin: CGPoint(), size: leftIconFrame.size))
                transition.setAlpha(view: leftIconView, alpha: 1.0)
                transition.setScale(view: leftIconView, scale: 1.0)
            }
            
            if let verifiedIconFrame = leadingIconsLayout.verificationIconFrame, let verifiedIconView = self.verifiedIcon?.view {
                if verifiedIconView.superview == nil {
                    verifiedIconView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(verifiedIconView)
                    verifiedIconView.frame = verifiedIconFrame
                    ComponentTransition.immediate.setScale(view: verifiedIconView, scale: 0.001)
                    verifiedIconView.alpha = 0.0
                }
                transition.setPosition(view: verifiedIconView, position: verifiedIconFrame.center)
                transition.setBounds(view: verifiedIconView, bounds: CGRect(origin: CGPoint(), size: verifiedIconFrame.size))
                transition.setAlpha(view: verifiedIconView, alpha: 1.0)
                transition.setScale(view: verifiedIconView, scale: 1.0)
            }
            
            var nextRightIconX: CGFloat = titleFrame.maxX
            
            if let credibilityIconSize, let credibilityIconView = self.credibilityIcon?.view {
                let credibilityIconFrame = CGRect(origin: CGPoint(x: nextRightIconX + statusIconsSpacing, y: titleFrame.minY), size: credibilityIconSize)
                if credibilityIconView.superview == nil {
                    credibilityIconView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(credibilityIconView)
                    credibilityIconView.frame = credibilityIconFrame
                    ComponentTransition.immediate.setScale(view: credibilityIconView, scale: 0.001)
                    credibilityIconView.alpha = 0.0
                }
                transition.setPosition(view: credibilityIconView, position: credibilityIconFrame.center)
                transition.setBounds(view: credibilityIconView, bounds: CGRect(origin: CGPoint(), size: credibilityIconFrame.size))
                transition.setAlpha(view: credibilityIconView, alpha: 1.0)
                transition.setScale(view: credibilityIconView, scale: 1.0)
                nextRightIconX += statusIconsSpacing + credibilityIconSize.width
            }
            
            if let statusIconSize, let statusIconView = self.statusIcon?.view {
                let statusIconFrame = CGRect(origin: CGPoint(x: nextRightIconX + statusIconsSpacing, y: titleFrame.minY), size: statusIconSize)
                if statusIconView.superview == nil {
                    statusIconView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(statusIconView)
                    statusIconView.frame = statusIconFrame
                    ComponentTransition.immediate.setScale(view: statusIconView, scale: 0.001)
                    statusIconView.alpha = 0.0
                }
                transition.setPosition(view: statusIconView, position: statusIconFrame.center)
                transition.setBounds(view: statusIconView, bounds: CGRect(origin: CGPoint(), size: statusIconFrame.size))
                transition.setAlpha(view: statusIconView, alpha: 1.0)
                transition.setScale(view: statusIconView, scale: 1.0)
                nextRightIconX += statusIconsSpacing + statusIconSize.width
            }
            
            if let rightIconSize, let rightIconView = self.rightIcon?.view {
                let rightIconFrame = CGRect(origin: CGPoint(x: nextRightIconX + rightTitleIconSpacing, y: titleFrame.minY + 5.0), size: rightIconSize)
                if rightIconView.superview == nil {
                    rightIconView.isUserInteractionEnabled = false
                    self.contentContainer.addSubview(rightIconView)
                    rightIconView.frame = rightIconFrame
                    if animatesBadgeWithNewsSpring && isUpdate {
                        // `Motion.content`: the badge grows from half and fades in.
                        let spring = NewsSpring.titleBadge
                        rightIconView.layer.add(spring.makeAnimation(keyPath: "transform.scale", from: 0.5 as NSNumber, to: 1.0 as NSNumber), forKey: "newsBadgeScale")
                        rightIconView.layer.add(spring.makeAnimation(keyPath: "opacity", from: 0.0 as NSNumber, to: 1.0 as NSNumber), forKey: "newsBadgeOpacity")
                    } else {
                        ComponentTransition.immediate.setScale(view: rightIconView, scale: 0.001)
                        rightIconView.alpha = 0.0
                    }
                }
                transition.setPosition(view: rightIconView, position: rightIconFrame.center)
                transition.setBounds(view: rightIconView, bounds: CGRect(origin: CGPoint(), size: rightIconFrame.size))
                transition.setAlpha(view: rightIconView, alpha: 1.0)
                transition.setScale(view: rightIconView, scale: 1.0)
                nextRightIconX += rightTitleIconSpacing + rightIconSize.width
            }
            
            nextRightIconX = BubblesNickBadges.place(&self.bubblesNickBadgeView, peerId: nickBadgePeerId, context: component.context, container: self.contentContainer, originX: nextRightIconX, centerY: titleFrame.midY, height: nickBadgeHeight, spacing: statusIconsSpacing)
            // The title's recognizer takes the taps and hands the badge its own.
            self.bubblesNickBadgeView?.isUserInteractionEnabled = false
            
            if let bubblesChevronImage {
                let chevronView: UIImageView
                if let current = self.bubblesChevronView {
                    chevronView = current
                } else {
                    chevronView = UIImageView()
                    chevronView.isUserInteractionEnabled = false
                    self.bubblesChevronView = chevronView
                    self.contentContainer.addSubview(chevronView)
                }
                chevronView.image = bubblesChevronImage
                chevronView.tintColor = component.theme.chat.inputPanel.panelControlColor.withMultipliedAlpha(0.3)
                let chevronFrame = CGRect(origin: CGPoint(x: nextRightIconX + bubblesChevronSpacing, y: floorToScreenPixels(titleFrame.midY - bubblesChevronImage.size.height * 0.5)), size: bubblesChevronImage.size)
                transition.setFrame(view: chevronView, frame: chevronFrame)
            } else if let chevronView = self.bubblesChevronView {
                self.bubblesChevronView = nil
                chevronView.removeFromSuperview()
            }
            
            if component.displayBackground {
                let backgroundView: GlassBackgroundView
                if let current = self.backgroundView {
                    backgroundView = current
                } else {
                    backgroundView = GlassBackgroundView()
                    self.backgroundView = backgroundView
                    self.addSubview(backgroundView)
                    if self.lentContentWrapper == nil && self.lentExpansionLabels == nil {
                        backgroundView.contentView.addSubview(self.contentContainer)
                    }
                    backgroundView.isHidden = self.isGlassPillDetached || self.lentExpansionLabels != nil
                }
                transition.setFrame(view: backgroundView, frame: containerFrame)
                backgroundView.update(size: containerFrame.size, cornerRadius: containerFrame.height * 0.5, isDark: component.theme.overallDarkAppearance, tintColor: .init(kind: component.preferClearGlass ? .clear : .panel), isInteractive: isEnabled, isVisible: !hidesGlass, transition: transition)
                // Not while an expansion has it (`lendExpansionLabels`): the expansion places it. Lent to a navigation
                // transition (`lendGlassPillContent`), whose wrapper the transition places and may resize (the wrapper
                // keeps it on its centre), it takes the pill's new size about the wrapper's centre: a pill that changes
                // width while the transition draws it is neither clipped nor moved sideways, whatever the change's
                // animation.
                if let lentContentWrapper = self.lentContentWrapper, self.lentExpansionLabels == nil {
                    transition.setPosition(view: self.contentContainer, position: CGPoint(x: lentContentWrapper.bounds.midX, y: lentContentWrapper.bounds.midY))
                    transition.setBounds(view: self.contentContainer, bounds: CGRect(origin: CGPoint(), size: containerFrame.size))
                } else if self.lentExpansionLabels == nil {
                    transition.setFrame(view: self.contentContainer, frame: CGRect(origin: CGPoint(), size: containerFrame.size))
                }
                self.contentContainer.layer.cornerRadius = containerFrame.height * 0.5
            } else {
                if let backgroundView = self.backgroundView {
                    self.backgroundView = nil
                    backgroundView.removeFromSuperview()
                }
                if self.lentContentWrapper == nil && self.lentExpansionLabels == nil {
                    if self.contentContainer.superview !== self {
                        self.addSubview(self.contentContainer)
                    }
                    transition.setFrame(view: self.contentContainer, frame: containerFrame)
                }
                self.contentContainer.layer.cornerRadius = 0.0
            }
            
            let pillHeight: CGFloat? = component.bubblesChevron ? containerSize.height : nil
            if pillHeight != self.bubblesPillHeight {
                self.bubblesPillHeight = pillHeight
                self.bubblesPillHeightChanged?(transition)
            }
            
            return CGSize(width: containerSize.width, height: availableSize.height)
        }
    }
    
    public func makeView() -> View {
        return View(frame: CGRect())
    }
    
    public func update(view: View, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
        return view.update(component: self, availableSize: availableSize, state: state, environment: environment, transition: transition)
    }
}
