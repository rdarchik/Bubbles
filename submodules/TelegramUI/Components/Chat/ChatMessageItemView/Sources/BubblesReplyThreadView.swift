import Foundation
import UIKit
import Display

/// Bubbles: the mark Messages puts above a reply in the conversation — a short line rising from the bubble's corner on
/// its tail side and bending towards the middle, as the end of a thread. Tapping it opens the thread.
final class BubblesReplyThreadView: UIView {
    private let lineLayer = CAShapeLayer()
    var action: (() -> Void)?

    static let hookWidth: CGFloat = 34.0
    static let hookHeight: CGFloat = 12.0

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.lineLayer.fillColor = nil
        self.lineLayer.lineWidth = 3.0
        self.lineLayer.lineCap = .round
        self.layer.addSublayer(self.lineLayer)

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action?()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // A thin line is hard to hit: the area around it takes taps too.
        return self.bounds.insetBy(dx: -10.0, dy: -10.0).contains(point)
    }

    /// Lays the mark out above `bubbleFrame` (in the parent's space), `gap` over its top, on the tail side.
    func update(incoming: Bool, bubbleFrame: CGRect, gap: CGFloat, lineColor: UIColor) {
        let width = BubblesReplyThreadView.hookWidth
        let height = BubblesReplyThreadView.hookHeight
        let inset: CGFloat = 14.0
        let x = incoming ? bubbleFrame.minX + inset : bubbleFrame.maxX - inset - width
        let frame = CGRect(x: x, y: bubbleFrame.minY - gap - height, width: width, height: height)
        self.frame = frame

        // Up from the bottom at the outer end, round the corner, then along towards the chat's middle.
        let lineWidth = self.lineLayer.lineWidth
        let half = lineWidth / 2.0
        let radius: CGFloat = height - lineWidth
        let path = UIBezierPath()
        if incoming {
            path.move(to: CGPoint(x: half, y: height - half))
            path.addLine(to: CGPoint(x: half, y: half + radius))
            path.addQuadCurve(to: CGPoint(x: half + radius, y: half), controlPoint: CGPoint(x: half, y: half))
            path.addLine(to: CGPoint(x: width - half, y: half))
        } else {
            path.move(to: CGPoint(x: width - half, y: height - half))
            path.addLine(to: CGPoint(x: width - half, y: half + radius))
            path.addQuadCurve(to: CGPoint(x: width - half - radius, y: half), controlPoint: CGPoint(x: width - half, y: half))
            path.addLine(to: CGPoint(x: half, y: half))
        }
        self.lineLayer.frame = CGRect(origin: .zero, size: frame.size)
        self.lineLayer.path = path.cgPath
        self.lineLayer.strokeColor = lineColor.cgColor
    }
}

/// The space between the thread mark and the reply's bubble.
let bubblesReplyGap: CGFloat = 4.0

/// Bubbles: "1 Reply ›" under a message others answered, on its own side; tapping it opens the thread.
final class BubblesReplyCountView: UIView {
    private let label = UILabel()
    private let chevron = UIImageView()
    var action: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.label)
        self.chevron.contentMode = .center
        self.addSubview(self.chevron)
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action?()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return self.bounds.insetBy(dx: -8.0, dy: -6.0).contains(point)
    }

    /// Lays the label out under `anchorFrame`, on the left for an incoming message and on the right for one's own.
    func update(text: String, incoming: Bool, anchorFrame: CGRect, color: UIColor) {
        self.label.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: .medium), .foregroundColor: color])
        let config = UIImage.SymbolConfiguration(pointSize: 10.0, weight: .semibold)
        self.chevron.image = UIImage(systemName: "chevron.right", withConfiguration: config)?.withRenderingMode(.alwaysTemplate)
        self.chevron.tintColor = color
        let textSize = self.label.sizeThatFits(CGSize(width: 240.0, height: 20.0))
        let chevronWidth: CGFloat = 8.0
        let spacing: CGFloat = 5.0
        let size = CGSize(width: ceil(textSize.width) + spacing + chevronWidth, height: ceil(textSize.height))
        self.label.frame = CGRect(origin: .zero, size: CGSize(width: ceil(textSize.width), height: size.height))
        self.chevron.frame = CGRect(x: size.width - chevronWidth, y: 0.0, width: chevronWidth, height: size.height)
        let x = incoming ? anchorFrame.minX + 12.0 : anchorFrame.maxX - size.width - 8.0
        self.frame = CGRect(origin: CGPoint(x: x, y: anchorFrame.maxY + 3.0), size: size)
    }
}
