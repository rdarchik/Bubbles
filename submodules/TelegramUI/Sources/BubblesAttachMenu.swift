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
    private var rowViews: [UIView] = []
    private let onDismiss: () -> Void
    private var isDismissing = false
    private let panelEffect: UIVisualEffect

    init(frame: CGRect, isDark: Bool, items: [Item], anchor: CGRect, textColor: UIColor, onDismiss: @escaping () -> Void) {
        if #available(iOS 26.0, *) {
            let glass = UIGlassEffect(style: .regular)
            glass.isInteractive = false
            self.panelEffect = glass
        } else {
            self.panelEffect = UIBlurEffect(style: isDark ? .systemThinMaterialDark : .systemThinMaterialLight)
        }
        self.panelView = UIVisualEffectView(effect: nil)
        self.onDismiss = onDismiss

        super.init(frame: frame)

        // A view that draws nothing gets no real touches: transparent contents make the whole screen catch the
        // dismissing tap while the chat stays fully visible.
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1.0, height: 1.0))
        self.layer.contents = renderer.image { _ in }.cgImage

        let tap = UITapGestureRecognizer(target: self, action: #selector(self.backgroundTapped))
        tap.delegate = self
        self.addGestureRecognizer(tap)

        let iconSize: CGFloat = 40.0
        let rowHeight: CGFloat = 52.0
        let inset: CGFloat = 10.0
        let titleFont = UIFont.systemFont(ofSize: 17.0, weight: .medium)
        var maxTitleWidth: CGFloat = 0.0
        for item in items {
            maxTitleWidth = max(maxTitleWidth, ceil((item.title as NSString).size(withAttributes: [.font: titleFont]).width))
        }
        let panelWidth = min(frame.width - 32.0, inset + iconSize + 12.0 + maxTitleWidth + 24.0)
        let panelHeight = inset * 2.0 + rowHeight * CGFloat(items.count)
        let panelX = max(16.0, anchor.minX)
        let panelFrame = CGRect(x: panelX, y: anchor.minY - 10.0 - panelHeight, width: panelWidth, height: panelHeight)

        self.panelView.frame = panelFrame
        self.panelView.layer.cornerRadius = 26.0
        self.panelView.layer.cornerCurve = .continuous
        self.panelView.clipsToBounds = true
        self.addSubview(self.panelView)

        for (index, item) in items.enumerated() {
            let row = BubblesAttachMenuRow(item: item, iconSize: iconSize, titleFont: titleFont, textColor: textColor, action: { [weak self] in
                self?.dismiss(completion: item.action)
            })
            row.frame = CGRect(x: inset, y: inset + rowHeight * CGFloat(index), width: panelWidth - inset * 2.0, height: rowHeight)
            row.tag = index
            self.panelView.contentView.addSubview(row)
            self.rowViews.append(row)
        }

        // The panel grows out of the "+" button: scaled down about its bottom-left corner, which sits over the button.
        let origin = CGPoint(x: anchor.midX, y: anchor.midY)
        let finalCenter = self.panelView.center
        self.panelView.center = CGPoint(x: origin.x + panelWidth * 0.5 * 0.2 - 4.0, y: origin.y - panelHeight * 0.5 * 0.2)
        self.panelView.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        for row in self.rowViews {
            row.alpha = 0.0
        }
        UIView.animate(withDuration: 0.45, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
            self.panelView.effect = self.panelEffect
            self.panelView.center = finalCenter
            self.panelView.transform = .identity
        })
        for (i, row) in self.rowViews.reversed().enumerated() {
            UIView.animate(withDuration: 0.25, delay: 0.05 + Double(i) * 0.02, options: [.allowUserInteraction], animations: {
                row.alpha = 1.0
            })
        }
        self.bubblesCollapsedPanelCenter = CGPoint(x: origin.x + panelWidth * 0.5 * 0.2 - 4.0, y: origin.y - panelHeight * 0.5 * 0.2)
    }

    private var bubblesCollapsedPanelCenter: CGPoint = .zero

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Touches on the panel belong to its rows; only the rest of the screen dismisses.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        return !self.panelView.frame.contains(touch.location(in: self))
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
        UIView.animate(withDuration: 0.12, animations: {
            for row in self.rowViews {
                row.alpha = 0.0
            }
        })
        UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseIn], animations: {
            self.panelView.effect = nil
            self.panelView.center = self.bubblesCollapsedPanelCenter
            self.panelView.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
        }, completion: { _ in
            self.removeFromSuperview()
            self.onDismiss()
        })
        // The chosen screen starts opening at once, over the closing menu.
        completion?()
    }
}

private final class BubblesAttachMenuRow: UIControl {
    private let iconBackground = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let action: () -> Void
    private let iconSize: CGFloat

    init(item: BubblesAttachMenuView.Item, iconSize: CGFloat, titleFont: UIFont, textColor: UIColor, action: @escaping () -> Void) {
        self.action = action
        self.iconSize = iconSize
        super.init(frame: .zero)

        self.iconBackground.backgroundColor = item.color
        self.iconBackground.layer.cornerRadius = iconSize * 0.5
        self.iconBackground.isUserInteractionEnabled = false
        self.addSubview(self.iconBackground)

        self.iconView.image = UIImage(systemName: item.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18.0, weight: .semibold))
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
        let labelX = iconFrame.maxX + 12.0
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

        self.chatDisplayNode.dismissInput()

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

        let view = BubblesAttachMenuView(frame: self.view.bounds, isDark: presentationData.theme.overallDarkAppearance, items: items, anchor: anchor, textColor: presentationData.theme.list.itemPrimaryTextColor, onDismiss: { [weak self] in
            self?.bubblesAttachMenuView = nil
        })
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.bubblesAttachMenuView = view
        self.view.addSubview(view)
    }
}
