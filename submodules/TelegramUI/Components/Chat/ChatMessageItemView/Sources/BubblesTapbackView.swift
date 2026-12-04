import Foundation
import UIKit
import Display
import TelegramCore
import ContextUI

/// Bubbles: the Messages tapback — a small bubble of reaction emoji riding on a message's top corner, ringed in the
/// chat's background, with a two-dot tail towards the message.
final class BubblesTapbackView: UIView {
    let containerView: ContextExtractedContentContainingView
    private let ringView = UIView()
    private let fillView = UIView()
    private let tailRingViews: [UIView] = [UIView(), UIView()]
    private let tailFillViews: [UIView] = [UIView(), UIView()]
    private let label = UILabel()
    var action: (() -> Void)?

    var targetView: UIView {
        return self.label
    }

    static let height: CGFloat = 32.0
    static let tailWidth: CGFloat = 8.0
    private static let ring: CGFloat = 2.5

    override init(frame: CGRect) {
        self.containerView = ContextExtractedContentContainingView()
        super.init(frame: frame)

        self.addSubview(self.containerView)
        let content = self.containerView.contentView
        for view in self.tailRingViews {
            content.addSubview(view)
        }
        content.addSubview(self.ringView)
        for view in self.tailFillViews {
            content.addSubview(view)
        }
        content.addSubview(self.fillView)
        self.fillView.addSubview(self.label)
        self.label.textAlignment = .center

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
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

    private static func symbol(for reaction: MessageReaction.Reaction) -> String {
        switch reaction {
        case let .builtin(value):
            return value
        case .stars:
            return "⭐️"
        case .custom:
            return "✨"
        }
    }

    /// Lays the tapback out and returns its size, tail included.
    func update(reactions: [MessageReaction], fillColor: UIColor, strokeColor: UIColor, textColor: UIColor, incoming: Bool) -> CGSize {
        let sorted = reactions.sorted(by: { lhs, rhs in
            if lhs.isSelected != rhs.isSelected {
                return lhs.isSelected
            }
            return lhs.count > rhs.count
        })
        var symbols: [String] = []
        for reaction in sorted.prefix(3) {
            let symbol = BubblesTapbackView.symbol(for: reaction.value)
            if !symbols.contains(symbol) {
                symbols.append(symbol)
            }
        }
        let totalCount = reactions.reduce(0, { $0 + Int($1.count) })
        let text = NSMutableAttributedString(string: symbols.joined(separator: " "), attributes: [.font: UIFont.systemFont(ofSize: 17.0)])
        if totalCount > 1 {
            text.append(NSAttributedString(string: " \(totalCount)", attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .semibold), .foregroundColor: textColor]))
        }
        self.label.attributedText = text
        let textSize = self.label.sizeThatFits(CGSize(width: 200.0, height: 30.0))

        let height = BubblesTapbackView.height
        let pillWidth = max(height + 8.0, ceil(textSize.width) + 20.0)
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
        self.label.frame = CGRect(x: floor((pillWidth - textSize.width) / 2.0), y: floor((height - textSize.height) / 2.0), width: ceil(textSize.width), height: ceil(textSize.height))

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
        return size
    }
}
