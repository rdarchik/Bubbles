import Foundation
import UIKit
import Display
import TelegramCore
import TelegramUIPreferences
import AccountContext
import NavigationBarNode

/// Bubbles: covers a chat locked with Face ID until it is unlocked (`BubblesChatLock`), with its own Back button (the
/// chat's header is under it); Unlock asks again.
final class BubblesChatLockOverlayView: UIView {
    private let blurView: UIVisualEffectView
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let button = UIButton(type: .system)
    private let accountPeerId: Int64
    private let peerId: Int64
    private let reason: String
    var unlocked: (() -> Void)?
    private var isAuthenticating = false

    init(accountPeerId: Int64, peerId: Int64, languageCode: String, isDark: Bool) {
        self.accountPeerId = accountPeerId
        self.peerId = peerId
        self.reason = BubblesChatLock.localized(languageCode, "Открыть закрытый чат", "Відкрити закритий чат", "Open the locked chat")
        self.blurView = UIVisualEffectView(effect: UIBlurEffect(style: isDark ? .systemThickMaterialDark : .systemThickMaterialLight))
        super.init(frame: .zero)

        self.addSubview(self.blurView)
        let color: UIColor = isDark ? .white : .black
        self.iconView.image = UIImage(systemName: "lock.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 44.0, weight: .regular))
        self.iconView.tintColor = color
        self.iconView.contentMode = .center
        self.addSubview(self.iconView)

        self.titleLabel.text = BubblesChatLock.localized(languageCode, "Чат закрыт", "Чат закрито", "Chat Locked")
        self.titleLabel.font = UIFont.systemFont(ofSize: 22.0, weight: .semibold)
        self.titleLabel.textColor = color
        self.titleLabel.textAlignment = .center
        self.addSubview(self.titleLabel)

        let unlockTitle = BubblesChatLock.localized(languageCode, "Открыть с \(BubblesChatLock.biometryName)", "Відкрити з \(BubblesChatLock.biometryName)", "Unlock with \(BubblesChatLock.biometryName)")
        var configuration = UIButton.Configuration.filled()
        configuration.title = unlockTitle
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = UIColor(rgb: 0x058eff)
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12.0, leading: 22.0, bottom: 12.0, trailing: 22.0)
        self.button.configuration = configuration
        self.button.addTarget(self, action: #selector(self.buttonPressed), for: .touchUpInside)
        self.addSubview(self.button)

    }

    /// In a preview (the chat list's long press) the lock only shows; it does not ask.
    var isPreview: Bool = false {
        didSet {
            self.button.isHidden = self.isPreview
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.blurView.frame = self.bounds
        let center = CGPoint(x: self.bounds.midX, y: self.bounds.midY - 40.0)
        self.iconView.frame = CGRect(x: center.x - 40.0, y: center.y - 70.0, width: 80.0, height: 60.0)
        self.titleLabel.frame = CGRect(x: 20.0, y: center.y, width: self.bounds.width - 40.0, height: 30.0)
        let buttonSize = self.button.sizeThatFits(CGSize(width: self.bounds.width - 40.0, height: 60.0))
        self.button.frame = CGRect(x: floor(center.x - buttonSize.width / 2.0), y: center.y + 50.0, width: buttonSize.width, height: buttonSize.height)
    }

    @objc private func buttonPressed() {
        self.authenticate()
    }

    func authenticate() {
        if self.isAuthenticating || self.isPreview || self.superview == nil {
            return
        }
        self.isAuthenticating = true
        BubblesChatLock.authenticate(reason: self.reason, peerId: self.peerId, completion: { [weak self] success in
            guard let self else {
                return
            }
            self.isAuthenticating = false
            if success {
                UIView.animate(withDuration: 0.25, animations: {
                    self.alpha = 0.0
                }, completion: { _ in
                    self.removeFromSuperview()
                })
                self.unlocked?()
            }
        })
    }
}

extension ChatControllerImpl {
    private var bubblesLockedPeerId: Int64? {
        guard case let .peer(peerId) = self.chatLocation else {
            return nil
        }
        return peerId.toInt64()
    }

    /// Bubbles: puts the lock over a chat locked with Face ID that is not unlocked now. It covers the chat under its
    /// header: the header (back button, avatar, name) stays as in any chat, only it does not open the profile or search.
    func bubblesInstallChatLockIfNeeded() {
        guard self.isNodeLoaded, self.bubblesChatLockOverlay == nil, let peerId = self.bubblesLockedPeerId else {
            return
        }
        let accountPeerId = self.context.account.peerId.toInt64()
        guard BubblesChatLock.needsUnlock(accountPeerId: accountPeerId, peerId: peerId) else {
            return
        }
        let presentationData = self.presentationData
        let overlay = BubblesChatLockOverlayView(accountPeerId: accountPeerId, peerId: peerId, languageCode: presentationData.strings.baseLanguageCode, isDark: presentationData.theme.overallDarkAppearance)
        if case .standard(.previewing) = self.mode {
            overlay.isPreview = true
        }
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.unlocked = { [weak self] in
            guard let self else {
                return
            }
            self.bubblesChatLockOverlay = nil
            self.bubblesUpdateHeaderForLock()
        }
        // Right under the bar, wherever the chat keeps it (its content container, which moves with the chat).
        let size = self.currentlyAppliedLayout?.size ?? self.view.bounds.size
        if let barView = self.navigationBar?.view, let container = barView.superview {
            overlay.frame = CGRect(origin: CGPoint(), size: size)
            container.insertSubview(overlay, belowSubview: barView)
        } else {
            overlay.frame = CGRect(origin: CGPoint(), size: size)
            self.view.addSubview(overlay)
        }
        self.bubblesChatLockOverlay = overlay
        self.view.endEditing(true)
        self.bubblesUpdateHeaderForLock()
    }

    /// While locked the header's name and avatar do not open the profile, and search is gone.
    func bubblesUpdateHeaderForLock() {
        let isLocked = self.bubblesChatLockOverlay != nil
        self.chatTitleView?.isUserInteractionEnabled = !isLocked
        // Nothing to write into a locked chat: the composer goes with the messages.
        if self.isNodeLoaded {
            self.chatDisplayNode.inputPanelContainerNode.view.isHidden = isLocked
        }
        for item in self.navigationItem.rightBarButtonItems ?? [] {
            // The glass capsule around the button too, not just its icon.
            if let view = (self.navigationBar as? NavigationBarNode)?.rightButtonCapsule(for: item)?.container ?? self.navigationBar?.rightButtonView(for: item) {
                view.isUserInteractionEnabled = !isLocked
                if isLocked {
                    view.alpha = 0.0
                } else {
                    UIView.animate(withDuration: 0.2, animations: {
                        view.alpha = 1.0
                    })
                }
            }
        }
    }

    /// Bubbles: the chat locks again once it is left (popped, or the app went to the background).
    func bubblesRelockChat(installNow: Bool) {
        guard let peerId = self.bubblesLockedPeerId else {
            return
        }
        BubblesChatLock.relock(peerId: peerId)
        if installNow {
            self.bubblesInstallChatLockIfNeeded()
        }
    }
}
