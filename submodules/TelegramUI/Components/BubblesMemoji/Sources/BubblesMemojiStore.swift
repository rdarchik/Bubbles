import Foundation
import UIKit

/// Who stands in for the face: one of Apple's Animoji, or a Memoji made in Bubbles.
public enum BubblesMemojiCharacter: Hashable {
    case animoji(String)
    case own(String)

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[1].isEmpty else {
            return nil
        }
        switch parts[0] {
        case "animoji":
            self = .animoji(parts[1])
        case "own":
            self = .own(parts[1])
        default:
            return nil
        }
    }

    var rawValue: String {
        switch self {
        case let .animoji(name):
            return "animoji:\(name)"
        case let .own(id):
            return "own:\(id)"
        }
    }
}

/// The Memoji made in Bubbles, on this device: iOS does not give other apps the user's own ones. Main thread only.
public final class BubblesMemojiStore {
    public static let shared = BubblesMemojiStore(
        directory: (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())).appendingPathComponent("bubbles-memoji", isDirectory: true),
        defaults: .standard
    )

    private let directory: URL
    private let defaults: UserDefaults

    init(directory: URL, defaults: UserDefaults) {
        self.directory = directory
        self.defaults = defaults
    }

    /// Whether round videos were last recorded with a character: the camera opens the way it was left.
    public var isEnabledForRoundVideo: Bool {
        get { return self.defaults.bool(forKey: "bubbles.memoji.roundVideo") }
        set { self.defaults.set(newValue, forKey: "bubbles.memoji.roundVideo") }
    }

    /// Whether the character was last worn as a mask over the camera's picture.
    public var isMaskEnabledForRoundVideo: Bool {
        get { return self.defaults.bool(forKey: "bubbles.memoji.mask") }
        set { self.defaults.set(newValue, forKey: "bubbles.memoji.mask") }
    }

    public var selected: BubblesMemojiCharacter {
        get {
            if let character = self.defaults.string(forKey: "bubbles.memoji.selected").flatMap(BubblesMemojiCharacter.init(rawValue:)) {
                if case let .own(id) = character, !self.own.contains(id) {
                    return .animoji("fox")
                }
                return character
            }
            return .animoji("fox")
        }
        set {
            self.defaults.set(newValue.rawValue, forKey: "bubbles.memoji.selected")
        }
    }

    /// The ids of the Memoji made here, the newest first.
    private(set) var own: [String] {
        get { return self.defaults.stringArray(forKey: "bubbles.memoji.own") ?? [] }
        set { self.defaults.set(newValue, forKey: "bubbles.memoji.own") }
    }

    private func dataUrl(_ id: String) -> URL {
        return self.directory.appendingPathComponent("\(id).memoji")
    }

    private func thumbnailUrl(_ id: String) -> URL {
        return self.directory.appendingPathComponent("\(id).png")
    }

    var editorDirectory: URL {
        return self.directory.appendingPathComponent("editor", isDirectory: true)
    }

    @discardableResult
    func add(_ data: Data) -> BubblesMemojiCharacter? {
        let id = UUID().uuidString
        do {
            try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
            try data.write(to: self.dataUrl(id), options: .atomic)
        } catch {
            return nil
        }
        self.own = [id] + self.own
        return .own(id)
    }

    func remove(_ id: String) {
        self.own = self.own.filter { $0 != id }
        try? FileManager.default.removeItem(at: self.dataUrl(id))
        try? FileManager.default.removeItem(at: self.thumbnailUrl(id))
    }

    func data(_ id: String) -> Data? {
        return try? Data(contentsOf: self.dataUrl(id))
    }

    func thumbnail(_ id: String) -> UIImage? {
        return UIImage(contentsOfFile: self.thumbnailUrl(id).path)
    }

    func setThumbnail(_ image: UIImage, id: String) {
        try? image.pngData()?.write(to: self.thumbnailUrl(id), options: .atomic)
    }
}
