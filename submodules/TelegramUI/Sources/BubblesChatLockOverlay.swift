import Foundation
import UIKit
import Display
import TelegramCore
import TelegramUIPreferences
import AccountContext

/// Bubbles: covers a chat locked with Face ID until it is unlocked (`BubblesChatLock`), with its own Back button (the
/// chat's header is under it); Unlock asks again.
final class BubblesChatLockOverlayView: UIView {
    private let blurView: UIVisualEffectView
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let button = UIButton(type: .system)
    private let backButton = UIButton(type: .system)
    var back: (() -> Void)?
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
        configuration.baseBackgroundColor = UIColor(rgb: 0x3361fa)
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12.0, leading: 22.0, bottom: 12.0, trailing: 22.0)
        self.button.configuration = configuration
        self.button.addTarget(self, action: #selector(self.buttonPressed), for: .touchUpInside)
        self.addSubview(self.button)

        var backConfiguration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            backConfiguration = .glass()
        } else {
            backConfiguration = .gray()
            backConfiguration.cornerStyle = .capsule
        }
        backConfiguration.image = UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18.0, weight: .semibold))
        backConfiguration.baseForegroundColor = color
        self.backButton.configuration = backConfiguration
        self.backButton.accessibilityLabel = BubblesChatLock.localized(languageCode, "Назад", "Назад", "Back")
        self.backButton.addTarget(self, action: #selector(self.backPressed), for: .touchUpInside)
        self.addSubview(self.backButton)
    }

    @objc private func backPressed() {
        self.back?()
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
        self.backButton.frame = CGRect(x: 16.0, y: self.safeAreaInsets.top + 6.0, width: 44.0, height: 44.0)
    }

    @objc private func buttonPressed() {
        self.authenticate()
    }

    func authenticate() {
        if self.isAuthenticating {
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
    /// Bubbles: puts the lock over a chat locked with Face ID that was not opened since the app was last in the background.
    func bubblesInstallChatLockIfNeeded() {
        guard case let .peer(peerId) = self.chatLocation, self.bubblesChatLockOverlay == nil else {
            return
        }
        let accountPeerId = self.context.account.peerId.toInt64()
        guard BubblesChatLock.needsUnlock(accountPeerId: accountPeerId, peerId: peerId.toInt64()) else {
            return
        }
        let presentationData = self.presentationData
        let overlay = BubblesChatLockOverlayView(accountPeerId: accountPeerId, peerId: peerId.toInt64(), languageCode: presentationData.strings.baseLanguageCode, isDark: presentationData.theme.overallDarkAppearance)
        overlay.frame = self.view.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.unlocked = { [weak self] in
            self?.bubblesChatLockOverlay = nil
        }
        overlay.back = { [weak self] in
            guard let self else {
                return
            }
            (self.navigationController as? NavigationController)?.filterController(self, animated: true)
        }
        self.view.addSubview(overlay)
        self.bubblesChatLockOverlay = overlay
    }
}
