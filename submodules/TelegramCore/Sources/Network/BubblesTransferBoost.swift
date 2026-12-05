import Foundation

/// Bubbles: transfer boost (from ghostgram's SG-F6/SG-F7). Larger file parts and more of them at once, which is
/// what the server grants Premium. The server may answer with FLOOD_PREMIUM_WAIT; the fetch and upload loops wait
/// and retry. Files up to 1 MB keep the stock parameters (avatars, thumbnails gain nothing).
public enum BubblesTransferBoost {
    public enum DownloadMode: String {
        case off
        case medium
        case maximum
    }

    public static let downloadModeKey = "bubbles.transfer.downloadBoost"
    public static let uploadBoostKey = "bubbles.transfer.uploadBoost"

    static let minimumBoostedFileSize: Int64 = 1024 * 1024

    public static var downloadMode: DownloadMode {
        get {
            return UserDefaults.standard.string(forKey: downloadModeKey).flatMap(DownloadMode.init(rawValue:)) ?? .off
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: downloadModeKey)
        }
    }

    public static var uploadBoost: Bool {
        get {
            return UserDefaults.standard.bool(forKey: uploadBoostKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: uploadBoostKey)
        }
    }

    /// Part sizes must be divisible by 4 KB and divide 1 MB.
    static func partSize(_ partSize: Int64, fileSize: Int64?) -> Int64 {
        guard let fileSize, fileSize > minimumBoostedFileSize else {
            return partSize
        }
        switch downloadMode {
        case .off:
            return partSize
        case .medium:
            return max(partSize, 512 * 1024)
        case .maximum:
            return max(partSize, 1024 * 1024)
        }
    }

    static func pendingParts(_ pendingParts: Int, fileSize: Int64?) -> Int {
        guard let fileSize, fileSize > minimumBoostedFileSize else {
            return pendingParts
        }
        switch downloadMode {
        case .off:
            return pendingParts
        case .medium:
            return max(pendingParts, 8)
        case .maximum:
            return max(pendingParts, 12)
        }
    }

    static func uploadParameters(useLargerParts: Bool, increaseParallelParts: Bool) -> (Bool, Bool) {
        if uploadBoost {
            return (true, true)
        }
        return (useLargerParts, increaseParallelParts)
    }
}
