import Foundation
import Postbox
import SwiftSignalKit

public extension TelegramEngine.Messages {
    /// Bubbles: the people whose messages in a group are unread, the newest first: the faces around a pinned group. One
    /// person writing is one face; reading the chat starts over. Reads the chat's stored history and fetches what is
    /// missing of its newest messages; marks nothing as read. Ends once `limit` people are found, a read message is
    /// reached or the newest messages have been looked through.
    func bubblesUnreadAuthors(peerId: EnginePeer.Id, limit: Int) -> Signal<[EnginePeer], NoError> {
        let updates = self.account.viewTracker.aroundMessageHistoryViewForLocation(.peer(peerId: peerId, threadId: nil), index: .upperBound, anchorIndex: .upperBound, count: 40, fixedCombinedReadStates: nil)
        |> map { view, _, _ -> (authors: [EnginePeer], isComplete: Bool) in
            // The entries' own `isRead` is about outgoing messages: incoming ones always say false there. An unknown
            // read state counts as read, so nobody is shown for messages that may have been seen.
            var readStates: [PeerId: CombinedPeerReadState] = [:]
            if case let .peer(states) = view.transientReadStates {
                readStates = states
            }
            var authors: [EnginePeer] = []
            var reachedRead = false
            for entry in view.entries.reversed() {
                let message = entry.message
                if message.flags.contains(.Incoming) && readStates[message.id.peerId]?.isIncomingMessageIndexRead(message.index) != false {
                    reachedRead = true
                    break
                }
                guard message.flags.contains(.Incoming), let author = message.author, !message.media.contains(where: { $0 is TelegramMediaAction }) else {
                    continue
                }
                if !authors.contains(where: { $0.id == author.id }) {
                    authors.append(EnginePeer(author))
                    if authors.count == limit {
                        break
                    }
                }
            }
            return (authors, authors.count >= limit || reachedRead || (!view.isLoading && !view.holeEarlier))
        }
        return updates
        |> take(until: { value in
            return SignalTakeAction(passthrough: true, complete: value.isComplete)
        })
        |> map { $0.authors }
        |> timeout(15.0, queue: Queue.concurrentDefaultQueue(), alternate: .complete())
    }
}
