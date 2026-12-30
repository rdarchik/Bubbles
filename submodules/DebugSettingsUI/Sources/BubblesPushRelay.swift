import Foundation
import UIKit
import CryptoKit
import Security
import SwiftSignalKit
import TelegramCore
import AccountContext

/// Bubbles: notifications without Apple push keys. Telegram holds no APNs key for Bubbles, so every logged-in account
/// subscribes to Telegram Web Push with the user's own relay (`push-relay/worker.js`, on their Cloudflare account) as
/// the endpoint. The endpoint carries this device's subscription keys, the Bark key and, optionally, Bark's encryption
/// key; the relay decrypts each push, stores nothing and hands it to the Bark app, which shows the notification.
/// A tap opens `bubbles://chat?…` (AppDelegate). Everything is kept in the Keychain, on this device only.
public enum BubblesPushRelay {
    public static let didChangeNotification = Notification.Name("BubblesPushRelayDidChange")

    /// Bubbles' own relay (push-relay/ on the developer's Cloudflare account), used when no relay of one's own is set.
    public static let defaultRelayURL = "https://bubbles-push.rdarchik.workers.dev"

    public static let barkAppStoreURL = URL(string: "https://apps.apple.com/app/id1403753865")!

    public struct Configuration: Codable, Equatable {
        /// A relay of one's own; empty for Bubbles' relay (`defaultRelayURL`).
        public var relayURL: String
        public var barkKey: String
        /// Bark ▸ Settings ▸ Encryption, AES-256-GCM: 32 characters; empty for none.
        public var encryptionKey: String

        public init(relayURL: String, barkKey: String, encryptionKey: String) {
            self.relayURL = relayURL
            self.barkKey = barkKey
            self.encryptionKey = encryptionKey
        }

        public var effectiveRelayURL: String {
            return self.relayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? BubblesPushRelay.defaultRelayURL : self.relayURL
        }

        public var isComplete: Bool {
            return BubblesPushRelay.normalizedRelayURL(self.effectiveRelayURL) != nil && BubblesPushRelay.isBarkKey(self.barkKey) && (self.encryptionKey.isEmpty || self.encryptionKey.utf8.count == 32)
        }
    }

    private struct Stored: Codable {
        var configuration: Configuration?
        /// d (32) | public key (65, uncompressed) | auth (16), made once per install.
        var subscriptionKeys: Data?
        /// The subscription last registered, so a change unsubscribes it first.
        var registered: String?
        var registeredAt: Double?
    }

    private static let keychainService = "app.bubbles.push-relay"

    private static var stored: Stored {
        get {
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
            var result: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data, let value = try? JSONDecoder().decode(Stored.self, from: data) else {
                return Stored()
            }
            return value
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else {
                return
            }
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
            let attributes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
                SecItemAdd(query.merging(attributes, uniquingKeysWith: { $1 }) as CFDictionary, nil)
            }
        }
    }

    public static var configuration: Configuration? {
        return self.stored.configuration
    }

    /// The relay's base address: https, no trailing slash; nil if it is not one.
    public static func normalizedRelayURL(_ text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.contains("://") {
            value = "https://" + value
        }
        while value.hasSuffix("/") {
            value.removeLast()
        }
        guard let url = URL(string: value), url.scheme == "https", let host = url.host, host.contains("."), url.query == nil else {
            return nil
        }
        return value
    }

    /// The Bark key from whatever Bark lets you copy: the key, a link (`https://api.day.app/KEY/…`) or a JSON body.
    public static func parseBarkKey(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            "\"device_key\"\\s*:\\s*\"([A-Za-z0-9]+)\"",
            "https?://[^/\\s\"']+/([A-Za-z0-9]+)(?=[/?#\\s\"']|$)"
        ]
        let range = NSRange(text.startIndex ..< text.endIndex, in: text)
        for pattern in patterns {
            if let expression = try? NSRegularExpression(pattern: pattern), let match = expression.firstMatch(in: text, range: range), let captured = Range(match.range(at: 1), in: text) {
                let key = String(text[captured])
                if isBarkKey(key) {
                    return key
                }
            }
        }
        return text
    }

    public static func isBarkKey(_ key: String) -> Bool {
        guard key.count >= 8, key.count <= 64, key.unicodeScalars.allSatisfy({ $0.isASCII && CharacterSet.alphanumerics.contains($0) }) else {
            return false
        }
        // Bark also shows the 64-digit APNs device token, which is not the key.
        if key.count == 64, key.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0) }) {
            return false
        }
        return true
    }

    private static func subscriptionKeys() -> Data {
        var value = self.stored
        if let keys = value.subscriptionKeys, keys.count == 113 {
            return keys
        }
        let privateKey = P256.KeyAgreement.PrivateKey()
        let auth = SymmetricKey(size: .init(bitCount: 128)).withUnsafeBytes { Data($0) }
        let keys = privateKey.rawRepresentation + privateKey.publicKey.x963Representation + auth
        value.subscriptionKeys = keys
        self.stored = value
        return keys
    }

    private static func base64url(_ data: Data) -> String {
        return data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// The relay's route (worker.js): everything it needs to open a push and pass it to Bark.
    private static func route(_ configuration: Configuration) -> String {
        let bark = Data(configuration.barkKey.utf8)
        var route = subscriptionKeys()
        route.append(UInt8(bark.count))
        route.append(bark)
        route.append(Data(configuration.encryptionKey.utf8))
        return base64url(route)
    }

    /// The Web Push subscription JSON Telegram is given. Its endpoint's path is the relay's route.
    private static func subscription(_ configuration: Configuration, languageCode: String) -> String? {
        guard let base = normalizedRelayURL(configuration.effectiveRelayURL) else {
            return nil
        }
        let keys = subscriptionKeys()
        let language = languageCode.hasPrefix("ru") ? "ru" : (languageCode.hasPrefix("uk") ? "uk" : "en")
        let endpoint = base + "/p/" + route(configuration) + "?l=" + language
        let json: [String: Any] = ["endpoint": endpoint, "keys": ["p256dh": base64url(keys.subdata(in: 32 ..< 97)), "auth": base64url(keys.subdata(in: 97 ..< 113))]]
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes]) else {
            return nil
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func engines(context: AccountContext) -> Signal<[TelegramEngine], NoError> {
        return context.sharedContext.activeAccountContexts
        |> take(1)
        |> map { _, accounts, _ in
            var engines = accounts.map { $0.1.engine }
            #if DEBUG
            // Tests on a simulator with someone else's account logged in touch only the current account.
            if ProcessInfo.processInfo.environment["BUBBLES_PUSH_CURRENT_ONLY"] == "1" {
                engines = engines.filter { $0.account.peerId == context.account.peerId }
            }
            #endif
            return engines
        }
    }

    /// Saves the configuration (nil turns notifications off) and subscribes every logged-in account, after
    /// unsubscribing the previous subscription. Completes on the main queue with Telegram's error, if any.
    public static func apply(context: AccountContext, configuration: Configuration?, completion: @escaping (String?) -> Void) {
        let languageCode = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        var value = self.stored
        let previous = value.registered
        let current = configuration.flatMap { subscription($0, languageCode: languageCode) }
        value.configuration = configuration
        value.registered = current
        value.registeredAt = current == nil ? nil : Date().timeIntervalSince1970
        self.stored = value
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
        if presenceTimer != nil {
            sendPresence(isOpen: true)
        }

        let _ = (engines(context: context)
        |> mapToSignal { engines -> Signal<String?, NoError> in
            if engines.isEmpty {
                return .single(nil)
            }
            let requests = engines.map { engine -> Signal<String?, NoError> in
                var request: Signal<String?, NoError> = .single(nil)
                if let previous, previous != current {
                    request = engine.accountData.bubblesUnregisterWebPush(subscription: previous)
                    |> take(1)
                    |> map { _ -> String? in nil }
                }
                if let current {
                    request = request
                    |> mapToSignal { _ -> Signal<String?, NoError> in
                        return engine.accountData.bubblesRegisterWebPush(subscription: current)
                    }
                }
                // An account whose connection is down must not keep the screen waiting.
                return request
                |> take(1)
                |> timeout(20.0, queue: Queue.mainQueue(), alternate: .single("TIMEOUT"))
                |> afterNext { error in
                    NSLog("BubblesPushRelay: account %@ answered %@", "\(engine.account.peerId.id._internalGetInt64Value())", error ?? "ok")
                }
            }
            return combineLatest(requests)
            |> map { errors -> String? in
                return errors.compactMap { $0 }.first
            }
        }
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { error in
            completion(error)
        })
    }

    private static var presenceTimer: Foundation.Timer?

    /// While Bubbles is open it shows messages itself, so the relay is told to keep Bark quiet. The relay forgets this
    /// after 75 seconds (worker.js, OPEN_MS), so it is repeated, and notifications come back even if the app dies open.
    /// Main thread only.
    public static func setAppIsOpen(_ isOpen: Bool) {
        presenceTimer?.invalidate()
        presenceTimer = nil
        if isOpen {
            let timer = Foundation.Timer(timeInterval: 45.0, repeats: true, block: { _ in
                sendPresence(isOpen: true)
            })
            RunLoop.main.add(timer, forMode: .common)
            presenceTimer = timer
        }
        sendPresence(isOpen: isOpen)
    }

    private static func sendPresence(isOpen: Bool) {
        guard let configuration = self.configuration, configuration.isComplete, let base = normalizedRelayURL(configuration.effectiveRelayURL), let url = URL(string: base + "/s/" + route(configuration)) else {
            return
        }
        // The time puts requests that overtake each other back in order.
        let body: [String: Any] = ["open": isOpen, "at": Int64(Date().timeIntervalSince1970 * 1000.0)]
        var request = URLRequest(url: url, timeoutInterval: 10.0)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: request).resume()
    }

    /// Registers the subscription again at most every 12 hours, so a dropped one comes back.
    public static func renewIfNeeded(context: AccountContext) {
        let value = self.stored
        guard let configuration = value.configuration, configuration.isComplete else {
            return
        }
        if let registeredAt = value.registeredAt, Date().timeIntervalSince1970 - registeredAt < 12 * 60 * 60 {
            return
        }
        apply(context: context, configuration: configuration, completion: { _ in })
    }

    /// Sends a test notification straight to Bark (not through Telegram or the relay).
    public static func sendTest(configuration: Configuration, title: String, body: String, completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: "https://api.day.app/push") else {
            completion(false)
            return
        }
        var payload: [String: Any] = ["title": title, "body": body, "group": "Bubbles", "url": "bubbles://", "sound": "default"]
        var requestBody: [String: Any] = ["device_key": configuration.barkKey]
        if !configuration.encryptionKey.isEmpty, let plain = try? JSONSerialization.data(withJSONObject: payload) {
            let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
            let iv = String((0 ..< 12).map { _ in alphabet.randomElement()! })
            guard let nonce = try? AES.GCM.Nonce(data: Data(iv.utf8)), let sealed = try? AES.GCM.seal(plain, using: SymmetricKey(data: Data(configuration.encryptionKey.utf8)), nonce: nonce) else {
                completion(false)
                return
            }
            requestBody["ciphertext"] = (sealed.ciphertext + sealed.tag).base64EncodedString()
            requestBody["iv"] = iv
            payload = [:]
        } else {
            requestBody.merge(payload, uniquingKeysWith: { $1 })
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "content-type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: requestBody)
        URLSession.shared.dataTask(with: request, completionHandler: { _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                completion(ok)
            }
        }).resume()
    }
}
