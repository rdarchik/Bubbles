import Foundation
import UIKit
import Display
import TextFormat
import Emoji

private let quoteGradientLayerName = "bubblesQuoteGradient"

/// The rest of the text while a quote's words are lit.
public let bubblesQuoteDimmedTextAlpha: CGFloat = 0.5

/// Bubbles: what the lit words lie on.
public enum BubblesQuoteGradientStyle {
    /// A coloured bubble with light text: darker greys would sink into the bubble.
    case onColor
    case onDark
    case onLight

    public init(textColor: UIColor, isColoredBubble: Bool) {
        if textColor.lightness <= 0.5 {
            self = .onLight
        } else {
            self = isColoredBubble ? .onColor : .onDark
        }
    }

    /// Black, grey and white, without the end that would vanish on the bubble.
    fileprivate var turn: [UInt32] {
        switch self {
        case .onColor:
            return [0xffffff, 0xdcdcde, 0xb8b8bc, 0xdcdcde]
        case .onDark:
            return [0xffffff, 0xa0a0a4, 0x505054, 0xa0a0a4]
        case .onLight:
            return [0x000000, 0x5c5c60, 0xb4b4b8, 0x5c5c60]
        }
    }
}

/// The parts of `range` whose letters take the gradient: emoji keep their own colours.
public func bubblesQuoteLetterRanges(string: NSAttributedString, range: NSRange) -> [NSRange] {
    let range = NSIntersectionRange(range, NSRange(location: 0, length: string.length))
    var result: [NSRange] = []
    (string.string as NSString).enumerateSubstrings(in: range, options: .byComposedCharacterSequences, using: { substring, characterRange, _, _ in
        if let substring, substring.containsEmoji || string.attribute(originalTextAttributeKey, at: characterRange.location, effectiveRange: nil) != nil {
            return
        }
        if let last = result.last, NSMaxRange(last) == characterRange.location {
            result[result.count - 1].length += characterRange.length
        } else {
            result.append(characterRange)
        }
    })
    return result
}

/// Bubbles: the words a reply quotes light up when the chat or the thread shows them: a moving run of black, grey and white fills the letters
/// themselves, which `source` has drawn within `node`'s rects. `node` lies over the text; `sourceOrigin` is where `source`
/// lies in it. Call it after each change of the rects.
public func bubblesApplyQuoteGradient(to node: LinkHighlightingNode, source: CALayer, sourceOrigin: CGPoint = CGPoint(), style: BubblesQuoteGradientStyle) {
    for layer in node.layer.sublayers ?? [] where layer.name == quoteGradientLayerName {
        layer.removeFromSuperlayer()
    }
    node.imageNode.isHidden = true
    guard var frame = node.rects.first else {
        return
    }
    for rect in node.rects {
        frame = frame.union(rect)
    }
    frame = frame.insetBy(dx: -2.0, dy: -2.0).integral

    // The text as drawn, without the dimming it has meanwhile.
    let previousOpacity = source.opacity
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    source.opacity = 1.0
    let letters = UIGraphicsImageRenderer(size: frame.size).image { context in
        let cgContext = context.cgContext
        cgContext.translateBy(x: -frame.minX, y: -frame.minY)
        cgContext.clip(to: node.rects.map { $0.insetBy(dx: -1.0, dy: 0.0) })
        cgContext.translateBy(x: sourceOrigin.x - source.bounds.minX, y: sourceOrigin.y - source.bounds.minY)
        source.render(in: cgContext)
    }
    source.opacity = previousOpacity
    CATransaction.commit()

    // Holds the glow, which the mask inside would cut off.
    let container = CALayer()
    container.name = quoteGradientLayerName
    container.frame = frame
    switch style {
    case .onColor, .onDark:
        container.shadowColor = UIColor.white.cgColor
        container.shadowOffset = CGSize()
        container.shadowRadius = 5.0
        container.shadowOpacity = style == .onColor ? 0.55 : 0.35
    case .onLight:
        break
    }

    let maskedLayer = CALayer()
    maskedLayer.frame = container.bounds
    container.addSublayer(maskedLayer)

    let mask = CALayer()
    mask.frame = container.bounds
    mask.contents = letters.cgImage
    mask.contentsScale = letters.scale
    maskedLayer.mask = mask

    // Two equal turns of the colours side by side: moved by one, the strip looks the same, so the loop has no seam.
    let turn = style.turn
    let period = max(160.0, frame.width)
    let gradient = CAGradientLayer()
    gradient.colors = (turn + turn + [turn[0]]).map { UIColor(rgb: $0).cgColor }
    gradient.startPoint = CGPoint(x: 0.0, y: 0.5)
    gradient.endPoint = CGPoint(x: 1.0, y: 0.5)
    gradient.frame = CGRect(x: 0.0, y: 0.0, width: period * 2.0, height: frame.height)
    maskedLayer.addSublayer(gradient)

    if !UIAccessibility.isReduceMotionEnabled {
        let animation = CABasicAnimation(keyPath: "transform.translation.x")
        animation.fromValue = -period as NSNumber
        animation.toValue = 0.0 as NSNumber
        animation.duration = 1.8
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        gradient.add(animation, forKey: "move")
    }
    node.layer.addSublayer(container)
}
