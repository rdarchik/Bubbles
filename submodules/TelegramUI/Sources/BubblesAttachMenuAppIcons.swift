import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import AvatarNode
import TelegramUIPreferences

/// Bubbles: the icons of the "+" menu's apps (inline bots). Pills, as Messages draws its apps, where the menu's own
/// items are round. The preset apps are drawn here; the others show their bot's photo.
enum BubblesAttachMenuAppIcon {
    static let size = CGSize(width: 45.0, height: 33.0)

    /// The icon to show at once: the preset's own, or the app's first letter until its photo is there.
    static func image(app: BubblesInlineApp) -> UIImage {
        switch app.username {
        case "pic":
            return self.pill(top: 0x5ac8fa, bottom: 0x0a7cff) { self.symbol("photo.fill", size: 16.0) }
        case "gif":
            return self.pill(top: 0xc86dff, bottom: 0x7a3cf0) { self.text("GIF", font: .systemFont(ofSize: 14.0, weight: .heavy), color: .white) }
        case "youtube":
            return self.pill(top: 0xff4b45, bottom: 0xe60f0f) { self.symbol("play.fill", size: 15.0) }
        case "wiki":
            return self.pill(top: 0xffffff, bottom: 0xe4e4e8) { self.text("W", font: UIFont(name: "Georgia", size: 21.0) ?? .systemFont(ofSize: 21.0), color: .black) }
        case "music":
            return self.pill(top: 0xffb340, bottom: 0xf5700a) { self.symbol("music.quarternote.3", size: 16.0) }
        default:
            let letter = String((app.title ?? app.username).prefix(1)).uppercased()
            return self.pill(top: 0x9fa4ae, bottom: 0x6f747e) { self.text(letter, font: .systemFont(ofSize: 18.0, weight: .semibold), color: .white) }
        }
    }

    /// The bot's photo for an app that has no drawn icon.
    static func photo(app: BubblesInlineApp, context: AccountContext) -> Signal<UIImage?, NoError> {
        if BubblesInlineApps.defaults.contains(where: { $0.username == app.username }) {
            return .single(nil)
        }
        return context.engine.peers.resolvePeerByName(name: app.username, referrer: nil)
        |> mapToSignal { result -> Signal<UIImage?, NoError> in
            guard case let .result(peer) = result, let peer, peer.smallProfileImage != nil else {
                return .single(nil)
            }
            return peerAvatarCompleteImage(account: context.account, peer: peer, size: CGSize(width: self.size.width, height: self.size.width), round: false)
        }
        |> map { image -> UIImage? in
            return image.map { image in
                return self.pill(top: 0xffffff, bottom: 0xffffff) {
                    // Fills the pill's width, cut at the top and the bottom.
                    let side = self.size.width
                    image.draw(in: CGRect(x: 0.0, y: (self.size.height - side) * 0.5, width: side, height: side))
                }
            }
        }
    }

    private static func pill(top: UInt32, bottom: UInt32, content: () -> Void) -> UIImage {
        let bounds = CGRect(origin: .zero, size: self.size)
        return UIGraphicsImageRenderer(size: self.size, format: .preferred()).image { rendererContext in
            let context = rendererContext.cgContext
            context.saveGState()
            UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height * 0.5).addClip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(rgb: top).cgColor, UIColor(rgb: bottom).cgColor] as CFArray, locations: [0.0, 1.0]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0.0, y: bounds.height), options: [])
            }
            content()
            context.restoreGState()
            // The same rim the round icons have.
            let rim = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.3, dy: 0.3), cornerRadius: bounds.height * 0.5 - 0.3)
            rim.lineWidth = 0.6
            UIColor(white: 0.0, alpha: 0.08).setStroke()
            rim.stroke()
            UIColor(white: 1.0, alpha: 0.22).setStroke()
            rim.stroke()
        }
    }

    private static func symbol(_ name: String, size pointSize: CGFloat) {
        guard let image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold))?.withTintColor(.white, renderingMode: .alwaysOriginal) else {
            return
        }
        image.draw(at: CGPoint(x: (self.size.width - image.size.width) * 0.5, y: (self.size.height - image.size.height) * 0.5))
    }

    private static func text(_ string: String, font: UIFont, color: UIColor) {
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let textSize = text.size()
        text.draw(at: CGPoint(x: (self.size.width - textSize.width) * 0.5, y: (self.size.height - textSize.height) * 0.5))
    }
}
