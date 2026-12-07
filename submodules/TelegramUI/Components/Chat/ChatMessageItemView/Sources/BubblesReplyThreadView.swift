import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore

/// Bubbles: a Messages reply thread — the message a reply answers, faded and smaller, above the reply, with a thin line
/// curving from it down to the reply's bubble.
final class BubblesReplyThreadView: UIView {
    private let ghostView = UIView()
    private let label = UILabel()
    /// A small preview of the original's photo or video, at the start of the faded original.
    let thumbnailNode = TransformImageNode()
    var thumbnailMediaId: EngineMedia.Id?
    private let lineLayer = CAShapeLayer()
    var action: (() -> Void)?

    static let ghostHeight: CGFloat = 26.0

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.lineLayer.fillColor = nil
        self.lineLayer.lineWidth = 1.5
        self.lineLayer.lineCap = .round
        self.layer.addSublayer(self.lineLayer)

        self.ghostView.layer.cornerRadius = BubblesReplyThreadView.ghostHeight / 2.0
        self.ghostView.layer.borderWidth = 1.0
        self.addSubview(self.ghostView)
        self.label.lineBreakMode = .byTruncatingTail
        self.ghostView.addSubview(self.label)
        self.thumbnailNode.view.layer.cornerRadius = 5.0
        self.thumbnailNode.view.clipsToBounds = true
        self.thumbnailNode.view.isHidden = true
        self.ghostView.addSubview(self.thumbnailNode.view)

        self.ghostView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action?()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // Only the faded original takes taps: the line and the space around it pass them to the message.
        let local = self.convert(point, to: self.ghostView)
        return self.ghostView.bounds.insetBy(dx: -4.0, dy: -4.0).contains(local) ? self.ghostView : nil
    }

    /// Lays the thread out in the parent's space, from the original's side and the reply bubble's frame.
    /// `gap` is the space between the original and the bubble; `minX`/`maxX` are how far the faded original may run.
    func update(text: String, thumbnailDimensions: CGSize? = nil, originalIncoming: Bool, replyIncoming: Bool, bubbleFrame: CGRect, gap: CGFloat, minX: CGFloat, maxX: CGFloat, fillColor: UIColor, textColor: UIColor, lineColor: UIColor) {
        self.label.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 14.0), .foregroundColor: textColor])
        let horizontalInset: CGFloat = 12.0
        let height = BubblesReplyThreadView.ghostHeight
        let thumbnailSide: CGFloat = height - 6.0
        let leadingInset: CGFloat = thumbnailDimensions != nil ? 3.0 + thumbnailSide + 6.0 : horizontalInset
        let maxWidth = max(60.0, min(maxX - minX, (maxX - minX) * 0.75))
        let textSize = self.label.sizeThatFits(CGSize(width: maxWidth - horizontalInset - leadingInset, height: 20.0))
        let ghostWidth = min(maxWidth, ceil(textSize.width) + horizontalInset + leadingInset)
        let ghostY = bubbleFrame.minY - gap - height
        let ghostX = originalIncoming ? minX : maxX - ghostWidth
        let ghostFrame = CGRect(x: ghostX, y: ghostY, width: ghostWidth, height: height)

        let bounds = ghostFrame.union(bubbleFrame)
        self.frame = bounds
        self.ghostView.frame = ghostFrame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        self.ghostView.backgroundColor = fillColor
        self.ghostView.layer.borderColor = lineColor.cgColor
        self.label.frame = CGRect(x: leadingInset, y: floor((height - ceil(textSize.height)) / 2.0), width: ghostWidth - horizontalInset - leadingInset, height: ceil(textSize.height))
        if let dimensions = thumbnailDimensions, dimensions.width > 0.0, dimensions.height > 0.0 {
            let side = CGSize(width: thumbnailSide, height: thumbnailSide)
            self.thumbnailNode.view.isHidden = false
            self.thumbnailNode.frame = CGRect(x: 3.0, y: 3.0, width: thumbnailSide, height: thumbnailSide)
            self.thumbnailNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: dimensions.aspectFilled(side), boundingSize: side, intrinsicInsets: UIEdgeInsets()))()
            self.ghostView.layer.cornerRadius = 8.0
        } else {
            self.thumbnailNode.view.isHidden = true
            self.ghostView.layer.cornerRadius = height / 2.0
        }

        // The line: from under the original's inner end down to the reply's top, on the reply's side.
        let ghost = self.ghostView.frame
        let bubble = bubbleFrame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        let startX = originalIncoming ? ghost.minX + 18.0 : ghost.maxX - 18.0
        let endX = replyIncoming ? bubble.minX + 22.0 : bubble.maxX - 22.0
        let start = CGPoint(x: startX, y: ghost.maxY)
        let end = CGPoint(x: endX, y: bubble.minY)
        // Down from the original, across, and down into the reply, with rounded elbows.
        let path = UIBezierPath()
        path.move(to: start)
        let midY = floor((start.y + end.y) / 2.0)
        let dx = end.x - start.x
        let r = min(6.0, abs(dx) / 2.0, (end.y - start.y) / 2.0)
        if abs(dx) < 1.0 || r < 1.0 {
            path.addLine(to: end)
        } else {
            let sign: CGFloat = dx > 0.0 ? 1.0 : -1.0
            path.addLine(to: CGPoint(x: start.x, y: midY - r))
            path.addQuadCurve(to: CGPoint(x: start.x + sign * r, y: midY), controlPoint: CGPoint(x: start.x, y: midY))
            path.addLine(to: CGPoint(x: end.x - sign * r, y: midY))
            path.addQuadCurve(to: CGPoint(x: end.x, y: midY + r), controlPoint: CGPoint(x: end.x, y: midY))
            path.addLine(to: end)
        }
        self.lineLayer.frame = CGRect(origin: .zero, size: bounds.size)
        self.lineLayer.path = path.cgPath
        self.lineLayer.strokeColor = lineColor.cgColor
    }
}

/// The space between the faded original and the reply under it.
let bubblesReplyGap: CGFloat = 16.0
