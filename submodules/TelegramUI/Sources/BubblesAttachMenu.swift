import Foundation
import UIKit
import Display
import TelegramPresentationData
import AttachmentUI

/// Bubbles: the "+" menu as Messages has it: a glass panel with a column of round icons and their names rises from
/// the button over the chat. Each item opens what Telegram's attachment sheet has for it; "More" opens the whole sheet.
final class BubblesAttachMenuView: UIView, UIGestureRecognizerDelegate {
    struct Item {
        let symbol: String
        let color: UIColor
        let title: String
        let action: () -> Void
    }

    private let panelView: UIVisualEffectView
    /// Holds the panel and follows the "+" button: opened with the keyboard up, the composer slides down as the
    /// keyboard hides, and the menu must ride along instead of hanging where the button was.
    private let trackingView = UIView()
    private var displayLink: CADisplayLink?
    private var rowViews: [UIView] = []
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

        // Proportions of the Messages "+" menu (iOS 26): a wide panel from near the screen's left edge whose bottom
        // meets the bottom of the "+" button, 36pt icons, 66pt rows, large regular titles.
        let sideInset: CGFloat = 10.0
        let iconSize: CGFloat = 36.0
        let horizontalInset: CGFloat = 36.0
        let verticalInset: CGFloat = 20.0
        let titleSpacing: CGFloat = 27.0
        let titleFont = UIFont.systemFont(ofSize: 25.0, weight: .regular)
        let buttonBottom = anchor.maxY - 4.0
        // Sized for the screen, not for where the button is now: with the keyboard up the button is high and about to
        // slide down, and the panel rides along with it.
        let rowHeight = max(48.0, min(66.0, floor((frame.height * 0.6 - verticalInset * 2.0) / CGFloat(max(1, items.count)))))
        let panelWidth = min(frame.width - sideInset * 2.0, 320.0)
        let panelHeight = verticalInset * 2.0 + rowHeight * CGFloat(items.count)
        let panelX = min(sideInset, anchor.minX)
        let panelFrame = CGRect(x: panelX, y: buttonBottom - panelHeight, width: panelWidth, height: panelHeight)

        self.panelView.frame = panelFrame
        self.panelView.layer.cornerRadius = 40.0
        self.panelView.layer.cornerCurve = .continuous
        self.panelView.clipsToBounds = true
        self.trackingView.addSubview(self.panelView)

        // The rows sit in a container pinned to the panel's bottom-left corner, so they stay put while the panel
        // grows out of the button (and shrinks back into it) around them.
        self.rowsContainer.frame = CGRect(origin: .zero, size: panelFrame.size)
        self.rowsContainer.autoresizingMask = [.flexibleTopMargin, .flexibleRightMargin]
        self.panelView.contentView.addSubview(self.rowsContainer)

        for (index, item) in items.enumerated() {
            let row = BubblesAttachMenuRow(item: item, iconSize: iconSize, titleSpacing: titleSpacing, titleFont: titleFont, textColor: textColor, action: { [weak self] in
                self?.dismiss(completion: item.action)
            })
            row.frame = CGRect(x: horizontalInset, y: verticalInset + rowHeight * CGFloat(index), width: panelWidth - horizontalInset - 16.0, height: rowHeight)
            row.tag = index
            self.rowsContainer.addSubview(row)
            self.rowViews.append(row)
        }

        // The "+" button itself becomes the panel: the glass starts as the button's circle, in its place (the real
        // button hides meanwhile), and stretches up and right into the menu, its "+" fading as the rows appear.
        let buttonFrame = anchor.insetBy(dx: 0.0, dy: 4.0)
        self.panelFinalFrame = panelFrame
        self.panelView.effect = self.panelEffect
        self.panelView.frame = buttonFrame
        self.panelView.layer.cornerRadius = buttonFrame.height * 0.5

        self.plusIconView.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20.0, weight: .medium))
        self.plusIconView.tintColor = textColor
        self.plusIconView.contentMode = .center
        self.plusIconView.frame = CGRect(origin: .zero, size: buttonFrame.size)
        self.plusIconView.autoresizingMask = [.flexibleTopMargin, .flexibleRightMargin]
        self.panelView.contentView.addSubview(self.plusIconView)

        for row in self.rowViews {
            row.alpha = 0.0
        }
        UIView.animate(withDuration: 0.5, delay: 0.0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
            self.panelView.frame = panelFrame
            self.panelView.layer.cornerRadius = 40.0
        })
        UIView.animate(withDuration: 0.15, delay: 0.0, options: [.allowUserInteraction], animations: {
            self.plusIconView.alpha = 0.0
        })
        for (i, row) in self.rowViews.reversed().enumerated() {
            UIView.animate(withDuration: 0.22, delay: 0.06 + Double(i) * 0.02, options: [.allowUserInteraction], animations: {
                row.alpha = 1.0
            })
        }

        setButtonHidden(true)
        self.initialAnchor = anchor
        self.lastAnchor = anchor
        self.anchorProvider = anchorProvider
        let link = CADisplayLink(target: BubblesAttachMenuDisplayLinkTarget(self), selector: #selector(BubblesAttachMenuDisplayLinkTarget.tick))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    deinit {
        self.displayLink?.invalidate()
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

    private let rowsContainer = UIView()
    private let plusIconView = UIImageView()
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

    func dismiss(completion: (() -> Void)?) {
        if self.isDismissing {
            return
        }
        self.isDismissing = true
        self.isUserInteractionEnabled = false
        // Back into the button: where it is now, in the tracking view's space (which is moved by the vertical offset).
        var buttonFrame = self.initialAnchor ?? self.panelFinalFrame
        if let current = self.anchorProvider?() ?? self.lastAnchor {
            buttonFrame = CGRect(x: current.minX, y: current.minY - self.trackingView.transform.ty, width: current.width, height: current.height)
        }
        buttonFrame = buttonFrame.insetBy(dx: 0.0, dy: 4.0)
        UIView.animate(withDuration: 0.12, animations: {
            for row in self.rowViews {
                row.alpha = 0.0
            }
        })
        UIView.animate(withDuration: 0.2, delay: 0.12, options: [], animations: {
            self.plusIconView.alpha = 1.0
        })
        UIView.animate(withDuration: 0.4, delay: 0.0, usingSpringWithDamping: 1.0, initialSpringVelocity: 0.0, options: [.beginFromCurrentState], animations: {
            self.panelView.frame = buttonFrame
            self.panelView.layer.cornerRadius = buttonFrame.height * 0.5
        }, completion: { _ in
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

/// CADisplayLink retains its target; this one holds the menu weakly so the link never keeps it alive.
private final class BubblesAttachMenuDisplayLinkTarget: NSObject {
    private weak var menu: BubblesAttachMenuView?

    init(_ menu: BubblesAttachMenuView) {
        self.menu = menu
    }

    @objc func tick() {
        self.menu?.trackAnchor()
    }
}

private final class BubblesAttachMenuRow: UIControl {
    private let iconBackground = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let action: () -> Void
    private let iconSize: CGFloat
    private let titleSpacing: CGFloat

    init(item: BubblesAttachMenuView.Item, iconSize: CGFloat, titleSpacing: CGFloat, titleFont: UIFont, textColor: UIColor, action: @escaping () -> Void) {
        self.action = action
        self.iconSize = iconSize
        self.titleSpacing = titleSpacing
        super.init(frame: .zero)

        self.iconBackground.backgroundColor = item.color
        self.iconBackground.layer.cornerRadius = iconSize * 0.5
        self.iconBackground.isUserInteractionEnabled = false
        self.addSubview(self.iconBackground)

        self.iconView.image = UIImage(systemName: item.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16.0, weight: .semibold))
        self.iconView.tintColor = .white
        self.iconView.contentMode = .center
        self.iconBackground.addSubview(self.iconView)

        self.titleLabel.text = item.title
        self.titleLabel.font = titleFont
        self.titleLabel.textColor = textColor
        self.addSubview(self.titleLabel)

        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let iconFrame = CGRect(x: 0.0, y: floor((self.bounds.height - self.iconSize) * 0.5), width: self.iconSize, height: self.iconSize)
        self.iconBackground.frame = iconFrame
        self.iconView.frame = CGRect(origin: .zero, size: iconFrame.size)
        let labelX = iconFrame.maxX + self.titleSpacing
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

        let items: [BubblesAttachMenuView.Item] = [
            BubblesAttachMenuView.Item(symbol: "camera.fill", color: UIColor(rgb: 0x8e8e93), title: isRussian ? "Камера" : "Camera", action: { [weak self] in
                self?.openCamera(entry: .placeholder)
            }),
            BubblesAttachMenuView.Item(symbol: "photo.on.rectangle", color: UIColor(rgb: 0x3478f6), title: strings.Attachment_Gallery, action: open(.gallery)),
            BubblesAttachMenuView.Item(symbol: "doc.fill", color: UIColor(rgb: 0x5ac8fa), title: strings.Attachment_File, action: open(.file)),
            BubblesAttachMenuView.Item(symbol: "location.fill", color: UIColor(rgb: 0x34c759), title: strings.Attachment_Location, action: open(.location)),
            BubblesAttachMenuView.Item(symbol: "person.crop.circle.fill", color: UIColor(rgb: 0xff9500), title: strings.Attachment_Contact, action: open(.contact)),
            BubblesAttachMenuView.Item(symbol: "chart.bar.fill", color: UIColor(rgb: 0xffcc00), title: strings.Attachment_Poll, action: open(.poll)),
            BubblesAttachMenuView.Item(symbol: "ellipsis", color: UIColor(rgb: 0x636366), title: isRussian ? "Ещё" : "More", action: { [weak self] in
                self?.presentAttachmentMenu(subject: .default)
            })
        ]

        let view = BubblesAttachMenuView(frame: self.view.bounds, isDark: presentationData.theme.overallDarkAppearance, items: items, anchor: anchor, anchorProvider: { [weak self] in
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
