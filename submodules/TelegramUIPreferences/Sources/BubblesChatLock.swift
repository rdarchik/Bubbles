import Foundation
import UIKit
import LocalAuthentication

/// Bubbles: chats locked with Face ID (Touch ID, or the device passcode where there is no biometry). Kept on this device
/// per account; a chat unlocked once stays open until the app goes to the background.
public enum BubblesChatLock {
    public static let didChangeNotification = Notification.Name("BubblesChatLockDidChange")

    private static func key(accountPeerId: Int64) -> String {
        return "bubbles.lockedChats.\(accountPeerId)"
    }

    private static func lockedIds(accountPeerId: Int64) -> Set<Int64> {
        let values = UserDefaults.standard.array(forKey: key(accountPeerId: accountPeerId)) as? [NSNumber] ?? []
        return Set(values.map { $0.int64Value })
    }

    public static func isLocked(accountPeerId: Int64, peerId: Int64) -> Bool {
        return lockedIds(accountPeerId: accountPeerId).contains(peerId)
    }

    public static func setLocked(_ locked: Bool, accountPeerId: Int64, peerId: Int64) {
        var ids = lockedIds(accountPeerId: accountPeerId)
        if locked {
            ids.insert(peerId)
        } else {
            ids.remove(peerId)
            unlockedThisSession.remove(peerId)
        }
        UserDefaults.standard.set(ids.map { NSNumber(value: $0) }, forKey: key(accountPeerId: accountPeerId))
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    private static var unlockedThisSession = Set<Int64>()
    private static var backgroundObserver: NSObjectProtocol?

    /// Whether the chat needs Face ID now: locked, and not opened since the app was last in the background.
    public static func needsUnlock(accountPeerId: Int64, peerId: Int64) -> Bool {
        return isLocked(accountPeerId: accountPeerId, peerId: peerId) && !unlockedThisSession.contains(peerId)
    }

    /// Asks for Face ID; `completion(true)` once it passed (main queue).
    public static func authenticate(reason: String, peerId: Int64?, completion: @escaping (Bool) -> Void) {
        if backgroundObserver == nil {
            backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main, using: { _ in
                BubblesChatLock.unlockedThisSession.removeAll()
            })
        }
        let context = LAContext()
        var error: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &error) else {
            DispatchQueue.main.async {
                completion(false)
            }
            return
        }
        context.evaluatePolicy(policy, localizedReason: reason, reply: { success, _ in
            DispatchQueue.main.async {
                if success, let peerId {
                    BubblesChatLock.unlockedThisSession.insert(peerId)
                }
                completion(success)
            }
        })
    }

    /// The name of this device's biometry for buttons ("Face ID", "Touch ID", or "Passcode").
    public static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        default:
            return "Passcode"
        }
    }

    /// Picks the string for the interface language: Russian, Ukrainian, otherwise English.
    public static func localized(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
        if languageCode.hasPrefix("ru") {
            return ru
        } else if languageCode.hasPrefix("uk") {
            return uk
        } else {
            return en
        }
    }
}
