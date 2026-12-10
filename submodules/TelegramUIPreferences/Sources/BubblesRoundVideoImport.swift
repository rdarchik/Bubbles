import Foundation

/// Bubbles: «Send as Video Message», picked in the attachment picker for particular gallery videos (after Ghostgram's
/// GGRoundVideoImport, GPLv2). Kept in memory per asset: the chat converts exactly the marked videos when it sends
/// them, other sends stay as they are. A mark the send never picked up expires.
public final class BubblesRoundVideoImport {
    public static let shared = BubblesRoundVideoImport()

    private let lock = NSLock()
    private var marks: [String: Double] = [:]
    private let lifetime: Double = 10.0 * 60.0

    public func mark(assetIdentifiers: [String]) {
        let now = CFAbsoluteTimeGetCurrent()
        self.lock.lock()
        self.marks = self.marks.filter { now - $0.value < self.lifetime }
        for identifier in assetIdentifiers {
            self.marks[identifier] = now
        }
        self.lock.unlock()
    }

    /// True once per marked asset.
    public func consume(assetIdentifier: String) -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        guard let timestamp = self.marks.removeValue(forKey: assetIdentifier) else {
            return false
        }
        return now - timestamp < self.lifetime
    }

    public var hasMarks: Bool {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return !self.marks.isEmpty
    }
}
