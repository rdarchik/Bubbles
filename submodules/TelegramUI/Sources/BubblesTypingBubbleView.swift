import Foundation
import UIKit

/// Bubbles: the Messages typing indicator — a grey bubble at the foot of the chat, where the next message will
/// appear, with three dots that pulse in turn and a two-dot tail.
final class BubblesTypingBubbleView: UIView {
    static let size = CGSize(width: 62.0, height: 38.0)
    /// The room the bubble and its tail take below the newest message.
    static let inset: CGFloat = 48.0

    private let pillView = UIView()
    private let tailViews: [UIView] = [UIView(), UIView()]
    private let dots: [UIView] = [UIView(), UIView(), UIView()]

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        for view in self.tailViews {
            self.addSubview(view)
        }
        self.addSubview(self.pillView)
        for dot in self.dots {
            dot.layer.cornerRadius = 4.5
            self.pillView.addSubview(dot)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(fillColor: UIColor, dotColor: UIColor) {
        let size = BubblesTypingBubbleView.size
        self.pillView.frame = CGRect(x: 8.0, y: 0.0, width: size.width, height: size.height)
        self.pillView.layer.cornerRadius = size.height / 2.0
        self.pillView.backgroundColor = fillColor
        let dotSize: CGFloat = 9.0
        let spacing: CGFloat = 5.0
        let totalWidth = dotSize * 3.0 + spacing * 2.0
        for (i, dot) in self.dots.enumerated() {
            dot.frame = CGRect(x: floor((size.width - totalWidth) / 2.0) + CGFloat(i) * (dotSize + spacing), y: floor((size.height - dotSize) / 2.0), width: dotSize, height: dotSize)
            dot.backgroundColor = dotColor
        }
        // The tail: a dot under the bubble's corner and a smaller one past it, as on a thought bubble.
        let big = CGRect(x: 6.0, y: size.height - 9.0, width: 12.0, height: 12.0)
        let small = CGRect(x: 0.0, y: size.height + 3.0, width: 6.0, height: 6.0)
        for (view, frame) in zip(self.tailViews, [big, small]) {
            view.frame = frame
            view.layer.cornerRadius = frame.width / 2.0
            view.backgroundColor = fillColor
        }
    }

    func startAnimating() {
        for (i, dot) in self.dots.enumerated() {
            dot.layer.removeAllAnimations()
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [0.35, 1.0, 0.35, 0.35]
            animation.keyTimes = [0.0, 0.2, 0.4, 1.0]
            animation.duration = 1.2
            animation.repeatCount = .infinity
            animation.beginTime = CACurrentMediaTime() + 0.2 * Double(i)
            dot.layer.add(animation, forKey: "pulse")
            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [1.0, 1.2, 1.0, 1.0]
            scale.keyTimes = [0.0, 0.2, 0.4, 1.0]
            scale.duration = 1.2
            scale.repeatCount = .infinity
            scale.beginTime = animation.beginTime
            dot.layer.add(scale, forKey: "bounce")
            dot.layer.opacity = 0.35
        }
    }
}
