import Foundation
import UIKit
import Display
import TelegramCore

/// Bubbles: service text (a notice in the history, the unread line, a thread's start) stands on the chat's background
/// itself, as in Messages, without a plate. Its colour therefore follows the background, not the plate.
public struct BubblesServiceTextStyle {
    public let color: UIColor
    /// A soft shadow that keeps the text readable over a photo.
    public let hasShadow: Bool

    public init(wallpaper: TelegramWallpaper) {
        var backgroundColors: [UInt32] = []
        switch wallpaper {
        case let .color(color):
            backgroundColors = [color]
        case let .gradient(gradient):
            backgroundColors = gradient.colors
        case let .file(file):
            // A pattern with a negative intensity is drawn in its colours over black.
            if file.isPattern, let intensity = file.settings.intensity, intensity < 0 {
                backgroundColors = [0x000000]
            } else if file.isPattern {
                backgroundColors = file.settings.colors
            }
        default:
            break
        }

        guard !backgroundColors.isEmpty else {
            self.color = .white
            self.hasShadow = true
            return
        }
        let isLight = UIColor.average(of: backgroundColors.map(UIColor.init(rgb:))).lightness > 0.5
        self.color = isLight ? UIColor(white: 0.0, alpha: 0.5) : UIColor(white: 1.0, alpha: 0.6)
        self.hasShadow = false
    }

    /// `string` with its plain text in this colour; a colour of its own (a warning, the hidden lead of an icon) stays.
    public func applied(to string: NSAttributedString, replacing plainColor: UIColor) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: string)
        string.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: string.length), options: []) { value, range, _ in
            if let value = value as? UIColor, value.isEqual(plainColor) {
                result.addAttribute(.foregroundColor, value: self.color, range: range)
            }
        }
        return result
    }

    public func applyShadow(to layer: CALayer) {
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0.0, height: 0.5)
        layer.shadowRadius = 3.0
        layer.shadowOpacity = self.hasShadow ? 0.85 : 0.0
    }

    public static func removeShadow(from layer: CALayer) {
        layer.shadowOpacity = 0.0
    }
}
