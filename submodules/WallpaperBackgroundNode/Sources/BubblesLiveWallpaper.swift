import Foundation
import UIKit
import AVFoundation
import Photos
import TelegramCore

/// Bubbles: a custom wallpaper picked from a Live Photo keeps the photo's motion. The wallpaper itself is the
/// ordinary still image (a local `.image` wallpaper); beside it, keyed by the still's local resource id, we keep the
/// Live Photo's paired video and the crop the user chose, as a fraction of the frame. The still is the video's last
/// frame, not the Live Photo's key photo, so a chat's background plays the video once when it appears and it ends
/// exactly on the still that then stays, as the Lock Screen does.
public enum BubblesLiveWallpaper {
    public struct Entry {
        public let videoURL: URL
        /// The part of the video that the still shows, as fractions of the video's displayed size.
        public let crop: CGRect
    }

    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("bubbles-live-wallpapers", isDirectory: true)
    }

    private static func key(_ resourceId: String) -> String {
        return resourceId.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
    }

    private static func videoURL(_ resourceId: String) -> URL {
        return self.directory.appendingPathComponent("\(self.key(resourceId)).mov")
    }

    private static func cropURL(_ resourceId: String) -> URL {
        return self.directory.appendingPathComponent("\(self.key(resourceId)).json")
    }

    /// The stored Live Photo video of a photo wallpaper: the local `.image` one just picked, or the `.file` that the
    /// upload turns it into (`move(from:to:)` follows it there).
    public static func entry(for wallpaper: TelegramWallpaper) -> Entry? {
        switch wallpaper {
        case let .image(representations, settings):
            guard !settings.blur, let representation = representations.max(by: { $0.dimensions.width * $0.dimensions.height < $1.dimensions.width * $1.dimensions.height }) else {
                return nil
            }
            return self.entry(resourceId: representation.resource.id.stringRepresentation)
        case let .file(file):
            guard !file.isPattern, !file.settings.blur else {
                return nil
            }
            return self.entry(resourceId: file.file.resource.id.stringRepresentation)
        default:
            return nil
        }
    }

    /// Keeps a Live Photo video with its wallpaper when the upload gives the still a new resource id.
    public static func move(from fromResourceId: String, to toResourceId: String) {
        let fileManager = FileManager.default
        guard fromResourceId != toResourceId, fileManager.fileExists(atPath: self.videoURL(fromResourceId).path) else {
            return
        }
        try? fileManager.removeItem(at: self.videoURL(toResourceId))
        try? fileManager.removeItem(at: self.cropURL(toResourceId))
        try? fileManager.moveItem(at: self.videoURL(fromResourceId), to: self.videoURL(toResourceId))
        try? fileManager.moveItem(at: self.cropURL(fromResourceId), to: self.cropURL(toResourceId))
    }

    public static func entry(resourceId: String) -> Entry? {
        let videoURL = self.videoURL(resourceId)
        guard FileManager.default.fileExists(atPath: videoURL.path) else {
            return nil
        }
        var crop = CGRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)
        if let data = try? Data(contentsOf: self.cropURL(resourceId)), let values = try? JSONDecoder().decode([Double].self, from: data), values.count == 4 {
            crop = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        }
        return Entry(videoURL: videoURL, crop: crop)
    }

    /// Whether the picked asset is a Live Photo whose video can be kept.
    public static func isLivePhoto(_ asset: PHAsset) -> Bool {
        return asset.mediaSubtypes.contains(.photoLive)
    }

    /// Writes the asset's paired video to a temporary file beside the stored ones; nil if it has none or it fails.
    public static func exportPairedVideo(asset: PHAsset, completion: @escaping (URL?) -> Void) {
        guard self.isLivePhoto(asset), let resource = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .pairedVideo || $0.type == .fullSizePairedVideo }) else {
            completion(nil)
            return
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        let temporary = self.directory.appendingPathComponent("pending-\(UInt32.random(in: 0 ... .max)).mov")
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        PHAssetResourceManager.default().writeData(for: resource, toFile: temporary, options: options, completionHandler: { error in
            if error != nil {
                try? FileManager.default.removeItem(at: temporary)
                completion(nil)
            } else {
                completion(temporary)
            }
        })
    }

    /// The video's last frame, upright: the wallpaper's still, so the video ends exactly on what then stays.
    public static func lastFrame(of url: URL) -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let duration = asset.duration
        guard duration.isValid, duration.seconds > 0.0 else {
            return nil
        }
        // A hair before the end: the end itself is past the last frame.
        let time = CMTimeSubtract(duration, CMTime(value: 1, timescale: 60))
        guard let image = try? generator.copyCGImage(at: time, actualTime: nil) else {
            return nil
        }
        return UIImage(cgImage: image)
    }

    /// Keeps the exported video for the wallpaper still with `resourceId`. `crop` is the chosen part of the frame as
    /// fractions of its size. Older Live Photo videos are removed: only the current wallpaper keeps one.
    public static func store(videoAt temporary: URL, resourceId: String, crop: CGRect) {
        let fileManager = FileManager.default
        if let contents = try? fileManager.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil) {
            for url in contents where url != temporary {
                try? fileManager.removeItem(at: url)
            }
        }
        try? fileManager.moveItem(at: temporary, to: self.videoURL(resourceId))
        let values = [Double(crop.minX), Double(crop.minY), Double(crop.width), Double(crop.height)]
        if let data = try? JSONEncoder().encode(values) {
            try? data.write(to: self.cropURL(resourceId))
        }
    }

    /// Removes a video exported for a wallpaper that was not set after all.
    public static func discard(videoAt temporary: URL) {
        try? FileManager.default.removeItem(at: temporary)
    }
}

/// Plays a Live Photo wallpaper's video once over the still, then fades back to it.
final class BubblesLiveWallpaperLayer: CALayer {
    private let entry: BubblesLiveWallpaper.Entry
    private let playerLayer: AVPlayerLayer
    private let player: AVPlayer
    private var videoSize: CGSize?
    private var endObserver: NSObjectProtocol?
    private var readyObservation: NSKeyValueObservation?
    private var slowdownObserver: Any?
    private var didPlay = false
    /// False for the copies Core Animation makes (`init(layer:)`): they share the player and must not pause it.
    private let ownsPlayer: Bool

    init(entry: BubblesLiveWallpaper.Entry) {
        self.entry = entry
        let item = AVPlayerItem(url: entry.videoURL)
        self.player = AVPlayer(playerItem: item)
        self.player.isMuted = true
        self.player.preventsDisplaySleepDuringVideoPlayback = false
        self.player.actionAtItemEnd = .pause
        self.playerLayer = AVPlayerLayer(player: self.player)
        self.playerLayer.videoGravity = .resize
        self.ownsPlayer = true
        super.init()

        self.masksToBounds = true
        self.opacity = 0.0
        self.addSublayer(self.playerLayer)

        // A local file of a few MB: reading its track synchronously is cheap.
        if let track = AVURLAsset(url: entry.videoURL).tracks(withMediaType: .video).first {
            let size = track.naturalSize.applying(track.preferredTransform)
            self.videoSize = CGSize(width: abs(size.width), height: abs(size.height))
        }

        self.endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main, using: { [weak self] _ in
            self?.finish()
        })
        // The first frame shows as soon as it is decoded, before the chat is on screen, so the chat comes in on the
        // video's start rather than cutting from the still (its last frame) to it when playback begins.
        self.readyObservation = self.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new], changeHandler: { [weak self] playerLayer, _ in
            guard playerLayer.isReadyForDisplay else {
                return
            }
            DispatchQueue.main.async {
                guard let self, !self.didPlay, self.opacity == 0.0 else {
                    return
                }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.opacity = 1.0
                CATransaction.commit()
            }
        })
    }

    override init(layer: Any) {
        let other = layer as! BubblesLiveWallpaperLayer
        self.entry = other.entry
        self.player = other.player
        self.playerLayer = other.playerLayer
        self.ownsPlayer = false
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let endObserver = self.endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if self.ownsPlayer {
            if let slowdownObserver = self.slowdownObserver {
                self.player.removeTimeObserver(slowdownObserver)
            }
            self.player.pause()
        }
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        self.layoutPlayer()
    }

    /// Lays the video out so that its cropped part fills the layer as the still does (aspect fill).
    private func layoutPlayer() {
        let bounds = self.bounds
        guard let videoSize = self.videoSize, bounds.width > 0.0, bounds.height > 0.0 else {
            return
        }
        let crop = self.entry.crop
        let cropSize = CGSize(width: max(1.0, crop.width * videoSize.width), height: max(1.0, crop.height * videoSize.height))
        let scale = max(bounds.width / cropSize.width, bounds.height / cropSize.height)
        let origin = CGPoint(
            x: (bounds.width - cropSize.width * scale) / 2.0 - crop.minX * videoSize.width * scale,
            y: (bounds.height - cropSize.height * scale) / 2.0 - crop.minY * videoSize.height * scale
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.playerLayer.frame = CGRect(origin: origin, size: CGSize(width: videoSize.width * scale, height: videoSize.height * scale))
        CATransaction.commit()
    }

    /// Plays the video once; does nothing on later calls.
    func playOnce() {
        guard !self.didPlay else {
            return
        }
        self.didPlay = true
        self.player.seek(to: .zero)
        self.player.play()
        self.startSlowdown()
        if self.opacity == 0.0 {
            // Not decoded in time to show the first frame early: fade in over the still.
            self.opacity = 1.0
            self.animate(from: 0.0 as NSNumber, to: 1.0 as NSNumber, keyPath: "opacity", duration: 0.25)
        }
    }

    /// Over the video's last part the playback rate eases down from normal speed to a crawl, so the motion settles
    /// onto the still instead of stopping dead on it.
    private func startSlowdown() {
        let duration = self.player.currentItem?.asset.duration.seconds ?? 0.0
        guard duration.isFinite, duration > 0.3 else {
            return
        }
        let slowdownLength = min(0.9, duration * 0.4)
        let slowdownStart = duration - slowdownLength
        // Not slower: a Live Photo is 30 fps, so below about a third of the speed its frames visibly step.
        let minimumRate: Float = 0.35
        self.slowdownObserver = self.player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 60), queue: .main, using: { [weak self] time in
            guard let self, self.player.rate > 0.0 else {
                return
            }
            let t = time.seconds
            guard t > slowdownStart else {
                return
            }
            let p = min(1.0, (t - slowdownStart) / slowdownLength)
            // Smoothstep: the slowing starts gently and levels out at the end.
            let eased = p * p * (3.0 - 2.0 * p)
            let rate = 1.0 - (1.0 - minimumRate) * Float(eased)
            if abs(self.player.rate - rate) > 0.01 {
                self.player.rate = rate
            }
        })
    }

    private func finish() {
        if let slowdownObserver = self.slowdownObserver {
            self.slowdownObserver = nil
            self.player.removeTimeObserver(slowdownObserver)
        }
        // The video ends on the still itself, so it can go without a visible change.
        self.opacity = 0.0
        self.animate(from: 1.0 as NSNumber, to: 0.0 as NSNumber, keyPath: "opacity", duration: 0.2)
    }

    private func animate(from: NSNumber, to: NSNumber, keyPath: String, duration: Double) {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        self.add(animation, forKey: keyPath)
    }
}
