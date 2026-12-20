import Foundation
import UIKit
import Display
import TelegramCore
import ContextUI
import AccountContext
import TextFormat
import EmojiTextAttachmentView
import AsyncDisplayKit
import WallpaperBackgroundNode

/// Bubbles: the Messages tapback — a small bubble of reaction emoji riding on a message's top corner, a circle for one
/// reaction, with a two-dot tail towards the message and no ring. It is solid: your own reaction in your bubbles' colour,
/// someone else's in Messages' gray.
final class BubblesTapbackView: UIView {
    let containerView: ContextExtractedContentContainingView
    private let frostedView = UIView()
    private let frostedMask = CAShapeLayer()
    private let frostedTintView = UIView()
    private var frostedBackground: UIVisualEffectView?
    private let ringView = UIView()
    private let fillView = UIView()
    private let tailRingViews: [UIView] = [UIView(), UIView()]
    private let tailFillViews: [UIView] = [UIView(), UIView()]
    private let itemsView = UIView()
    private var textLabels: [UILabel] = []
    private let countLabel = UILabel()
    private var customLayers: [Int64: InlineStickerItemLayer] = [:]
    var action: (() -> Void)?

    var targetView: UIView {
        return self.itemsView
    }

    private enum Item: Equatable {
        case text(String)
        case custom(Int64)
    }

    static let height: CGFloat = 32.0
    static let tailWidth: CGFloat = 8.0
    /// How far the tapback comes down over the bubble's corner, as in Messages.
    static let bubbleOverlap: CGFloat = 8.0
    private static let ring: CGFloat = 2.5

    override init(frame: CGRect) {
        self.containerView = ContextExtractedContentContainingView()
        super.init(frame: frame)

        self.addSubview(self.containerView)
        let content = self.containerView.contentView
        self.frostedView.isUserInteractionEnabled = false
        self.frostedView.isHidden = true
        self.frostedView.layer.mask = self.frostedMask
        self.frostedView.addSubview(self.frostedTintView)
        content.addSubview(self.frostedView)
        for view in self.tailRingViews {
            content.addSubview(view)
        }
        content.addSubview(self.ringView)
        for view in self.tailFillViews {
            content.addSubview(view)
        }
        content.addSubview(self.fillView)
        self.fillView.addSubview(self.itemsView)
        self.itemsView.isUserInteractionEnabled = false
        self.itemsView.addSubview(self.countLabel)

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
        // Bubbles: holding the tapback lists every reaction and who left it.
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressed(_:)))
        longPress.minimumPressDuration = 0.35
        // The message's own gestures (its context menu, the list's) would otherwise keep it from beginning.
        longPress.delegate = self
        self.addGestureRecognizer(longPress)
    }

    var longPressAction: (() -> Void)?

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        if case .began = recognizer.state {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            self.longPressAction?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action?()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return self.bounds.insetBy(dx: -4.0, dy: -4.0).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        return self.point(inside: point, with: event) ? self : nil
    }

    private static func item(for reaction: MessageReaction.Reaction) -> Item {
        switch reaction {
        case let .builtin(value):
            return .text(value)
        case .stars:
            return .text("⭐️")
        case let .custom(fileId):
            // Premium emoji: drawn live, as in a message's text.
            return .custom(fileId)
        }
    }

    /// Over a wallpaper the tapback is a system material blurring what is behind it (the wallpaper's own portal can come
    /// up empty, and black, in some chats); false on a plain background, where the tapback is solid.
    func updateFrosted(hasWallpaper: Bool, isDark: Bool) -> Bool {
        guard hasWallpaper else {
            if let frostedBackground = self.frostedBackground {
                self.frostedBackground = nil
                frostedBackground.removeFromSuperview()
            }
            return false
        }
        let effect = UIBlurEffect(style: isDark ? .systemThinMaterialDark : .systemThinMaterialLight)
        if let frostedBackground = self.frostedBackground {
            frostedBackground.effect = effect
        } else {
            let frostedBackground = UIVisualEffectView(effect: effect)
            frostedBackground.isUserInteractionEnabled = false
            self.frostedBackground = frostedBackground
            self.frostedView.insertSubview(frostedBackground, at: 0)
        }
        return true
    }

    /// Lays the tapback out and returns its size, tail included. `frostedTint` colours the frosted background
    /// (`updateFrosted`), or is nil for a solid tapback in `fillColor`.
    func update(context: AccountContext, reactions: [MessageReaction], fillColor: UIColor, frostedTint: UIColor?, strokeColor: UIColor, textColor: UIColor, incoming: Bool) -> CGSize {
        let sorted = reactions.sorted(by: { lhs, rhs in
            if lhs.isSelected != rhs.isSelected {
                return lhs.isSelected
            }
            return lhs.count > rhs.count
        })
        var items: [Item] = []
        for reaction in sorted.prefix(3) {
            let item = BubblesTapbackView.item(for: reaction.value)
            if !items.contains(item) {
                items.append(item)
            }
        }
        let totalCount = reactions.reduce(0, { $0 + Int($1.count) })

        // Lay the symbols out in a row: emoji as text, premium emoji as their animation, the count after them.
        let emojiFont = UIFont.systemFont(ofSize: 17.0)
        let customSize: CGFloat = 21.0
        let spacing: CGFloat = 3.0
        var textIndex = 0
        var usedCustom = Set<Int64>()
        var frames: [(view: UIView?, layer: CALayer?, size: CGSize)] = []
        for item in items {
            switch item {
            case let .text(value):
                let label: UILabel
                if textIndex < self.textLabels.count {
                    label = self.textLabels[textIndex]
                } else {
                    label = UILabel()
                    self.textLabels.append(label)
                    self.itemsView.addSubview(label)
                }
                textIndex += 1
                label.attributedText = NSAttributedString(string: value, attributes: [.font: emojiFont])
                let size = label.sizeThatFits(CGSize(width: 60.0, height: 30.0))
                frames.append((label, nil, CGSize(width: ceil(size.width), height: ceil(size.height))))
            case let .custom(fileId):
                usedCustom.insert(fileId)
                let layer: InlineStickerItemLayer
                if let current = self.customLayers[fileId] {
                    layer = current
                } else {
                    layer = InlineStickerItemLayer(context: context, userLocation: .other, attemptSynchronousLoad: false, emoji: ChatTextInputTextCustomEmojiAttribute(interactivelySelectedFromPackId: nil, fileId: fileId, file: nil, custom: nil), file: nil, cache: context.animationCache, renderer: context.animationRenderer, placeholderColor: textColor.withAlphaComponent(0.15), pointSize: CGSize(width: customSize * 2.0, height: customSize * 2.0))
                    self.customLayers[fileId] = layer
                    self.itemsView.layer.addSublayer(layer)
                }
                layer.isVisibleForAnimations = context.sharedContext.energyUsageSettings.loopEmoji
                frames.append((nil, layer, CGSize(width: customSize, height: customSize)))
            }
        }
        while self.textLabels.count > textIndex {
            self.textLabels.removeLast().removeFromSuperview()
        }
        for (fileId, layer) in self.customLayers where !usedCustom.contains(fileId) {
            layer.removeFromSuperlayer()
            self.customLayers.removeValue(forKey: fileId)
        }

        var countSize = CGSize()
        if totalCount > 1 {
            self.countLabel.isHidden = false
            self.countLabel.attributedText = NSAttributedString(string: "\(totalCount)", attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .semibold), .foregroundColor: textColor])
            let size = self.countLabel.sizeThatFits(CGSize(width: 60.0, height: 30.0))
            countSize = CGSize(width: ceil(size.width), height: ceil(size.height))
        } else {
            self.countLabel.isHidden = true
        }

        var rowWidth: CGFloat = 0.0
        var rowHeight: CGFloat = 0.0
        for (i, entry) in frames.enumerated() {
            rowWidth += entry.size.width + (i == 0 ? 0.0 : spacing)
            rowHeight = max(rowHeight, entry.size.height)
        }
        if countSize.width > 0.0 {
            rowWidth += 4.0 + countSize.width
            rowHeight = max(rowHeight, countSize.height)
        }
        var x: CGFloat = 0.0
        for (i, entry) in frames.enumerated() {
            if i != 0 {
                x += spacing
            }
            let frame = CGRect(x: x, y: floor((rowHeight - entry.size.height) / 2.0), width: entry.size.width, height: entry.size.height)
            entry.view?.frame = frame
            entry.layer?.frame = frame
            x += entry.size.width
        }
        if countSize.width > 0.0 {
            self.countLabel.frame = CGRect(x: x + 4.0, y: floor((rowHeight - countSize.height) / 2.0), width: countSize.width, height: countSize.height)
        }
        let textSize = CGSize(width: rowWidth, height: rowHeight)

        let height = BubblesTapbackView.height
        // One reaction is a circle, as in Messages; more, or a count, make a pill.
        let pillWidth: CGFloat
        if frames.count == 1 && countSize.width.isZero {
            pillWidth = height
        } else {
            pillWidth = max(height + 8.0, ceil(textSize.width) + 20.0)
        }
        let ring = BubblesTapbackView.ring
        let tailBig: CGFloat = BubblesTapbackView.tailWidth
        let tailSmall: CGFloat = 4.0
        let size = CGSize(width: pillWidth + tailBig, height: height + tailBig)

        let pillX: CGFloat = incoming ? tailBig : 0.0
        let pillFrame = CGRect(x: pillX, y: 0.0, width: pillWidth, height: height)

        self.containerView.frame = CGRect(origin: .zero, size: size)
        self.containerView.contentView.frame = CGRect(origin: .zero, size: size)
        self.containerView.contentRect = CGRect(origin: .zero, size: size)

        self.fillView.frame = pillFrame
        self.fillView.layer.cornerRadius = height / 2.0
        self.fillView.backgroundColor = fillColor
        self.ringView.frame = pillFrame.insetBy(dx: -ring, dy: -ring)
        self.ringView.layer.cornerRadius = height / 2.0 + ring
        self.ringView.backgroundColor = strokeColor
        self.itemsView.frame = CGRect(x: floor((pillWidth - textSize.width) / 2.0), y: floor((height - textSize.height) / 2.0), width: ceil(textSize.width), height: ceil(textSize.height))

        // The tail: a dot under the pill's inner corner, a smaller one past it, towards the message.
        let bigCenter = CGPoint(x: incoming ? pillFrame.minX + 3.0 : pillFrame.maxX - 3.0, y: pillFrame.maxY - 1.0)
        let smallCenter = CGPoint(x: incoming ? bigCenter.x - 4.0 : bigCenter.x + 4.0, y: bigCenter.y + 7.0)
        let centers = [bigCenter, smallCenter]
        let diameters = [tailBig, tailSmall]
        for i in 0 ..< 2 {
            let d = diameters[i]
            let fillFrame = CGRect(x: centers[i].x - d / 2.0, y: centers[i].y - d / 2.0, width: d, height: d)
            self.tailFillViews[i].frame = fillFrame
            self.tailFillViews[i].layer.cornerRadius = d / 2.0
            self.tailFillViews[i].backgroundColor = fillColor
            self.tailRingViews[i].frame = fillFrame.insetBy(dx: -ring, dy: -ring)
            self.tailRingViews[i].layer.cornerRadius = d / 2.0 + ring
            self.tailRingViews[i].backgroundColor = strokeColor
        }

        // No ring around it: on a plain background it is just its fill.
        let isFrosted = frostedTint != nil
        self.frostedView.isHidden = !isFrosted
        self.ringView.isHidden = true
        for view in self.tailRingViews {
            view.isHidden = true
        }
        for view in self.tailFillViews {
            view.isHidden = isFrosted
        }
        if let frostedTint {
            self.fillView.backgroundColor = .clear
            let frostedFrame = CGRect(origin: .zero, size: size).insetBy(dx: -tailBig, dy: -tailBig)
            let bounds = CGRect(origin: .zero, size: frostedFrame.size)
            self.frostedView.frame = frostedFrame
            self.frostedTintView.frame = bounds
            self.frostedTintView.backgroundColor = frostedTint
            self.frostedBackground?.frame = bounds
            let path = CGMutablePath()
            path.addPath(UIBezierPath(roundedRect: pillFrame, cornerRadius: height / 2.0).cgPath)
            for view in self.tailFillViews {
                path.addEllipse(in: view.frame)
            }
            var offset = CGAffineTransform(translationX: -frostedFrame.minX, y: -frostedFrame.minY)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.frostedMask.frame = bounds
            self.frostedMask.path = path.copy(using: &offset)
            CATransaction.commit()
        }
        return size
    }
}

extension BubblesTapbackView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}
