import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData
import ChatPresentationInterfaceState
import AttachmentUI
import TelegramUIPreferences
import SwiftSignalKit
import AccountContext
import ChatInterfaceState

/// Bubbles: the "+" menu as Messages has it: a glass panel with a column of round icons and their names rises from
/// the button over the chat. Each item opens what Telegram's attachment sheet has for it; "More" opens the whole sheet.
final class BubblesAttachMenuView: UIView, UIGestureRecognizerDelegate {
    /// The menu's own items are round, the apps are pills.
    enum Icon {
        case builtin(BubblesAttachMenuIcon)
        case app(BubblesInlineApp, photo: Signal<UIImage?, NoError>)

        /// The item's name in the saved order.
        var id: String {
            switch self {
            case let .builtin(kind):
                return kind.rawValue
            case let .app(app, _):
                return app.menuId
            }
        }
    }

    struct Item {
        let icon: Icon
        let title: String
        /// Items that move the composer (the sticker panel lifts it) fade out in place instead of shrinking back
        /// into the "+" button, which would chase a button that is still on its way up.
        let collapsesIntoButton: Bool
        let action: () -> Void

        init(icon: Icon, title: String, collapsesIntoButton: Bool = true, action: @escaping () -> Void) {
            self.icon = icon
            self.title = title
            self.collapsesIntoButton = collapsesIntoButton
            self.action = action
        }

        init(kind: BubblesAttachMenuIcon, title: String, collapsesIntoButton: Bool = true, action: @escaping () -> Void) {
            self.init(icon: .builtin(kind), title: title, collapsesIntoButton: collapsesIntoButton, action: action)
        }
    }

    private let panelView: UIVisualEffectView
    /// Holds the panel and follows the "+" button: opened with the keyboard up, the composer slides down as the
    /// keyboard hides, and the menu must ride along instead of hanging where the button was.
    private let trackingView = UIView()
    private var displayLink: CADisplayLink?
    private let onDismiss: () -> Void
    private let setButtonHidden: (Bool) -> Void
    private var isDismissing = false
    private let panelEffect: UIVisualEffect

    init(frame: CGRect, isDark: Bool, items: [Item], anchor: CGRect, anchorProvider: @escaping () -> CGRect?, setButtonHidden: @escaping (Bool) -> Void, textColor: UIColor, onDismiss: @escaping () -> Void) {
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: .regular)
            glass.isInteractive = false
            self.panelEffect = glass
        } else {
            self.panelEffect = UIBlurEffect(style: isDark ? .systemThinMaterialDark : .systemThinMaterialLight)
        }
        self.panelView = UIVisualEffectView(effect: nil)
        self.onDismiss = onDismiss
        self.setButtonHidden = setButtonHidden

        super.init(frame: frame)

        // A view that draws nothing gets no real touches: transparent contents make the whole screen catch the
        // dismissing tap while the chat stays fully visible.
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1.0, height: 1.0))
        self.layer.contents = renderer.image { _ in }.cgImage

        let tap = UITapGestureRecognizer(target: self, action: #selector(self.backgroundTapped))
        tap.delegate = self
        self.addGestureRecognizer(tap)

        self.trackingView.frame = self.bounds
        self.trackingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.addSubview(self.trackingView)

        // Measured on the Messages "+" menu (iOS 27, 402pt wide screen): 320pt wide, 10pt from the left edge, its bottom
        // near the "+" button's; 37pt icons, 66pt rows, 25pt titles. The rows keep their height and scroll: the panel is
        // 457pt tall at most, which cuts the seventh row in half and so shows that there is more.
        let sideInset: CGFloat = 10.0
        let horizontalInset: CGFloat = 35.0
        let verticalInset: CGFloat = 21.0
        let titleSpacing: CGFloat = 27.0
        let rowHeight: CGFloat = 66.0
        let titleFont = UIFont.systemFont(ofSize: 25.0, weight: .regular)
        let buttonBottom = anchor.maxY - 4.0
        let panelWidth = min(frame.width - sideInset * 2.0, 320.0)
        let contentHeight = verticalInset * 2.0 + rowHeight * CGFloat(items.count)
        // Sized for the screen, not for where the button is now: with the keyboard up the button is high and about to
        // slide down, and the panel rides along with it.
        let panelHeight = min(contentHeight, 457.0, max(200.0, frame.height - 140.0))
        let panelX = min(sideInset, anchor.minX)
        let panelFrame = CGRect(x: panelX, y: buttonBottom - panelHeight, width: panelWidth, height: panelHeight)

        self.liftView.frame = self.trackingView.bounds
        self.liftView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.trackingView.addSubview(self.liftView)

        self.panelView.layer.cornerCurve = .continuous
        self.panelView.clipsToBounds = true
        self.liftView.addSubview(self.panelView)

        // The rows are laid out once, at their full size, and scaled with the panel about its top left corner: the whole
        // menu grows out of the button, as in Messages.
        self.scrollView.layer.anchorPoint = .zero
        self.scrollView.bounds = CGRect(origin: .zero, size: panelFrame.size)
        self.scrollView.layer.position = .zero
        self.scrollView.contentSize = CGSize(width: panelWidth, height: contentHeight)
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.alwaysBounceVertical = contentHeight > panelHeight
        self.panelView.contentView.addSubview(self.scrollView)

        self.rowOrigin = CGPoint(x: horizontalInset, y: verticalInset)
        for (index, item) in items.enumerated() {
            let row = BubblesAttachMenuRow(item: item, iconSize: BubblesAttachMenuView.iconSize, titleSpacing: titleSpacing, titleFont: titleFont, textColor: textColor, action: { [weak self] in
                self?.dismiss(collapseIntoButton: item.collapsesIntoButton, completion: item.action)
            })
            row.bounds = CGRect(x: 0.0, y: 0.0, width: panelWidth - horizontalInset - 16.0, height: rowHeight)
            row.center = self.rowCenter(index, size: row.bounds.size)
            self.scrollView.addSubview(row)
            self.rows.append(row)
        }

        // Held, a row comes off the list and is dragged to another place, as in Messages.
        let reorder = UILongPressGestureRecognizer(target: self, action: #selector(self.reorderGesture))
        reorder.minimumPressDuration = 0.4
        self.scrollView.addGestureRecognizer(reorder)

        // The "+" button itself becomes the panel: the glass starts as the button's circle, in its place (the real
        // button hides meanwhile), and grows into the menu while its "+" grows, blurs and fades.
        let buttonFrame = anchor.insetBy(dx: 0.0, dy: 4.0)
        self.panelFinalFrame = panelFrame
        self.panelView.effect = self.panelEffect

        let plusImage = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20.0, weight: .medium))?.withTintColor(textColor, renderingMode: .alwaysOriginal)
        self.plusView.image = plusImage
        self.plusBlurredView.image = plusImage.map(bubblesAttachMenuBlurred)
        for view in [self.plusView, self.plusBlurredView] {
            view.bounds = CGRect(origin: .zero, size: view.image?.size ?? .zero)
            view.isUserInteractionEnabled = false
            self.panelView.contentView.addSubview(view)
        }

        self.applyProgress(buttonFrame: buttonFrame, isOpen: false)
        self.panelView.layer.cornerRadius = buttonFrame.height * 0.5
        self.scrollView.alpha = 0.0
        self.plusBlurredView.alpha = 0.0

        self.animate(stiffness: 400.0, changes: {
            self.applyProgress(buttonFrame: buttonFrame, isOpen: true)
        }, completion: {})
        self.lift(duration: 0.3)
        self.round(through: 54.0, for: 0.1, to: 40.0, for: 0.2)
        UIView.animate(withDuration: 0.12, delay: 0.04, options: [.allowUserInteraction], animations: {
            self.scrollView.alpha = 1.0
        })
        // Gone before the rows are readable: a "+" still there lies over their titles.
        UIView.animate(withDuration: 0.06, delay: 0.0, options: [.allowUserInteraction], animations: {
            self.plusView.alpha = 0.0
            self.plusBlurredView.alpha = 0.7
        }, completion: { _ in
            if !self.isDismissing {
                UIView.animate(withDuration: 0.05, animations: {
                    self.plusBlurredView.alpha = 0.0
                })
            }
        })

        setButtonHidden(true)
        self.initialAnchor = anchor
        self.lastAnchor = anchor
        self.anchorProvider = anchorProvider
        let link = CADisplayLink(target: BubblesAttachMenuDisplayLinkTarget(self), selector: #selector(BubblesAttachMenuDisplayLinkTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    deinit {
        self.displayLink?.invalidate()
    }

    /// The panel as the button's circle or as the open menu. Everything in it follows its width, so one spring on all of
    /// it keeps the rows in step with the glass.
    private func applyProgress(buttonFrame: CGRect, isOpen: Bool) {
        let frame = isOpen ? self.panelFinalFrame : buttonFrame
        self.panelView.frame = frame
        let scale = frame.width / max(1.0, self.panelFinalFrame.width)
        self.scrollView.transform = CGAffineTransform(scaleX: scale, y: scale)
        for view in [self.plusView, self.plusBlurredView] {
            view.center = CGPoint(x: frame.width * 0.5, y: isOpen ? frame.height * 0.36 : frame.height * 0.5)
            let plusScale: CGFloat = isOpen ? 4.0 : 1.0
            view.transform = CGAffineTransform(scaleX: plusScale, y: plusScale)
        }
    }

    /// A critically damped spring, the curve Messages' menu moves on.
    private func animate(stiffness: CGFloat, changes: @escaping () -> Void, completion: @escaping () -> Void) {
        let timing = UISpringTimingParameters(mass: 1.0, stiffness: stiffness, damping: 2.0 * sqrt(stiffness), initialVelocity: .zero)
        let animator = UIViewPropertyAnimator(duration: 0.0, timingParameters: timing)
        animator.addAnimations(changes)
        animator.addCompletion { _ in
            completion()
        }
        animator.startAnimation()
    }

    /// Halfway between the circle and the menu the panel is at its roundest. The radius must not pass half of the panel's
    /// width on the way back, or the glass comes to a point.
    private func round(through peak: CGFloat, for firstDuration: Double, to cornerRadius: CGFloat, for secondDuration: Double) {
        UIView.animate(withDuration: firstDuration, delay: 0.0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction], animations: {
            self.panelView.layer.cornerRadius = peak
        }, completion: { _ in
            UIView.animate(withDuration: secondDuration, delay: 0.0, options: [.curveLinear, .beginFromCurrentState, .allowUserInteraction], animations: {
                self.panelView.layer.cornerRadius = cornerRadius
            })
        })
    }

    /// The panel's way is not straight: it rises over the composer and settles back onto it.
    private func lift(duration: Double) {
        let animation = CAKeyframeAnimation(keyPath: "position.y")
        animation.values = [0.0, -24.0, 0.0]
        animation.keyTimes = [0.0, 0.4, 1.0]
        animation.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        animation.duration = duration
        animation.isAdditive = true
        self.liftView.layer.add(animation, forKey: "bubblesLift")
    }

    // MARK: Reordering

    private var rows: [BubblesAttachMenuRow] = []
    private var rowOrigin = CGPoint()
    private var draggedRow: BubblesAttachMenuRow?
    /// From the finger to the dragged row's centre.
    private var dragOffset: CGFloat = 0.0
    /// The finger, in the panel: it stays there while the list scrolls under it.
    private var dragPosition: CGFloat = 0.0
    private let dragFeedback = UISelectionFeedbackGenerator()

    private func rowCenter(_ index: Int, size: CGSize) -> CGPoint {
        return CGPoint(x: self.rowOrigin.x + size.width * 0.5, y: self.rowOrigin.y + size.height * (CGFloat(index) + 0.5))
    }

    @objc private func reorderGesture(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            let location = recognizer.location(in: self.scrollView)
            guard !self.isDismissing, let row = self.rows.first(where: { $0.frame.contains(location) }) else {
                return
            }
            self.draggedRow = row
            self.dragOffset = row.center.y - location.y
            self.dragPosition = recognizer.location(in: self.panelView).y
            self.scrollView.bringSubviewToFront(row)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            self.dragFeedback.prepare()
            UIView.animate(withDuration: 0.2, delay: 0.0, options: [.allowUserInteraction], animations: {
                row.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
                for other in self.rows where other !== row {
                    other.alpha = 0.6
                }
            })
        case .changed:
            self.dragPosition = recognizer.location(in: self.panelView).y
            self.updateDraggedRow()
        case .ended, .cancelled, .failed:
            self.finishReordering()
        default:
            break
        }
    }

    private func updateDraggedRow() {
        guard let row = self.draggedRow, let index = self.rows.firstIndex(where: { $0 === row }) else {
            return
        }
        let height = row.bounds.height
        let first = self.rowCenter(0, size: row.bounds.size).y
        let last = self.rowCenter(self.rows.count - 1, size: row.bounds.size).y
        row.center.y = min(last, max(first, self.dragPosition + self.scrollView.contentOffset.y + self.dragOffset))

        let target = min(self.rows.count - 1, max(0, Int(((row.center.y - first) / height).rounded())))
        if target != index {
            self.rows.remove(at: index)
            self.rows.insert(row, at: target)
            self.dragFeedback.selectionChanged()
            self.layoutRows(except: row)
        }
    }

    private func layoutRows(except dragged: BubblesAttachMenuRow?) {
        UIView.animate(withDuration: 0.35, delay: 0.0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            for (index, row) in self.rows.enumerated() where row !== dragged {
                row.center = self.rowCenter(index, size: row.bounds.size)
            }
        })
    }

    /// Near the panel's top or bottom the list goes on under the dragged row.
    fileprivate func scrollWhileReordering(elapsed: CGFloat) {
        guard self.draggedRow != nil else {
            return
        }
        let edge: CGFloat = 60.0
        let height = self.scrollView.bounds.height
        var pull: CGFloat = 0.0
        if self.dragPosition < edge {
            pull = -min(1.0, (edge - self.dragPosition) / edge)
        } else if self.dragPosition > height - edge {
            pull = min(1.0, (self.dragPosition - height + edge) / edge)
        }
        let maxOffset = max(0.0, self.scrollView.contentSize.height - height)
        let offset = min(maxOffset, max(0.0, self.scrollView.contentOffset.y + pull * 420.0 * min(0.05, elapsed)))
        if pull != 0.0 && offset != self.scrollView.contentOffset.y {
            self.scrollView.contentOffset.y = offset
            self.updateDraggedRow()
        }
    }

    private func finishReordering() {
        guard let row = self.draggedRow else {
            return
        }
        self.draggedRow = nil
        self.layoutRows(except: nil)
        UIView.animate(withDuration: 0.2, delay: 0.0, options: [.allowUserInteraction], animations: {
            row.transform = .identity
            for other in self.rows {
                other.alpha = 1.0
            }
        })
        BubblesAttachMenuOrder.save(visible: self.rows.map(\.id))
    }

    /// The "+" button's frame in this view's space, as the chat's layout has it now.
    private var anchorProvider: (() -> CGRect?)?
    private var lastAnchor: CGRect?
    private var initialAnchor: CGRect?

    fileprivate func trackAnchor() {
        guard let initial = self.initialAnchor, let current = self.anchorProvider?() else {
            return
        }
        if let last = self.lastAnchor, abs(last.midY - current.midY) < 0.5 {
            return
        }
        self.lastAnchor = current
        // Vertical only: the panel keeps its place at the screen's left edge while the composer's side insets change.
        let transform = CGAffineTransform(translationX: 0.0, y: current.midY - initial.midY)
        // The chat lays the composer out at its new place at once and animates it there with the keyboard; the
        // menu follows on the keyboard's curve.
        UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.trackingView.transform = transform
        })
    }

    static let iconSize: CGFloat = 37.0

    private let liftView = UIView()
    private let scrollView = BubblesAttachMenuScrollView()
    private let plusView = UIImageView()
    private let plusBlurredView = UIImageView()
    private var panelFinalFrame: CGRect = .zero

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Touches on the panel belong to its rows; only the rest of the screen dismisses.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        return !self.panelView.bounds.contains(touch.location(in: self.panelView))
    }

    @objc private func backgroundTapped(_ recognizer: UITapGestureRecognizer) {
        self.dismiss(completion: nil)
    }

    func dismiss(collapseIntoButton: Bool = true, completion: (() -> Void)?) {
        if self.isDismissing {
            return
        }
        self.isDismissing = true
        self.isUserInteractionEnabled = false
        if !collapseIntoButton {
            self.displayLink?.invalidate()
            self.displayLink = nil
            self.setButtonHidden(false)
            UIView.animate(withDuration: 0.22, delay: 0.0, options: [.curveEaseOut], animations: {
                self.trackingView.alpha = 0.0
                self.panelView.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
            }, completion: { _ in
                self.removeFromSuperview()
                self.onDismiss()
            })
            completion?()
            return
        }
        // Back into the button: where it is now, in the tracking view's space (which is moved by the vertical offset).
        var buttonFrame = self.initialAnchor ?? self.panelFinalFrame
        if let current = self.anchorProvider?() ?? self.lastAnchor {
            buttonFrame = CGRect(x: current.minX, y: current.minY - self.trackingView.transform.ty, width: current.width, height: current.height)
        }
        buttonFrame = buttonFrame.insetBy(dx: 0.0, dy: 4.0)
        UIView.animate(withDuration: 0.14, delay: 0.02, options: [.beginFromCurrentState], animations: {
            self.scrollView.alpha = 0.0
        })
        UIView.animate(withDuration: 0.06, delay: 0.05, options: [], animations: {
            self.plusBlurredView.alpha = 1.0
        }, completion: { _ in
            UIView.animate(withDuration: 0.1, animations: {
                self.plusBlurredView.alpha = 0.0
                self.plusView.alpha = 1.0
            })
        })
        self.lift(duration: 0.28)
        self.round(through: 44.0, for: 0.08, to: buttonFrame.height * 0.5, for: 0.12)
        self.animate(stiffness: 480.0, changes: {
            self.applyProgress(buttonFrame: buttonFrame, isOpen: false)
        }, completion: {
            self.displayLink?.invalidate()
            self.displayLink = nil
            self.setButtonHidden(false)
            self.removeFromSuperview()
            self.onDismiss()
        })
        // The chosen screen starts opening at once, over the closing menu.
        completion?()
    }
}

/// Scrolls from a drag that begins on a row; a plain scroll view leaves such a touch to the control.
private final class BubblesAttachMenuScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// CADisplayLink retains its target; this one holds the menu weakly so the link never keeps it alive.
private final class BubblesAttachMenuDisplayLinkTarget: NSObject {
    private weak var menu: BubblesAttachMenuView?

    init(_ menu: BubblesAttachMenuView) {
        self.menu = menu
    }

    @objc func tick(_ link: CADisplayLink) {
        self.menu?.trackAnchor()
        self.menu?.scrollWhileReordering(elapsed: CGFloat(link.targetTimestamp - link.timestamp))
    }
}

/// The "+" out of focus, as it is while it turns into the menu: copies of it around its place, weighted as a blur's.
private func bubblesAttachMenuBlurred(_ image: UIImage) -> UIImage {
    let padding: CGFloat = 4.0
    let size = CGSize(width: image.size.width + padding * 2.0, height: image.size.height + padding * 2.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        for y in -3 ... 3 {
            for x in -3 ... 3 {
                let distance = CGFloat(x * x + y * y)
                image.draw(at: CGPoint(x: padding + CGFloat(x), y: padding + CGFloat(y)), blendMode: .normal, alpha: 0.12 * exp(-distance / 6.0))
            }
        }
    }
}

/// The order the user dragged the items into.
enum BubblesAttachMenuOrder {
    /// Every item, in the saved order. One of the menu's own that the saved order does not know (added in an update)
    /// stands after its default neighbour; an app it does not know stands at the very bottom.
    private static var all: [String] {
        let defaults = BubblesAttachMenuIcon.allCases.map(\.rawValue)
        let apps = BubblesInlineApps.list.map(\.menuId)
        let known = Set(defaults + apps)
        var result = BubblesTabSettings.attachMenuOrder.filter { known.contains($0) }
        for (index, id) in defaults.enumerated() where !result.contains(id) {
            if index > 0, let previous = result.firstIndex(of: defaults[index - 1]) {
                result.insert(id, at: previous + 1)
            } else {
                result.insert(id, at: 0)
            }
        }
        for id in apps where !result.contains(id) {
            result.append(id)
        }
        return result
    }

    static func sorted(_ items: [BubblesAttachMenuView.Item]) -> [BubblesAttachMenuView.Item] {
        return self.all.compactMap { id in items.first(where: { $0.icon.id == id }) }
    }

    /// The items this chat does not show keep their places; the shown ones share out the rest in their new order.
    static func save(visible: [String]) {
        var remaining = visible[...]
        let order = self.all.map { visible.contains($0) ? (remaining.popFirst() ?? $0) : $0 }
        BubblesTabSettings.attachMenuOrder = order
        // Settings lists the apps in the menu's order.
        let apps = BubblesInlineApps.list
        let sortedApps = order.compactMap { id in apps.first(where: { $0.menuId == id }) }
        if sortedApps != apps && sortedApps.count == apps.count {
            BubblesInlineApps.list = sortedApps
        }
    }
}

private final class BubblesAttachMenuRow: UIControl {
    let id: String
    private let iconSizeInRow: CGSize
    private var photoDisposable: Disposable?
    private let iconBackground = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let action: () -> Void
    private let iconSize: CGFloat
    private let titleSpacing: CGFloat

    init(item: BubblesAttachMenuView.Item, iconSize: CGFloat, titleSpacing: CGFloat, titleFont: UIFont, textColor: UIColor, action: @escaping () -> Void) {
        self.id = item.icon.id
        switch item.icon {
        case .builtin:
            self.iconSizeInRow = CGSize(width: iconSize, height: iconSize)
        case .app:
            self.iconSizeInRow = BubblesAttachMenuAppIcon.size
        }
        self.action = action
        self.iconSize = iconSize
        self.titleSpacing = titleSpacing
        super.init(frame: .zero)

        self.iconBackground.isUserInteractionEnabled = false
        self.addSubview(self.iconBackground)

        switch item.icon {
        case let .builtin(kind):
            self.iconView.image = kind.image(size: iconSize)
        case let .app(app, photo):
            self.iconView.image = BubblesAttachMenuAppIcon.image(app: app)
            self.photoDisposable = (photo
            |> deliverOnMainQueue).start(next: { [weak self] image in
                if let image {
                    self?.iconView.image = image
                }
            })
        }
        self.iconView.contentMode = .scaleAspectFit
        self.iconBackground.addSubview(self.iconView)

        self.titleLabel.text = item.title
        self.titleLabel.font = titleFont
        self.titleLabel.textColor = textColor
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.addSubview(self.titleLabel)

        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.photoDisposable?.dispose()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // A pill is wider than a round icon and shares its centre, so the titles stay in one column.
        let iconFrame = CGRect(x: (self.iconSize - self.iconSizeInRow.width) * 0.5, y: floor((self.bounds.height - self.iconSizeInRow.height) * 0.5), width: self.iconSizeInRow.width, height: self.iconSizeInRow.height)
        self.iconBackground.frame = iconFrame
        self.iconView.frame = CGRect(origin: .zero, size: iconFrame.size)
        let labelX = self.iconSize + self.titleSpacing
        self.titleLabel.frame = CGRect(x: labelX, y: 0.0, width: self.bounds.width - labelX, height: self.bounds.height)
    }

    override var isHighlighted: Bool {
        didSet {
            self.alpha = self.isHighlighted ? 0.6 : 1.0
        }
    }

    @objc private func pressed() {
        self.action()
    }
}

extension ChatControllerImpl {
    /// What `presentAttachmentMenu` offers in this chat besides photos and files; keep the two in step.
    private func bubblesAttachAvailability() -> (photos: Bool, stickers: Bool, polls: Bool, locationAndContact: Bool) {
        if self.presentationInterfaceState.interfaceState.editMessage != nil {
            return (false, false, false, false)
        }
        guard let peer = self.presentationInterfaceState.renderedPeer?.peer else {
            return (true, true, false, true)
        }
        let canByPassRestrictions = canBypassRestrictions(chatPresentationInterfaceState: self.presentationInterfaceState)
        if let user = peer as? TelegramUser {
            return (true, true, user.botInfo != nil || user.id == self.context.account.peerId, true)
        } else if peer is TelegramSecretChat {
            return (true, true, false, true)
        } else if let channel = peer as? TelegramChannel {
            return (
                channel.hasBannedPermission(.banSendPhotos, ignoreDefault: canByPassRestrictions) == nil,
                channel.hasBannedPermission(.banSendStickers, ignoreDefault: canByPassRestrictions) == nil,
                channel.hasBannedPermission(.banSendPolls, ignoreDefault: canByPassRestrictions) == nil && !channel.isMonoForum,
                channel.hasBannedPermission(.banSendText, ignoreDefault: canByPassRestrictions) == nil
            )
        } else if let group = peer as? TelegramGroup {
            return (!group.hasBannedPermission(.banSendPhotos), !group.hasBannedPermission(.banSendStickers), !group.hasBannedPermission(.banSendPolls), !group.hasBannedPermission(.banSendText))
        }
        return (true, true, true, true)
    }

    /// Inline bots answer in this chat: not in secret chats, not where the group forbids them, not in an edited message.
    private var bubblesTakesInlineApps: Bool {
        let state = self.presentationInterfaceState
        guard state.interfaceState.editMessage == nil, self.chatLocation.peerId != nil, let peer = state.renderedPeer?.peer, !(peer is TelegramSecretChat) else {
            return false
        }
        return !hasBannedInlineContent(chatPresentationInterfaceState: state)
    }

    /// Puts "@bot " into the field and opens the keyboard: Telegram's own inline search does the rest. What was already
    /// typed becomes the query; another app's name before it is replaced.
    private func bubblesStartInlineApp(_ app: BubblesInlineApp) {
        self.updateChatPresentationInterfaceState(animated: true, interactive: true, { state in
            return state.updatedInterfaceState { interfaceState in
                let query = NSMutableAttributedString(attributedString: interfaceState.effectiveInputState.inputText)
                for other in BubblesInlineApps.list {
                    let prefix = "@" + other.username + " "
                    if query.string.lowercased().hasPrefix(prefix) {
                        query.deleteCharacters(in: NSRange(location: 0, length: (prefix as NSString).length))
                        break
                    }
                }
                query.insert(NSAttributedString(string: "@" + app.username + " "), at: 0)
                return interfaceState.withUpdatedEffectiveInputState(ChatTextInputState(inputText: query, selectionRange: query.length ..< query.length))
            }.updatedInputMode { _ in .text }
        })
        self.chatDisplayNode.ensureInputViewFocused()
    }

    func bubblesPresentAttachMenu() {
        guard self.isNodeLoaded, let anchor = self.chatDisplayNode.frameForAttachmentButton() else {
            self.presentAttachmentMenu(subject: .default)
            return
        }
        if self.bubblesAttachMenuView != nil {
            return
        }
        let presentationData = self.presentationData
        let strings = presentationData.strings
        let isRussian = strings.baseLanguageCode.hasPrefix("ru") || strings.baseLanguageCode.hasPrefix("uk")

        let open: (AttachmentButtonType) -> () -> Void = { [weak self] button in
            return {
                guard let self else {
                    return
                }
                self.bubblesAttachInitialButton = button
                self.presentAttachmentMenu(subject: .default)
            }
        }

        let lang = strings.baseLanguageCode
        let isUkrainian = lang.hasPrefix("uk")
        // Icons as Messages draws them: round badges that look like the iOS apps (BubblesAttachMenuIcon).
        var items: [BubblesAttachMenuView.Item] = [
            BubblesAttachMenuView.Item(kind: .camera, title: isRussian ? "Камера" : "Camera", action: { [weak self] in
                self?.openCamera(entry: .placeholder)
            }),
            BubblesAttachMenuView.Item(kind: .photos, title: strings.Attachment_Gallery, action: open(.gallery))
        ]
        if self.presentationInterfaceState.interfaceState.editMessage == nil {
            items.append(BubblesAttachMenuView.Item(kind: .stickers, title: isUkrainian ? "Стікери" : (isRussian ? "Стикеры" : "Stickers"), collapsesIntoButton: false, action: { [weak self] in
                self?.chatDisplayNode.openStickers(beginWithEmoji: false)
            }))
        }
        // Only what this chat takes: an item the sheet does not have would open the gallery instead.
        let available = self.bubblesAttachAvailability()
        if available.photos {
            items.append(BubblesAttachMenuView.Item(kind: .drawing, title: isUkrainian ? "Малюнок" : (isRussian ? "Рисунок" : "Drawing"), action: { [weak self] in
                self?.bubblesOpenDrawing()
            }))
            if BubblesImagePlayground.isAvailable {
                items.append(BubblesAttachMenuView.Item(kind: .imagePlayground, title: "Image Playground", action: { [weak self] in
                    self?.bubblesOpenImagePlayground(genmoji: false)
                }))
            }
        }
        if available.stickers && BubblesImagePlayground.isGenmojiAvailable {
            items.append(BubblesAttachMenuView.Item(kind: .genmoji, title: "Genmoji", action: { [weak self] in
                self?.bubblesOpenImagePlayground(genmoji: true)
            }))
        }
        items.append(contentsOf: [
            BubblesAttachMenuView.Item(kind: .files, title: strings.Attachment_File, action: open(.file))
        ])
        if available.locationAndContact {
            items.append(contentsOf: [
                BubblesAttachMenuView.Item(kind: .location, title: strings.Attachment_Location, action: open(.location)),
                BubblesAttachMenuView.Item(kind: .contact, title: strings.Attachment_Contact, action: open(.contact))
            ])
        }
        if available.polls {
            items.append(BubblesAttachMenuView.Item(kind: .poll, title: strings.Attachment_Poll, action: open(.poll)))
        }
        items.append(
            BubblesAttachMenuView.Item(kind: .more, title: isRussian ? "Ещё" : "More", action: { [weak self] in
                self?.presentAttachmentMenu(subject: .default)
            })
        )
        if self.bubblesTakesInlineApps {
            for app in BubblesInlineApps.list {
                items.append(BubblesAttachMenuView.Item(icon: .app(app, photo: BubblesAttachMenuAppIcon.photo(app: app, context: self.context)), title: app.displayTitle(languageCode: lang), collapsesIntoButton: false, action: { [weak self] in
                    self?.bubblesStartInlineApp(app)
                }))
            }
        }

        let view = BubblesAttachMenuView(frame: self.view.bounds, isDark: presentationData.theme.overallDarkAppearance, items: BubblesAttachMenuOrder.sorted(items), anchor: anchor, anchorProvider: { [weak self] in
            return self?.chatDisplayNode.frameForAttachmentButton()
        }, setButtonHidden: { [weak self] hidden in
            self?.chatDisplayNode.bubblesSetAttachmentButtonHidden(hidden)
        }, textColor: presentationData.theme.list.itemPrimaryTextColor, onDismiss: { [weak self] in
            self?.bubblesAttachMenuView = nil
        })
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.bubblesAttachMenuView = view
        self.view.addSubview(view)
        // Only now: the menu took the button's place with the keyboard still up, and follows it as the keyboard hides.
        self.chatDisplayNode.dismissInput()
    }
}
