import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext

/// The badge beside a person's name (GCONNECT's, as in Ghostgram). Every place that shows a name leaves room for it
/// (`reservedWidth`) and puts it after the name's own icons (`place`).
public enum BubblesNickBadges {
    /// Shows what a tapped badge means; set by the app, which has the bulletin.
    public static var present: ((AccountContext, EnginePeer.Id) -> Void)?

    public static func start(accountManager: AccountManager<TelegramAccountManagerTypes>) {
        BubblesNickBadgeService.shared.start(accountManager: accountManager)
    }

    /// The person's badge, `height` points tall; nil without one. Any thread, from memory.
    public static func image(peerId: EnginePeer.Id?, height: CGFloat) -> UIImage? {
        guard let peerId, let badge = BubblesNickBadgeService.shared.badge(for: peerId) else {
            return nil
        }
        return BubblesNickBadgeArt.image(for: badge, height: height)
    }

    /// The room a layout leaves after the name: the badge and the space before it, or 0.
    public static func reservedWidth(peerId: EnginePeer.Id?, height: CGFloat, spacing: CGFloat = 4.0) -> CGFloat {
        return self.image(peerId: peerId, height: height).flatMap { $0.size.width + spacing } ?? 0.0
    }

    /// What the badge means: its wearer's own line, else what GCONNECT gives it for.
    public static func caption(peerId: EnginePeer.Id, name: String, languageCode: String) -> String? {
        guard let badge = BubblesNickBadgeService.shared.badge(for: peerId) else {
            return nil
        }
        if let text = badge.text {
            return text.replacingOccurrences(of: "{name}", with: name)
        }
        switch (badge.kind, languageCode.prefix(2)) {
        case (.team, "ru"):
            return "\(name) — команда GCONNECT"
        case (.team, "uk"):
            return "\(name) — команда GCONNECT"
        case (.team, _):
            return "\(name) is on the GCONNECT team"
        case (_, "ru"):
            return "\(name) поддерживает разработку GCONNECT"
        case (_, "uk"):
            return "\(name) підтримує розробку GCONNECT"
        default:
            return "\(name) supports GCONNECT development"
        }
    }

    /// Puts the badge `spacing` after `originX`, centred on `centerY`, and returns the x after it (`originX` without one).
    /// A person without a badge keeps an empty view, which a badge that arrives later (the first table, a picture) fills
    /// in place; one that would pass `maxX` stays hidden until the next layout. Main thread.
    @discardableResult
    public static func place(_ view: inout BubblesNickBadgeView?, peerId: EnginePeer.Id?, context: AccountContext, container: UIView, originX: CGFloat, centerY: CGFloat, height: CGFloat, spacing: CGFloat = 4.0, maxX: CGFloat? = nil) -> CGFloat {
        guard let peerId, peerId.namespace == Namespaces.Peer.CloudUser else {
            view?.removeFromSuperview()
            view = nil
            return originX
        }
        let badgeView = view ?? BubblesNickBadgeView(frame: CGRect())
        view = badgeView
        if badgeView.superview !== container {
            container.addSubview(badgeView)
        }
        badgeView.configure(peerId: peerId, context: context, height: height, anchor: CGPoint(x: originX + spacing, y: centerY), maxX: maxX)
        return badgeView.isHidden ? originX : badgeView.frame.maxX
    }

    /// The badges on screen, weakly. Main thread only.
    fileprivate static let views = NSHashTable<BubblesNickBadgeView>.weakObjects()

    static func refreshVisible() {
        assert(Thread.isMainThread)
        for view in self.views.allObjects {
            view.refresh()
        }
    }
}

public final class BubblesNickBadgeView: UIView {
    private let imageView = UIImageView()
    private var peerId: EnginePeer.Id?
    private weak var context: AccountContext?
    private var height: CGFloat = 0.0
    private var anchor = CGPoint()
    private var maxX: CGFloat?

    override public init(frame: CGRect) {
        super.init(frame: frame)
        self.isHidden = true
        self.addSubview(self.imageView)
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
        BubblesNickBadges.views.add(self)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    fileprivate func configure(peerId: EnginePeer.Id, context: AccountContext, height: CGFloat, anchor: CGPoint, maxX: CGFloat?) {
        self.peerId = peerId
        self.context = context
        self.height = height
        self.anchor = anchor
        self.maxX = maxX
        self.refresh()
    }

    fileprivate func refresh() {
        guard let image = BubblesNickBadges.image(peerId: self.peerId, height: self.height) else {
            self.isHidden = true
            return
        }
        self.imageView.image = image
        self.imageView.frame = CGRect(origin: CGPoint(), size: image.size)
        // Through bounds and centre: the profile scales the badge with the name.
        self.bounds = CGRect(origin: CGPoint(), size: image.size)
        let origin = CGPoint(x: self.anchor.x, y: floorToScreenPixels(self.anchor.y - image.size.height * 0.5))
        if self.transform.isIdentity {
            self.center = CGPoint(x: origin.x + image.size.width * 0.5, y: origin.y + image.size.height * 0.5)
        }
        self.isHidden = self.maxX.flatMap { origin.x + image.size.width > $0 } ?? false
    }

    /// Whether a touch at `point` (in `view`) is the badge's, for a host that tests its own parts first.
    public func takesTouch(at point: CGPoint, in view: UIView) -> Bool {
        return !self.isHidden && self.alpha > 0.01 && self.window != nil && self.point(inside: view.convert(point, to: self), with: nil)
    }

    public func showInfo() {
        if let context = self.context, let peerId = self.peerId {
            BubblesNickBadges.present?(context, peerId)
        }
    }

    @objc private func tapped() {
        self.showInfo()
    }

    override public func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return self.bounds.insetBy(dx: -6.0, dy: -6.0).contains(point)
    }
}
