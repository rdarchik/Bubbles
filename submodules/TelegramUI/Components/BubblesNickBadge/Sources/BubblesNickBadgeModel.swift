import Foundation

// From Ghostgram (GPL v2).

// The GCONNECT badge table as the server signs it (`GET v1/tg/badges`):
//
//     {"s":"tg","v":<version>,"ts":<unix seconds>,
//      "b":{"<telegram user id>":{"k":"s|d|c","i":"<picture id>","t":0|1,"c":"RRGGBB","x":"<text>"}},
//      "img":{"<picture id>":[width,height]}}
//
// k: s — supporter (ghost), d — GCONNECT team (ghost in a rosette), c — the owner's own picture.
// A picture id is 16 lowercase hex digits: the first half of the picture's sha256.

enum BubblesNickBadgeKind: UInt8 {
    case supporter = 0
    case team = 1
    case custom = 2
}

/// One row of the table: what is drawn next to a name.
struct BubblesNickBadge: Equatable {
    let kind: BubblesNickBadgeKind
    /// `custom` only.
    let imageId: String?
    /// `custom` only: recolour the picture with `colorRGB`.
    let tinted: Bool
    /// 0xRRGGBB picked by the owner in the bot.
    let colorRGB: UInt32
    /// The owner's own line for the bulletin, already cleaned (plain text, one line, ≤ 160).
    let text: String?

    static let defaultColorRGB: UInt32 = 0xFE2C55
}

/// The installed table. Immutable; replaced as a whole.
final class BubblesNickBadgeTable {
    let version: Int64
    /// Unix seconds the server built it. An older table never replaces a newer one.
    let timestamp: Int64
    let badges: [Int64: BubblesNickBadge]

    init(version: Int64, timestamp: Int64, badges: [Int64: BubblesNickBadge]) {
        self.version = version
        self.timestamp = timestamp
        self.badges = badges
    }

    static let empty = BubblesNickBadgeTable(version: 0, timestamp: 0, badges: [:])
}

enum BubblesNickBadgeParser {
    static let scope = "tg"
    static let textLimit = 160

    static func isImageId(_ value: String) -> Bool {
        let utf8 = value.utf8
        if utf8.count != 16 {
            return false
        }
        for byte in utf8 {
            let isDigit = byte >= 0x30 && byte <= 0x39
            let isHexLetter = byte >= 0x61 && byte <= 0x66
            if !isDigit && !isHexLetter {
                return false
            }
        }
        return true
    }

    private static func color(_ value: Any?) -> UInt32? {
        guard let string = value as? String, string.utf8.count == 6 else {
            return nil
        }
        return UInt32(string, radix: 16)
    }

    private static func int64(_ value: Any?) -> Int64? {
        if let number = value as? NSNumber {
            return number.int64Value
        }
        if let string = value as? String {
            return Int64(string)
        }
        return nil
    }

    /// The owner's line as it may be shown: no control or direction-override characters (they would
    /// let a line pretend to be someone else's text), no line breaks, at most `textLimit` characters.
    static func cleanText(_ value: Any?) -> String? {
        guard let raw = value as? String else {
            return nil
        }
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            switch scalar.value {
            case 0x0A, 0x0D, 0x09:
                scalars.append(" ")
            case 0x00 ... 0x1F, 0x7F ... 0x9F:
                continue
            case 0x200E, 0x200F, 0x202A ... 0x202E, 0x2066 ... 0x2069:
                continue
            default:
                scalars.append(scalar)
            }
        }
        let text = String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return nil
        }
        if text.count > BubblesNickBadgeParser.textLimit {
            return String(text.prefix(BubblesNickBadgeParser.textLimit))
        }
        return text
    }

    /// A body whose signature was already checked. Nil when it is not a Telegram table.
    static func parse(_ body: Data) -> BubblesNickBadgeTable? {
        guard let root = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            return nil
        }
        guard (root["s"] as? String) == BubblesNickBadgeParser.scope, let rows = root["b"] as? [String: Any] else {
            return nil
        }
        let pictures = root["img"] as? [String: Any] ?? [:]
        var badges: [Int64: BubblesNickBadge] = [:]
        badges.reserveCapacity(rows.count)
        for (key, value) in rows {
            guard let userId = Int64(key), userId > 0, let row = value as? [String: Any] else {
                continue
            }
            var kind: BubblesNickBadgeKind
            switch row["k"] as? String {
            case "d":
                kind = .team
            case "c":
                kind = .custom
            default:
                kind = .supporter
            }
            var imageId: String?
            var tinted = false
            if kind == .custom {
                // A picture still under review, or one the table does not describe, is drawn as the
                // supporter ghost — exactly what the server itself would show.
                if let id = row["i"] as? String, BubblesNickBadgeParser.isImageId(id), let size = pictures[id] as? [Any], size.count == 2 {
                    imageId = id
                    tinted = (row["t"] as? NSNumber)?.boolValue ?? false
                } else {
                    kind = .supporter
                }
            }
            badges[userId] = BubblesNickBadge(
                kind: kind,
                imageId: imageId,
                tinted: tinted,
                colorRGB: BubblesNickBadgeParser.color(row["c"]) ?? BubblesNickBadge.defaultColorRGB,
                text: BubblesNickBadgeParser.cleanText(row["x"])
            )
        }
        return BubblesNickBadgeTable(
            version: BubblesNickBadgeParser.int64(root["v"]) ?? 0,
            timestamp: BubblesNickBadgeParser.int64(root["ts"]) ?? 0,
            badges: badges
        )
    }
}
