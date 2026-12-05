import Foundation
import UIKit

/// Bubbles: Messages' screen effects for Telegram's free message effects, played over the whole window when the effect
/// plays on its message (sent now, or seen for the first time): 🎉 confetti, ❤️ hearts, 🔥 fireworks, 👍 balloons.
/// The effect is Telegram's, so the other side sees it as well (Telegram's own animation in other apps).
public enum BubblesScreenEffects {
    private static weak var current: UIView?

    /// Hidden for now (2026-12-05, the user's call): nothing plays while this is false. Turn it back on to bring the
    /// screen effects back; the rest of the code is kept as is.
    public static let isEnabled = false

    /// Whether `emoticon` has a screen effect.
    public static func hasEffect(emoticon: String) -> Bool {
        return self.isEnabled && Kind(emoticon: emoticon) != nil
    }

    public static func play(emoticon: String, in window: UIWindow?) {
        guard self.isEnabled, let window, let kind = Kind(emoticon: emoticon), !UIAccessibility.isReduceMotionEnabled else {
            return
        }
        if let current = self.current, current.window != nil {
            return
        }
        let view = EffectView(frame: window.bounds)
        view.isUserInteractionEnabled = false
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(view)
        self.current = view
        view.play(kind)
    }

    fileprivate enum Kind {
        case confetti
        case hearts
        case fireworks
        case balloons

        init?(emoticon: String) {
            switch emoticon.replacingOccurrences(of: "\u{FE0F}", with: "") {
            case "🎉":
                self = .confetti
            case "❤":
                self = .hearts
            case "🔥":
                self = .fireworks
            case "👍":
                self = .balloons
            default:
                return nil
            }
        }
    }
}

private let effectColors: [UIColor] = [
    UIColor(red: 1.0, green: 0.27, blue: 0.33, alpha: 1.0),
    UIColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0),
    UIColor(red: 1.0, green: 0.84, blue: 0.04, alpha: 1.0),
    UIColor(red: 0.2, green: 0.84, blue: 0.29, alpha: 1.0),
    UIColor(red: 0.04, green: 0.52, blue: 1.0, alpha: 1.0),
    UIColor(red: 0.69, green: 0.32, blue: 0.87, alpha: 1.0),
    UIColor(red: 1.0, green: 0.39, blue: 0.75, alpha: 1.0)
]

private func renderImage(size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
    let format = UIGraphicsImageRendererFormat()
    format.opaque = false
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
        draw(context.cgContext)
    }.cgImage
}

private final class EffectView: UIView {
    func play(_ kind: BubblesScreenEffects.Kind) {
        let duration: Double
        switch kind {
        case .confetti:
            duration = self.playConfetti()
        case .hearts:
            duration = self.playHearts()
        case .fireworks:
            duration = self.playFireworks()
        case .balloons:
            duration = self.playBalloons()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: { [weak self] in
            UIView.animate(withDuration: 0.35, animations: {
                self?.alpha = 0.0
            }, completion: { _ in
                self?.removeFromSuperview()
            })
        })
    }

    /// Paper falling from above the top edge, spinning; the burst lasts a moment, the pieces fall for seconds.
    private func playConfetti() -> Double {
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: -20.0)
        emitter.emitterSize = CGSize(width: self.bounds.width * 1.2, height: 1.0)
        emitter.frame = self.bounds
        var cells: [CAEmitterCell] = []
        for (index, color) in effectColors.enumerated() {
            let isStrip = index % 2 == 0
            let size = isStrip ? CGSize(width: 6.0, height: 14.0) : CGSize(width: 10.0, height: 8.0)
            let cell = CAEmitterCell()
            cell.contents = renderImage(size: size) { context in
                context.setFillColor(color.cgColor)
                context.fill(CGRect(origin: .zero, size: size))
            }
            cell.birthRate = 14.0
            cell.lifetime = 6.0
            cell.velocity = 260.0
            cell.velocityRange = 120.0
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 5.0
            cell.yAcceleration = 260.0
            cell.spin = 3.5
            cell.spinRange = 6.0
            cell.scale = 0.9
            cell.scaleRange = 0.4
            cells.append(cell)
        }
        emitter.emitterCells = cells
        self.layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: {
            emitter.birthRate = 0.0
        })
        return 4.5
    }

    /// Hearts floating up from below the bottom edge, swaying and fading as they rise.
    private func playHearts() -> Double {
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: self.bounds.maxY + 30.0)
        emitter.emitterSize = CGSize(width: self.bounds.width, height: 1.0)
        emitter.frame = self.bounds
        let size = CGSize(width: 64.0, height: 64.0)
        let image = renderImage(size: size) { _ in
            ("❤️" as NSString).draw(in: CGRect(origin: .zero, size: size), withAttributes: [.font: UIFont.systemFont(ofSize: 54.0)])
        }
        let cell = CAEmitterCell()
        cell.contents = image
        cell.birthRate = 10.0
        cell.lifetime = 4.5
        cell.velocity = 260.0
        cell.velocityRange = 90.0
        cell.emissionLongitude = -.pi / 2.0
        cell.emissionRange = .pi / 10.0
        cell.yAcceleration = -40.0
        cell.xAcceleration = 0.0
        cell.scale = 0.55
        cell.scaleRange = 0.3
        cell.spinRange = 0.8
        cell.alphaSpeed = -0.22
        emitter.emitterCells = [cell]
        self.layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: {
            emitter.birthRate = 0.0
        })
        return 4.6
    }

    /// The screen dims and bursts of sparks open over it, one after another.
    private func playFireworks() -> Double {
        let dim = CALayer()
        dim.frame = self.bounds
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.55).cgColor
        self.layer.addSublayer(dim)
        dim.add({
            let animation = CABasicAnimation(keyPath: "opacity")
            animation.fromValue = 0.0
            animation.toValue = 1.0
            animation.duration = 0.4
            return animation
        }(), forKey: "fadeIn")

        let sparkSize = CGSize(width: 8.0, height: 8.0)
        let spark = renderImage(size: sparkSize) { context in
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: CGRect(origin: .zero, size: sparkSize))
        }
        let burstCount = 6
        for index in 0 ..< burstCount {
            let delay = 0.3 + Double(index) * 0.42
            let point = CGPoint(x: self.bounds.width * CGFloat.random(in: 0.2 ... 0.8), y: self.bounds.height * CGFloat.random(in: 0.15 ... 0.55))
            let color = effectColors[(index * 3) % effectColors.count]
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: { [weak self] in
                guard let self else {
                    return
                }
                let emitter = CAEmitterLayer()
                emitter.frame = self.bounds
                emitter.emitterShape = .point
                emitter.emitterPosition = point
                emitter.renderMode = .additive
                let cell = CAEmitterCell()
                cell.contents = spark
                cell.color = color.cgColor
                cell.birthRate = 2600.0
                cell.lifetime = 1.5
                cell.lifetimeRange = 0.4
                cell.velocity = 170.0
                cell.velocityRange = 40.0
                cell.emissionRange = .pi * 2.0
                cell.yAcceleration = 70.0
                cell.scale = 0.5
                cell.scaleSpeed = -0.25
                cell.alphaSpeed = -0.6
                emitter.emitterCells = [cell]
                self.layer.addSublayer(emitter)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: {
                    emitter.birthRate = 0.0
                })
            })
        }
        return 0.3 + Double(burstCount) * 0.42 + 1.6
    }

    /// Balloons of every colour rise from below the bottom edge and out over the top, swaying.
    private func playBalloons() -> Double {
        let count = 14
        var longest = 0.0
        for index in 0 ..< count {
            let color = effectColors[index % effectColors.count]
            let width = CGFloat.random(in: 54.0 ... 76.0)
            let size = CGSize(width: width, height: width * 1.25 + 46.0)
            guard let image = renderImage(size: size, { context in
                let body = CGRect(x: 0.0, y: 0.0, width: width, height: width * 1.25)
                context.setFillColor(color.cgColor)
                context.fillEllipse(in: body)
                // A highlight, the knot and the string.
                context.setFillColor(UIColor.white.withAlphaComponent(0.35).cgColor)
                context.fillEllipse(in: CGRect(x: width * 0.2, y: width * 0.18, width: width * 0.22, height: width * 0.3))
                context.setFillColor(color.cgColor)
                context.move(to: CGPoint(x: width * 0.5, y: body.maxY - 2.0))
                context.addLine(to: CGPoint(x: width * 0.5 - 5.0, y: body.maxY + 6.0))
                context.addLine(to: CGPoint(x: width * 0.5 + 5.0, y: body.maxY + 6.0))
                context.fillPath()
                context.setStrokeColor(UIColor.white.withAlphaComponent(0.6).cgColor)
                context.setLineWidth(1.0)
                context.move(to: CGPoint(x: width * 0.5, y: body.maxY + 6.0))
                context.addCurve(to: CGPoint(x: width * 0.5, y: size.height), control1: CGPoint(x: width * 0.5 - 8.0, y: body.maxY + 20.0), control2: CGPoint(x: width * 0.5 + 8.0, y: body.maxY + 32.0))
                context.strokePath()
            }) else {
                continue
            }
            let layer = CALayer()
            layer.contents = image
            layer.contentsScale = UIScreen.main.scale
            let x = CGFloat.random(in: 0.0 ... self.bounds.width)
            layer.frame = CGRect(x: x - size.width / 2.0, y: self.bounds.maxY + 10.0, width: size.width, height: size.height)
            layer.transform = CATransform3DMakeRotation(CGFloat.random(in: -0.15 ... 0.15), 0.0, 0.0, 1.0)
            self.layer.addSublayer(layer)

            let delay = Double(index) * 0.12 + Double.random(in: 0.0 ... 0.2)
            let duration = Double.random(in: 2.6 ... 3.4)
            longest = max(longest, delay + duration)
            let rise = CABasicAnimation(keyPath: "position.y")
            rise.fromValue = layer.position.y
            rise.toValue = -size.height
            rise.duration = duration
            rise.beginTime = CACurrentMediaTime() + delay
            rise.timingFunction = CAMediaTimingFunction(name: .easeIn)
            rise.fillMode = .both
            rise.isRemovedOnCompletion = false
            layer.add(rise, forKey: "rise")

            let sway = CAKeyframeAnimation(keyPath: "position.x")
            let amplitude = CGFloat.random(in: 12.0 ... 26.0)
            sway.values = [layer.position.x, layer.position.x + amplitude, layer.position.x - amplitude, layer.position.x]
            sway.duration = duration
            sway.beginTime = CACurrentMediaTime() + delay
            sway.calculationMode = .cubic
            sway.fillMode = .both
            sway.isRemovedOnCompletion = false
            layer.add(sway, forKey: "sway")
        }
        return longest
    }
}
