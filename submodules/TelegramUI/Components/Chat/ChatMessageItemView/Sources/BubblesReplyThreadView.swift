import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import TextNodeWithEntities

/// Bubbles: a Messages reply in the conversation — the start of the message it answers, faded, above the reply, and a
/// line rising from the reply's corner on its tail side that bends into the faded original. Tapping either opens the
/// thread.
final class BubblesReplyThreadView: UIView {
    private let ghostView = UIView()
    /// The original's text, premium emoji included.
    let textNode = ImmediateTextNodeWithEntities()
    /// A small preview of the original's photo or video, at the start of the faded original.
    let thumbnailNode = TransformImageNode()
    var thumbnailMediaId: EngineMedia.Id?
    private let lineLayer = CAShapeLayer()
    var action: (() -> Void)?

    static let ghostHeight: CGFloat = 26.0

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.lineLayer.fillColor = nil
        self.lineLayer.lineWidth = 3.0
        self.lineLayer.lineCap = .round
        self.layer.addSublayer(self.lineLayer)

        self.ghostView.layer.cornerRadius = BubblesReplyThreadView.ghostHeight / 2.0
        self.ghostView.layer.cornerCurve = .continuous
        self.addSubview(self.ghostView)
        self.textNode.maximumNumberOfLines = 1
        self.textNode.truncationType = .end
        self.textNode.displaysAsynchronously = false
        self.textNode.isUserInteractionEnabled = false
        self.ghostView.addSubnode(self.textNode)
        self.thumbnailNode.view.layer.cornerRadius = 5.0
        self.thumbnailNode.view.clipsToBounds = true
        self.thumbnailNode.view.isHidden = true
        self.ghostView.addSubview(self.thumbnailNode.view)

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.action?()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // The faded original and the line take taps; the reply's bubble under them keeps its own.
        if self.ghostView.frame.insetBy(dx: -4.0, dy: -4.0).contains(point) {
            return true
        }
        return self.lineLayer.path.flatMap { $0.boundingBox.insetBy(dx: -10.0, dy: -6.0).contains(point) } ?? false
    }

    /// Lays the thread out in the parent's space above `bubbleFrame` (the reply's bubble). `gap` is the space between
    /// the faded original and the bubble; the original runs no further than `minX`...`maxX`.
    func update(text: NSAttributedString, textArguments: TextNodeWithEntities.Arguments?, thumbnailDimensions: CGSize?, originalIncoming: Bool, replyIncoming: Bool, bubbleFrame: CGRect, gap: CGFloat, minX: CGFloat, maxX: CGFloat, fillColor: UIColor, textColor: UIColor, lineColor: UIColor) {
        self.textNode.attributedText = text
        self.textNode.arguments = textArguments
        self.textNode.visibility = true
        let height = BubblesReplyThreadView.ghostHeight
        let horizontalInset: CGFloat = 12.0
        let thumbnailSide: CGFloat = height - 6.0
        let leadingInset: CGFloat = thumbnailDimensions != nil ? 3.0 + thumbnailSide + 6.0 : horizontalInset

        // The line's upright, on the reply's tail side, and the original just past its bend.
        let lineX = replyIncoming ? bubbleFrame.minX + 14.0 : bubbleFrame.maxX - 14.0
        let radius: CGFloat = 9.0
        let ghostSpacing: CGFloat = radius + 3.0
        let available = replyIncoming ? maxX - (lineX + ghostSpacing) : (lineX - ghostSpacing) - minX
        let maxWidth = max(60.0, min(available, 260.0))
        let textSize = self.textNode.updateLayout(CGSize(width: maxWidth - horizontalInset - leadingInset, height: 20.0))
        let ghostWidth = min(maxWidth, ceil(textSize.width) + horizontalInset + leadingInset)
        let ghostY = bubbleFrame.minY - gap - height
        let ghostX = replyIncoming ? lineX + ghostSpacing : lineX - ghostSpacing - ghostWidth
        let ghostFrame = CGRect(x: ghostX, y: ghostY, width: ghostWidth, height: height)

        let lineTop = CGRect(x: lineX - 2.0, y: ghostFrame.midY - 2.0, width: 4.0, height: 4.0)
        let bounds = ghostFrame.union(lineTop).union(CGRect(x: lineX - 2.0, y: bubbleFrame.minY - 3.0, width: 4.0, height: 1.0))
        self.frame = bounds
        self.ghostView.frame = ghostFrame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        self.ghostView.backgroundColor = fillColor
        self.textNode.frame = CGRect(x: leadingInset, y: floor((height - ceil(textSize.height)) / 2.0), width: ceil(textSize.width), height: ceil(textSize.height))
        if let dimensions = thumbnailDimensions, dimensions.width > 0.0, dimensions.height > 0.0 {
            let side = CGSize(width: thumbnailSide, height: thumbnailSide)
            self.thumbnailNode.view.isHidden = false
            self.thumbnailNode.frame = CGRect(x: 3.0, y: 3.0, width: thumbnailSide, height: thumbnailSide)
            self.thumbnailNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: dimensions.aspectFilled(side), boundingSize: side, intrinsicInsets: UIEdgeInsets()))()
            // A pill with a picture too: the picture is a circle inside its round end.
            self.thumbnailNode.view.layer.cornerRadius = thumbnailSide / 2.0
            self.ghostView.layer.cornerRadius = height / 2.0
        } else {
            self.thumbnailNode.view.isHidden = true
            self.ghostView.layer.cornerRadius = height / 2.0
        }

        // Up from just over the reply's top, round the bend, and into the faded original's side.
        let ghost = self.ghostView.frame
        let x = lineX - bounds.minX
        let bottom = bubbleFrame.minY - 3.0 - bounds.minY
        let midY = ghost.midY
        let path = UIBezierPath()
        path.move(to: CGPoint(x: x, y: bottom))
        path.addLine(to: CGPoint(x: x, y: midY + radius))
        if replyIncoming {
            path.addQuadCurve(to: CGPoint(x: x + radius, y: midY), controlPoint: CGPoint(x: x, y: midY))
            path.addLine(to: CGPoint(x: ghost.minX - 1.0, y: midY))
        } else {
            path.addQuadCurve(to: CGPoint(x: x - radius, y: midY), controlPoint: CGPoint(x: x, y: midY))
            path.addLine(to: CGPoint(x: ghost.maxX + 1.0, y: midY))
        }
        self.lineLayer.frame = CGRect(origin: .zero, size: bounds.size)
        self.lineLayer.path = path.cgPath
        self.lineLayer.strokeColor = lineColor.cgColor
    }
}

/// The space between the faded original and the reply under it.
public let bubblesReplyGap: CGFloat = 8.0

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

    private var backgroundView: UIVisualEffectView?

    /// Lays the label out under `anchorFrame`, on the left for an incoming message and on the right for one's own. With
    /// `overlay` it sits inside `anchorFrame` instead, at its bottom left, as a white label on a dark blurred capsule: a
    /// photo or video without a caption carries its count on the picture (Messages).
    private(set) var isOverlay = false

    /// Recolours the count for what lies under it, with a shadow of the opposite brightness (not on a picture, where
    /// it has its own capsule).
    func applyBareStyle(color: UIColor, shadow: UIColor?) {
        guard !self.isOverlay else {
            return
        }
        if let text = self.label.attributedText, text.length > 0 {
            let updated = NSMutableAttributedString(attributedString: text)
            updated.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: updated.length))
            self.label.attributedText = updated
        }
        self.chevron.tintColor = color
        bubblesApplyBareShadow(to: self.layer, color: shadow)
    }

    func update(text: String, incoming: Bool, anchorFrame: CGRect, color: UIColor, overlay: Bool = false) {
        self.isOverlay = overlay
        let color = overlay ? UIColor.white : color
        self.label.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 13.0, weight: overlay ? .semibold : .medium), .foregroundColor: color])
        let config = UIImage.SymbolConfiguration(pointSize: 10.0, weight: .semibold)
        self.chevron.image = UIImage(systemName: "chevron.right", withConfiguration: config)?.withRenderingMode(.alwaysTemplate)
        self.chevron.tintColor = color
        let textSize = self.label.sizeThatFits(CGSize(width: 240.0, height: 20.0))
        let chevronWidth: CGFloat = 8.0
        let spacing: CGFloat = 5.0
        let contentSize = CGSize(width: ceil(textSize.width) + spacing + chevronWidth, height: ceil(textSize.height))
        if overlay {
            let padding = UIEdgeInsets(top: 4.0, left: 10.0, bottom: 4.0, right: 9.0)
            let size = CGSize(width: contentSize.width + padding.left + padding.right, height: contentSize.height + padding.top + padding.bottom)
            let backgroundView: UIVisualEffectView
            if let current = self.backgroundView {
                backgroundView = current
            } else {
                backgroundView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
                backgroundView.clipsToBounds = true
                backgroundView.isUserInteractionEnabled = false
                self.insertSubview(backgroundView, at: 0)
                self.backgroundView = backgroundView
            }
            backgroundView.frame = CGRect(origin: .zero, size: size)
            backgroundView.layer.cornerRadius = size.height / 2.0
            self.label.frame = CGRect(origin: CGPoint(x: padding.left, y: padding.top), size: CGSize(width: ceil(textSize.width), height: contentSize.height))
            self.chevron.frame = CGRect(x: size.width - padding.right - chevronWidth, y: padding.top, width: chevronWidth, height: contentSize.height)
            let inset: CGFloat = 8.0
            self.frame = CGRect(origin: CGPoint(x: anchorFrame.minX + inset, y: anchorFrame.maxY - inset - size.height), size: size)
        } else {
            if let backgroundView = self.backgroundView {
                self.backgroundView = nil
                backgroundView.removeFromSuperview()
            }
            self.label.frame = CGRect(origin: .zero, size: CGSize(width: ceil(textSize.width), height: contentSize.height))
            self.chevron.frame = CGRect(x: contentSize.width - chevronWidth, y: 0.0, width: chevronWidth, height: contentSize.height)
            let x = incoming ? anchorFrame.minX + 12.0 : anchorFrame.maxX - contentSize.width - 8.0
            self.frame = CGRect(origin: CGPoint(x: x, y: anchorFrame.maxY + 3.0), size: contentSize)
        }
    }
}

/// Bubbles: the soft shadow under text drawn straight on the wallpaper, or none.
func bubblesApplyBareShadow(to layer: CALayer, color: UIColor?) {
    if let color {
        layer.shadowColor = color.cgColor
        layer.shadowOffset = .zero
        layer.shadowRadius = 2.5
        layer.shadowOpacity = 1.0
    } else if layer.shadowOpacity != 0.0 {
        layer.shadowOpacity = 0.0
    }
}

/// Bubbles: the shadow under white (or coloured) text on a photo: dense and dark over a light part, so the text keeps
/// its edge, and a soft one over a dark part.
///
/// Dark text on a light part (a name in the light theme) glows light instead: a dark halo only smudges it.
public func bubblesApplyBareHalo(to layer: CALayer, onLight: Bool, textColor: UIColor? = nil) {
    let glows = onLight && (textColor.map { $0.lightness < 0.55 } ?? false)
    layer.shadowColor = (glows ? UIColor.white : UIColor.black).cgColor
    layer.shadowOffset = .zero
    layer.shadowRadius = onLight ? 3.5 : 2.5
    layer.shadowOpacity = onLight ? 1.0 : 0.55
}
