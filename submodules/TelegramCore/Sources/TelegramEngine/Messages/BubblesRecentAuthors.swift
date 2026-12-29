import Foundation
import Postbox
import SwiftSignalKit

public extension TelegramEngine.Messages {
    /// Bubbles: the last people to write in a group, the newest first, without the account itself: the faces around a
    /// pinned group. Reads the chat's stored history and fetches what is missing of its newest messages; marks nothing as
    /// read. Ends once `limit` people are found or the newest messages have been looked through.
    func bubblesRecentIncomingAuthors(peerId: EnginePeer.Id, limit: Int) -> Signal<[EnginePeer], NoError> {
        let updates = self.account.viewTracker.aroundMessageHistoryViewForLocation(.peer(peerId: peerId, threadId: nil), index: .upperBound, anchorIndex: .upperBound, count: 40, fixedCombinedReadStates: nil)
        |> map { view, _, _ -> (authors: [EnginePeer], isComplete: Bool) in
            var authors: [EnginePeer] = []
            for entry in view.entries.reversed() {
                let message = entry.message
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
            return (authors, authors.count >= limit || (!view.isLoading && !view.holeEarlier))
        }
        return updates
        |> take(until: { value in
            return SignalTakeAction(passthrough: true, complete: value.isComplete)
        })
        |> map { $0.authors }
        |> timeout(15.0, queue: Queue.concurrentDefaultQueue(), alternate: .complete())
    }
}
