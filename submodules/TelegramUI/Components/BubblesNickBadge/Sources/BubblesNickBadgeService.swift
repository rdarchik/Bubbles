import Foundation
import UIKit
import CryptoKit
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences

// The GCONNECT name badges, as Ghostgram shows them: who wears which badge, and the pictures of the custom ones.
//
// The table and the pictures are public files of `badges.gconnect.cc`; a request says nothing about the user, and the
// badges of the people on screen are looked up on the device. The table is used only with the server's signature, a
// picture only when its hash is the one the table names.

final class BubblesNickBadgeLock {
    private let lock = NSLock()

    func withLock<T>(_ f: () throws -> T) rethrows -> T {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return try f()
    }
}

final class BubblesNickBadgeService: NSObject {
    static let shared = BubblesNickBadgeService()

    static let baseURL = "https://badges.gconnect.cc/"
    private static let signatureHeader = "X-GTok-Sig"
    static let signatureContext = "GCONNECT-TG-BADGES/1\n"
    /// The key (X9.63, P-256) the table is signed with.
    private static let signingKey = Data([0x04, 0x98, 0x45, 0x6a, 0x58, 0xf9, 0xd7, 0x7b, 0x7c, 0xd4, 0x39, 0x80, 0x90, 0x48, 0x57, 0x08, 0x57, 0xa8, 0xd1, 0x2a, 0x01, 0xd9, 0x52, 0xe9, 0x0d, 0xf4, 0xa5, 0x82, 0x6e, 0x32, 0xb2, 0x9a, 0x7d, 0xd9, 0xf1, 0xc4, 0x59, 0xad, 0x9e, 0xe4, 0xc7, 0x6d, 0x7f, 0x90, 0x98, 0x4a, 0xfe, 0x0f, 0xdb, 0x88, 0x94, 0xb2, 0x2a, 0xa8, 0x74, 0x90, 0xbb, 0xab, 0x49, 0x3f, 0x96, 0x86, 0x69, 0x10, 0x7a])
    private static let syncInterval: Double = 5.0 * 60.0
    private static let maxTableBytes = 8 * 1024 * 1024
    private static let maxImageBytes = 2 * 1024 * 1024

    private struct CacheFile: Codable {
        let etag: String?
        let signature: String
        let body: Data
    }

    /// How the app's own requests may go out: past a proxy that cannot carry them they do not go at all.
    private enum Route: Equatable {
        case unknown
        case direct
        case socks(host: String, port: Int, username: String?, password: String?)
        case blocked
    }

    private let queue = Queue(name: "bubbles.nickBadge", qos: .utility)
    private let lock = BubblesNickBadgeLock()
    // Under the lock.
    private var table = BubblesNickBadgeTable.empty
    private var images: [String: UIImage] = [:]
    private var isEnabled = false

    // Queue only.
    private var etag: String?
    private var didLoadCache = false
    private var route: Route = .unknown
    private var session: URLSession?
    private var isSyncing = false
    private var lastSyncTime: Double = 0.0
    private var pendingImages = Set<String>()
    private var imageFailures: [String: (count: Int, retryAt: Double)] = [:]

    // Main thread only.
    private var proxyDisposable: Disposable?

    private static var directory: URL? {
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("BubblesNickBadge", isDirectory: true)
    }

    // MARK: - Reading, from any thread

    func badge(for peerId: EnginePeer.Id) -> BubblesNickBadge? {
        guard peerId.namespace == Namespaces.Peer.CloudUser else {
            return nil
        }
        return self.lock.withLock {
            return self.isEnabled ? self.table.badges[peerId.id._internalGetInt64Value()] : nil
        }
    }

    /// A custom badge's picture; nil, and it starts loading, when it is not in memory.
    func image(id: String) -> UIImage? {
        if let image = self.lock.withLock({ self.images[id] }) {
            return image
        }
        self.queue.async {
            self.loadImage(id)
        }
        return nil
    }

    // MARK: - Lifecycle

    func start(accountManager: AccountManager<TelegramAccountManagerTypes>) {
        assert(Thread.isMainThread)
        guard self.proxyDisposable == nil else {
            return
        }
        self.lock.withLock {
            self.isEnabled = BubblesTabSettings.showNickBadges
        }
        self.queue.async {
            self.loadCacheIfNeeded()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(self.settingsChanged), name: BubblesTabSettings.didChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        self.proxyDisposable = (accountManager.sharedData(keys: [SharedDataKeys.proxySettings])
        |> map { sharedData -> Route in
            guard let server = sharedData.entries[SharedDataKeys.proxySettings]?.get(ProxySettings.self)?.effectiveActiveServer else {
                return .direct
            }
            if case let .socks5(username, password) = server.connection {
                return .socks(host: server.host, port: Int(server.port), username: username, password: password)
            }
            return .blocked
        }
        |> distinctUntilChanged
        |> deliverOn(self.queue)).start(next: { [weak self] route in
            guard let self else {
                return
            }
            self.route = route
            self.session?.invalidateAndCancel()
            self.session = nil
            self.isSyncing = false
            self.pendingImages.removeAll()
            self.lastSyncTime = 0.0
            self.sync()
        })
    }

    @objc private func becameActive() {
        self.queue.async {
            self.sync()
        }
    }

    @objc private func settingsChanged() {
        let isEnabled = BubblesTabSettings.showNickBadges
        let changed = self.lock.withLock { () -> Bool in
            let changed = self.isEnabled != isEnabled
            self.isEnabled = isEnabled
            return changed
        }
        guard changed else {
            return
        }
        self.notifyChanged()
        self.queue.async {
            self.loadCacheIfNeeded()
            self.sync()
        }
    }

    private func notifyChanged() {
        Queue.mainQueue().async {
            BubblesNickBadges.refreshVisible()
        }
    }

    // MARK: - Table, on the queue

    static func isValidSignature(_ signature: String, body: Data) -> Bool {
        guard let signatureData = Data(base64Encoded: signature.trimmingCharacters(in: .whitespaces)), let value = try? P256.Signing.ECDSASignature(derRepresentation: signatureData), let key = try? P256.Signing.PublicKey(x963Representation: BubblesNickBadgeService.signingKey) else {
            return false
        }
        return key.isValidSignature(value, for: Data(BubblesNickBadgeService.signatureContext.utf8) + body)
    }

    private func loadCacheIfNeeded() {
        guard !self.didLoadCache, self.lock.withLock({ self.isEnabled }) else {
            return
        }
        self.didLoadCache = true
        guard let url = BubblesNickBadgeService.directory?.appendingPathComponent("table.json"), let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(CacheFile.self, from: data), BubblesNickBadgeService.isValidSignature(file.signature, body: file.body), let table = BubblesNickBadgeParser.parse(file.body) else {
            return
        }
        self.etag = file.etag
        self.install(table)
    }

    private func install(_ table: BubblesNickBadgeTable) {
        let imageIds = Set(table.badges.values.compactMap { $0.imageId })
        self.lock.withLock {
            self.table = table
            self.images = self.images.filter { imageIds.contains($0.key) }
        }
        self.notifyChanged()
    }

    /// The table, at most every five minutes while the app is used; unchanged, it is a 304 without a body.
    private func sync() {
        let time = CFAbsoluteTimeGetCurrent()
        guard self.lock.withLock({ self.isEnabled }), !self.isSyncing, time - self.lastSyncTime >= BubblesNickBadgeService.syncInterval else {
            return
        }
        let started = self.fetch(path: "v1/tg/badges", etag: self.etag, maxBytes: BubblesNickBadgeService.maxTableBytes, completion: { [weak self] response, data in
            guard let self else {
                return
            }
            self.isSyncing = false
            guard let response, response.statusCode == 200, let data, let signature = response.value(forHTTPHeaderField: BubblesNickBadgeService.signatureHeader), BubblesNickBadgeService.isValidSignature(signature, body: data), let table = BubblesNickBadgeParser.parse(data) else {
                return
            }
            // An older signed table, played again, never replaces a newer one.
            if table.timestamp < self.lock.withLock({ self.table.timestamp }) {
                return
            }
            self.etag = response.value(forHTTPHeaderField: "ETag")
            if let encoded = try? JSONEncoder().encode(CacheFile(etag: self.etag, signature: signature, body: data)) {
                self.store(encoded, name: "table.json")
            }
            self.install(table)
        })
        if started {
            self.isSyncing = true
            self.lastSyncTime = time
        }
    }

    // MARK: - Pictures, on the queue

    private func loadImage(_ id: String) {
        guard BubblesNickBadgeParser.isImageId(id), !self.pendingImages.contains(id), self.lock.withLock({ self.images[id] == nil }) else {
            return
        }
        if let url = BubblesNickBadgeService.directory?.appendingPathComponent(id + ".png"), let data = try? Data(contentsOf: url), let image = BubblesNickBadgeService.decodeImage(data, id: id) {
            self.install(image, id: id)
            return
        }
        if let failure = self.imageFailures[id], CFAbsoluteTimeGetCurrent() < failure.retryAt {
            return
        }
        let started = self.fetch(path: "v1/img/" + id + ".png", etag: nil, maxBytes: BubblesNickBadgeService.maxImageBytes, completion: { [weak self] response, data in
            guard let self else {
                return
            }
            self.pendingImages.remove(id)
            guard response?.statusCode == 200, let data, let image = BubblesNickBadgeService.decodeImage(data, id: id) else {
                // Not again on every redraw: a minute, doubling, up to six hours.
                let count = (self.imageFailures[id]?.count ?? 0) + 1
                self.imageFailures[id] = (count, CFAbsoluteTimeGetCurrent() + min(6.0 * 60.0 * 60.0, 60.0 * pow(2.0, Double(count - 1))))
                return
            }
            self.imageFailures.removeValue(forKey: id)
            self.store(data, name: id + ".png")
            self.install(image, id: id)
        })
        if started {
            self.pendingImages.insert(id)
        }
    }

    private func install(_ image: UIImage, id: String) {
        self.lock.withLock {
            self.images[id] = image
        }
        self.notifyChanged()
    }

    /// The picture, at most 96 px tall: a badge is one line high.
    private static func decodeImage(_ data: Data, id: String) -> UIImage? {
        let hash = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
        guard hash == id, let image = UIImage(data: data), image.size.width > 0.0, image.size.height > 0.0 else {
            return nil
        }
        let height = min(96.0, image.size.height * image.scale)
        let width = max(1.0, (image.size.width / image.size.height * height).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        format.opaque = false
        let size = CGSize(width: width / 3.0, height: height / 3.0)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: CGPoint(), size: size))
        }
    }

    // MARK: - Files and requests, on the queue

    private func store(_ data: Data, name: String) {
        guard let directory = BubblesNickBadgeService.directory else {
            return
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
    }

    /// False when nothing may be requested now. `completion` comes on the queue.
    private func fetch(path: String, etag: String?, maxBytes: Int, completion: @escaping (HTTPURLResponse?, Data?) -> Void) -> Bool {
        guard let url = URL(string: BubblesNickBadgeService.baseURL + path) else {
            return false
        }
        let session: URLSession
        if let current = self.session {
            session = current
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCredentialStorage = nil
            configuration.timeoutIntervalForRequest = 30.0
            switch self.route {
            case .unknown, .blocked:
                return false
            case .direct:
                break
            case let .socks(host, port, username, password):
                // The `kCFNetworkProxiesSOCKS*` constants are macOS only; iOS reads their values.
                var proxy: [AnyHashable: Any] = [
                    "SOCKSEnable": 1,
                    "SOCKSProxy": host,
                    "SOCKSPort": port,
                    kCFStreamPropertySOCKSVersion as String: kCFStreamSocketSOCKSVersion5 as String
                ]
                if let username, !username.isEmpty {
                    proxy[kCFStreamPropertySOCKSUser as String] = username
                }
                if let password, !password.isEmpty {
                    proxy[kCFStreamPropertySOCKSPassword as String] = password
                }
                configuration.connectionProxyDictionary = proxy
            }
            session = URLSession(configuration: configuration)
            self.session = session
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30.0)
        request.setValue("Bubbles", forHTTPHeaderField: "User-Agent")
        if let etag {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        let queue = self.queue
        session.dataTask(with: request, completionHandler: { [weak self] data, response, _ in
            queue.async {
                // A request of a session the proxy's change ended is not this one's.
                guard let self, self.session === session || self.session == nil else {
                    return
                }
                completion(response as? HTTPURLResponse, data.flatMap { $0.count <= maxBytes ? $0 : nil })
            }
        }).resume()
        return true
    }
}
