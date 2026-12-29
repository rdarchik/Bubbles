import Foundation
import UIKit

/// Bubbles: the Messages typing indicator — a grey bubble at the foot of the chat, where the next message will
/// appear (and, smaller, in the chat list's row while someone types), with three dots that pulse in turn and a two-dot tail. The dots only fade: they never move or grow.
public final class BubblesTypingBubbleView: UIView {
    public static let size = CGSize(width: 62.0, height: 38.0)
    /// The room the bubble and its tail take below the newest message.
    public static let inset: CGFloat = 48.0

    private let pillView = UIView()
    private let tailViews: [UIView] = [UIView(), UIView()]
    private let dots: [UIView] = [UIView(), UIView(), UIView()]
    private let iconView = UIImageView()

    /// What the person is doing, shown by an icon left of the dots (none while they only type).
    public enum Activity: Equatable {
        case typing
        case sticker
        case voice
        case instantVideo
        case media
        case file
    }

    /// The bubble's width for `activity`: wider when it carries an icon.
    public static func width(for activity: Activity) -> CGFloat {
        return activity == .typing ? size.width : size.width + 24.0
    }

    /// `fillColor`, or a grey that shows where a theme paints its incoming bubbles nearly the colour of `background`; the
    /// dots' colour with it.
    public static func distinctColors(fillColor: UIColor, dotColor: UIColor, background: UIColor) -> (fill: UIColor, dot: UIColor) {
        func components(_ color: UIColor) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
            var red: CGFloat = 0.0
            var green: CGFloat = 0.0
            var blue: CGFloat = 0.0
            var alpha: CGFloat = 0.0
            color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            return (red, green, blue, alpha)
        }
        let back = components(background)
        let raw = components(fillColor)
        // A translucent fill is seen over the background.
        let fill = (red: back.red + (raw.red - back.red) * raw.alpha, green: back.green + (raw.green - back.green) * raw.alpha, blue: back.blue + (raw.blue - back.blue) * raw.alpha)
        var resultFill = UIColor(red: fill.red, green: fill.green, blue: fill.blue, alpha: 1.0)
        let isDark = back.red * 0.299 + back.green * 0.587 + back.blue * 0.114 < 0.5
        if max(abs(fill.red - back.red), abs(fill.green - back.green), abs(fill.blue - back.blue)) < (isDark ? 0.14 : 0.075) {
            let target: CGFloat = isDark ? 1.0 : 0.0
            let amount: CGFloat = isDark ? 0.2 : 0.11
            resultFill = UIColor(red: back.red + (target - back.red) * amount, green: back.green + (target - back.green) * amount, blue: back.blue + (target - back.blue) * amount, alpha: 1.0)
        }
        let seen = components(resultFill)
        let dot = components(dotColor)
        var resultDot = dotColor
        if max(abs(dot.red - seen.red), abs(dot.green - seen.green), abs(dot.blue - seen.blue)) * dot.alpha < 0.2 {
            let fillIsDark = seen.red * 0.299 + seen.green * 0.587 + seen.blue * 0.114 < 0.5
            resultDot = fillIsDark ? UIColor(white: 1.0, alpha: 0.65) : UIColor(white: 0.0, alpha: 0.5)
        }
        return (resultFill, resultDot)
    }

    override public init(frame: CGRect) {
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
        self.iconView.contentMode = .center
        self.pillView.addSubview(self.iconView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func update(fillColor: UIColor, dotColor: UIColor, activity: Activity = .typing) {
        let size = CGSize(width: BubblesTypingBubbleView.width(for: activity), height: BubblesTypingBubbleView.size.height)
        self.pillView.frame = CGRect(x: 8.0, y: 0.0, width: size.width, height: size.height)
        self.pillView.layer.cornerRadius = size.height / 2.0
        self.pillView.backgroundColor = fillColor
        let dotSize: CGFloat = 9.0
        let spacing: CGFloat = 5.0
        let totalWidth = dotSize * 3.0 + spacing * 2.0
        let dotsWidth = BubblesTypingBubbleView.size.width
        // The icon stands before the dots and moves them right.
        let dotsOriginX = size.width - dotsWidth + floor((dotsWidth - totalWidth) / 2.0)
        for (i, dot) in self.dots.enumerated() {
            dot.frame = CGRect(x: dotsOriginX + CGFloat(i) * (dotSize + spacing), y: floor((size.height - dotSize) / 2.0), width: dotSize, height: dotSize)
            dot.backgroundColor = dotColor
        }
        let symbol: String?
        switch activity {
        case .typing:
            symbol = nil
        case .sticker:
            symbol = UIImage(systemName: "sticker") != nil ? "sticker" : "face.smiling"
        case .voice:
            symbol = "mic.fill"
        case .instantVideo:
            symbol = "video.fill"
        case .media:
            symbol = "photo.fill"
        case .file:
            symbol = "doc.fill"
        }
        if let symbol {
            self.iconView.isHidden = false
            self.iconView.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15.0, weight: .semibold))?.withRenderingMode(.alwaysTemplate)
            self.iconView.tintColor = dotColor
            self.iconView.frame = CGRect(x: 8.0, y: 0.0, width: 28.0, height: size.height)
        } else {
            self.iconView.isHidden = true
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

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        // Off screen the dots' animations are dropped.
        if self.window != nil {
            self.startAnimating()
        }
    }

    public func startAnimating() {
        for (i, dot) in self.dots.enumerated() {
            dot.layer.removeAllAnimations()
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [0.35, 1.0, 0.35, 0.35]
            animation.keyTimes = [0.0, 0.2, 0.4, 1.0]
            animation.duration = 1.2
            animation.repeatCount = .infinity
            // The app going to the background would remove it, and the dots would stand still after that.
            animation.isRemovedOnCompletion = false
            animation.beginTime = CACurrentMediaTime() + 0.2 * Double(i)
            dot.layer.add(animation, forKey: "pulse")
            dot.layer.opacity = 0.35
        }
    }
}
