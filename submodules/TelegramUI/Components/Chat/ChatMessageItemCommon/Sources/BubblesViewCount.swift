import Foundation
import TelegramCore

/// Bubbles: only a post in its own channel keeps its time for the views beside it. A post forwarded to another chat
/// carries the views too, and there they must not bring the time and the checks back.
public func bubblesShowsViewCount(message: EngineRawMessage) -> Bool {
    if let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info {
        return true
    }
    return false
}
