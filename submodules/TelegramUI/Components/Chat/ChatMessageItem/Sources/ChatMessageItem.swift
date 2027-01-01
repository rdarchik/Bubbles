import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramUIPreferences
import AccountContext
import ChatHistoryEntry
import ChatControllerInteraction
import TelegramPresentationData
import ChatMessageItemCommon

public enum ChatMessageItemContent: Sequence {
    case message(message: EngineRawMessage, read: Bool, selection: ChatHistoryMessageSelection, attributes: ChatMessageEntryAttributes, location: EngineMessageHistoryEntryLocation?)
    case group(messages: [(EngineRawMessage, Bool, ChatHistoryMessageSelection, ChatMessageEntryAttributes, EngineMessageHistoryEntryLocation?)])

    public func effectivelyIncoming(_ accountPeerId: EnginePeer.Id, associatedData: ChatMessageItemAssociatedData? = nil) -> Bool {
        if let subject = associatedData?.subject, case let .messageOptions(_, _, info) = subject {
            if case .forward = info {
                return false
            } else if case let .link(link) = info {
                return link.isCentered
            }
        }
        switch self {
            case let .message(message, _, _, _, _):
                return message.effectivelyIncoming(accountPeerId)
            case let .group(messages):
                return messages[0].0.effectivelyIncoming(accountPeerId)
        }
    }
    
    public var index: EngineMessage.Index {
        switch self {
            case let .message(message, _, _, _, _):
                return message.index
            case let .group(messages):
                return messages[0].0.index
        }
    }
    
    public var firstMessage: EngineRawMessage {
        switch self {
            case let .message(message, _, _, _, _):
                return message
            case let .group(messages):
                return messages[0].0
        }
    }
    
    /// Whether the chat was in selection when this item was made (its messages are selectable).
    public var isInSelection: Bool {
        func isSelectable(_ selection: ChatHistoryMessageSelection) -> Bool {
            if case .selectable = selection {
                return true
            }
            return false
        }
        switch self {
        case let .message(_, _, selection, _, _):
            return isSelectable(selection)
        case let .group(messages):
            return messages.contains(where: { isSelectable($0.2) })
        }
    }
    
    public var firstMessageAttributes: ChatMessageEntryAttributes {
        switch self {
            case let .message(_, _, _, attributes, _):
                return attributes
            case let .group(messages):
                return messages[0].3
        }
    }
    
    public func makeIterator() -> AnyIterator<(EngineRawMessage, ChatMessageEntryAttributes)> {
        var index = 0
        return AnyIterator { () -> (EngineRawMessage, ChatMessageEntryAttributes)? in
            switch self {
                case let .message(message, _, _, attributes, _):
                    if index == 0 {
                        index += 1
                        return (message, attributes)
                    } else {
                        index += 1
                        return nil
                    }
                case let .group(messages):
                    if index < messages.count {
                        let currentIndex = index
                        index += 1
                        return (messages[currentIndex].0, messages[currentIndex].3)
                    } else {
                        return nil
                    }
            }
        }
    }
}

public enum ChatMessageItemAdditionalContent {
    case eventLogPreviousMessage(EngineRawMessage)
    case eventLogPreviousDescription(EngineRawMessage)
    case eventLogPreviousLink(EngineRawMessage)
    case eventLogGroupedMessages([EngineRawMessage], Bool)
}

public struct ChatMessageHeaderSpec: Equatable {
    public var hasDate: Bool
    public var hasTopic: Bool
    /// Bubble mode off: whether the message right above this one, with no date between them, keeps its bubble (see
    /// `ChatMessageMergeFingerprint.keepsBubbleWithoutBubbleMode`). Always false with bubbles.
    public var hasBubbleAbove: Bool
    /// The same for the message right below this one.
    public var hasBubbleBelow: Bool
    /// Bubble mode off: whether the message right above this one is selected, with no date or topic header between them
    /// (its selection band joins this one's). Always false with bubbles.
    public var selectedAbove: Bool
    /// The same for the message right below this one.
    public var selectedBelow: Bool
    /// Bubbles: nothing is below this item (the chat's newest row), where Messages says Delivered/Read.
    public var bubblesIsNewest: Bool = false
    
    public init(hasDate: Bool, hasTopic: Bool, hasBubbleAbove: Bool = false, hasBubbleBelow: Bool = false, selectedAbove: Bool = false, selectedBelow: Bool = false) {
        self.hasDate = hasDate
        self.hasTopic = hasTopic
        self.hasBubbleAbove = hasBubbleAbove
        self.hasBubbleBelow = hasBubbleBelow
        self.selectedAbove = selectedAbove
        self.selectedBelow = selectedBelow
    }
}

public protocol ChatMessageDateHeaderNode: ListViewItemHeaderNode {
    func updateItem(hasDate: Bool, hasPeer: Bool)
}

public protocol ChatMessageAvatarHeaderNode: ListViewItemHeaderNode {
    func updateSelectionState(animated: Bool)
    func updateAvatarIsHidden(isHidden: Bool, transition: ContainedViewLayoutTransition)
}

/// An item that publishes floating headers — a date separator, a gutter avatar.
///
/// `ListViewImpl` reads headers off the NODE (`ListViewItemNode.headers()`), which is enough when a
/// node exists by the time headers matter. `CoreListChatHistoryBackend` needs them from the ITEM:
/// CoreList computes attachment runs over the item collection, before any row view is built.
///
/// Every item BETWEEN messages must publish its headers, not just message items. An item that
/// publishes no key breaks the run, so an unread separator sitting mid-day would split that day into
/// two runs and float two pills for one date.
public protocol ChatHistoryItemWithHeaders {
    var headers: [ListViewItemHeader] { get }
}

public protocol ChatMessageItem: ListViewItem, ChatHistoryItemWithHeaders {
    var presentationData: ChatPresentationData { get }
    var context: AccountContext { get }
    var chatLocation: ChatLocation { get }
    var associatedData: ChatMessageItemAssociatedData { get }
    var controllerInteraction: ChatControllerInteraction { get }
    var content: ChatMessageItemContent { get }
    var disableDate: Bool { get }
    var effectiveAuthorId: EnginePeer.Id? { get }
    var additionalContent: ChatMessageItemAdditionalContent? { get }

    var message: EngineRawMessage { get }
    var read: Bool { get }
    var unsent: Bool { get }
    var sending: Bool { get }
    var failed: Bool { get }
    /// How the message is drawn (a bubble, or the bubble-free mode's flat message, card or service message), decided
    /// once when the item is made (`chatMessageBubbleStyle`).
    var bubbleStyle: ChatMessageBubbleStyle { get }
    
    func merged(with neighbors: ChatHistoryItemNeighbors, isRotated: Bool) -> (top: ChatMessageMerge, bottom: ChatMessageMerge, dateAtBottom: ChatMessageHeaderSpec)
}

public func hasCommentButton(item: ChatMessageItem) -> Bool {
    let firstMessage = item.content.firstMessage
    
    var hasDiscussion = false
    if let channel = firstMessage.peers[firstMessage.id.peerId] as? TelegramChannel, case let .broadcast(info) = channel.info, info.flags.contains(.hasDiscussionGroup) {
        hasDiscussion = true
    }
    if case let .replyThread(replyThreadMessage) = item.chatLocation, replyThreadMessage.effectiveTopId == firstMessage.id {
        hasDiscussion = false
    }

    if firstMessage.adAttribute != nil {
        hasDiscussion = false
    }
    
    if hasDiscussion {
        var canComment = false
        if case .pinnedMessages = item.associatedData.subject {
            canComment = false
        } else if firstMessage.id.namespace == Namespaces.Message.Local {
            canComment = true
        } else {
            for attribute in firstMessage.attributes {
                if let attribute = attribute as? ReplyThreadMessageAttribute, let commentsPeerId = attribute.commentsPeerId {
                    switch item.associatedData.channelDiscussionGroup {
                    case .unknown:
                        canComment = true
                    case let .known(groupId):
                        canComment = groupId == commentsPeerId
                    }
                    break
                }
            }
        }
        
        if canComment {
            return true
        }
    } else if firstMessage.id.peerId.isReplies {
        return true
    }
    return false
}

/// Bubbles: as in Messages, a plain message carries no time in its bubble (a swipe left shows it, and the last outgoing
/// one says Delivered/Read under it). Anything else the status line shows keeps it: sending or failed, edits, a
/// channel's own views (`bubblesShowsViewCount`), replies, paid stars, reactions, a pin, an effect, a timer.
public func bubblesHidesMessageTime(item: ChatMessageItem) -> Bool {
    return bubblesHidesMessageTime(context: item.context, message: item.message, presentationData: item.presentationData, associatedData: item.associatedData, attributes: item.content.firstMessageAttributes)
}

public func bubblesHidesMessageTime(context: AccountContext, message: EngineRawMessage, presentationData: ChatPresentationData, associatedData: ChatMessageItemAssociatedData, attributes: ChatMessageEntryAttributes) -> Bool {
    if presentationData.isPreview || associatedData.subject != nil {
        return false
    }
    if !message.effectivelyIncoming(context.account.peerId) {
        if message.flags.contains(.Failed) || (message.flags.isSending && !message.isSentOrAcknowledged) || attributes.updatingMedia != nil {
            return false
        }
    }
    if message.tags.contains(.pinned) {
        return false
    }
    for attribute in message.attributes {
        if attribute is ViewCountMessageAttribute {
            if bubblesShowsViewCount(message: message) {
                return false
            }
        } else if attribute is EffectMessageAttribute || attribute is PaidStarsMessageAttribute {
            return false
        } else if let attribute = attribute as? ReplyThreadMessageAttribute, attribute.count != 0 {
            return false
        } else if let attribute = attribute as? ReactionsMessageAttribute, !attribute.reactions.isEmpty, message.areReactionsTags(accountPeerId: context.account.peerId) {
            // Saved message tags show as Telegram's buttons beside the time; other reactions are a tapback.
            return false
        }
    }
    return true
}

/// Bubbles: when the other side of a private chat read one's newest message ("Read 19:43", as Messages has it). The
/// server tells it (`messages.getOutboxReadDate`, the date Telegram shows in a message's menu); it is asked once per
/// message, and the message is laid out again when the answer comes. Nothing shows where the other side hides it.
private final class BubblesReadTimeCache {
    private static let lock = NSLock()
    // 0: asked, and no date to show.
    private static var times: [EngineMessage.Id: Int32] = [:]
    private static var pending = Set<EngineMessage.Id>()

    static func readTime(item: ChatMessageItem) -> String? {
        let id = item.message.id
        guard id.peerId.namespace == Namespaces.Peer.CloudUser, id.namespace == Namespaces.Message.Cloud else {
            return nil
        }
        if let user = item.message.peers[id.peerId] as? TelegramUser, user.botInfo != nil {
            return nil
        }
        lock.lock()
        let cached = times[id]
        let shouldFetch = cached == nil && !pending.contains(id)
        if shouldFetch {
            pending.insert(id)
        }
        lock.unlock()

        if let cached {
            return cached > 0 ? format(cached, item: item) : nil
        }
        if shouldFetch {
            let context = item.context
            let controllerInteraction = item.controllerInteraction
            let _ = (context.engine.messages.messageReadStats(id: id)
            |> take(1)
            |> deliverOnMainQueue).startStandalone(next: { stats in
                let date = stats?.readTimestamps[id.peerId] ?? 0
                lock.lock()
                times[id] = date
                pending.remove(id)
                lock.unlock()
                if date > 0 {
                    controllerInteraction.requestMessageUpdate(id, false, nil)
                }
            })
        }
        return nil
    }

    private static func format(_ timestamp: Int32, item: ChatMessageItem) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let calendar = Calendar.current
        let isRussian = item.presentationData.strings.baseLanguageCode.hasPrefix("ru") || item.presentationData.strings.baseLanguageCode.hasPrefix("uk")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isRussian ? "ru_RU" : "en_US")
        switch item.presentationData.dateTimeFormat.timeFormat {
        case .military:
            formatter.dateFormat = "HH:mm"
        case .regular:
            formatter.dateFormat = "h:mm a"
        }
        let time = formatter.string(from: date)
        if calendar.isDateInToday(date) {
            // Messages: "Прочитано в 12:39".
            let code = item.presentationData.strings.baseLanguageCode
            if code.hasPrefix("uk") {
                return "о \(time)"
            } else if code.hasPrefix("ru") {
                return "в \(time)"
            }
            return time
        } else if calendar.isDateInYesterday(date) {
            return isRussian ? "вчера" : "Yesterday"
        } else {
            formatter.dateFormat = "d MMM"
            return formatter.string(from: date)
        }
    }
}

/// Bubbles: Delivered/Read under the chat's newest message when it is one's own (Messages); nil where none goes.
public func bubblesReceiptString(item: ChatMessageItem, isNewest: Bool) -> String? {
    guard isNewest, item.associatedData.subject == nil, !item.presentationData.isPreview else {
        return nil
    }
    let message = item.message
    if message.effectivelyIncoming(item.context.account.peerId) {
        return nil
    }
    if let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info {
        return nil
    }
    if message.flags.contains(.Failed) || (message.flags.isSending && !message.isSentOrAcknowledged) {
        return nil
    }
    if message.id.peerId == item.context.account.peerId || message.id.namespace != Namespaces.Message.Cloud {
        return nil
    }
    let isRussian = item.presentationData.strings.baseLanguageCode.hasPrefix("ru") || item.presentationData.strings.baseLanguageCode.hasPrefix("uk")
    if item.read {
        let base = isRussian ? "Прочитано" : "Read"
        if let time = BubblesReadTimeCache.readTime(item: item) {
            return "\(base) \(time)"
        }
        return base
    } else {
        return isRussian ? "Доставлено" : "Delivered"
    }
}

/// Bubbles: "Edited" under an edited message, as Messages has it (the bubble itself shows no time); nil where none goes.
public func bubblesEditedString(item: ChatMessageItem) -> String? {
    if item.associatedData.subject != nil || item.presentationData.isPreview {
        return nil
    }
    var isEdited = false
    for attribute in item.message.attributes {
        if let attribute = attribute as? EditedMessageAttribute, !attribute.isHidden {
            isEdited = true
            break
        }
    }
    guard isEdited else {
        return nil
    }
    let isRussian = item.presentationData.strings.baseLanguageCode.hasPrefix("ru") || item.presentationData.strings.baseLanguageCode.hasPrefix("uk")
    return isRussian ? "Изменено" : "Edited"
}

/// Bubbles: the room the "Edited" line takes under a message.
public let bubblesEditedHeight: CGFloat = 16.0

/// Bubbles: the room the receipt line takes under a message.
public let bubblesReceiptHeight: CGFloat = 18.0

/// Bubbles: set while a message snapshot lays its items out: a private chat's messages then name their sender too, as
/// a group's do, so the picture says who said what.
public var bubblesSnapshotNamesInPrivateChats = false

/// Bubbles: the room a tapback takes above a message, with a gap to the message before as in Messages.
public let bubblesTapbackTopInset: CGFloat = 33.0

/// Bubbles: the same over a reply: the whole room, or the tapback covers the end of the faded original.
public let bubblesTapbackReplyInset: CGFloat = bubblesTapbackTopInset

/// Bubbles: Telegram's gestures in a chat (Settings ▸ Bubbles): left replies, right goes back, times from the right edge.
public func bubblesClassicGestures() -> Bool {
    return BubblesTabSettings.classicGestures
}

/// Bubbles: whether a swipe right on a message replies (and so takes the gesture from going back). Only with Bubbles'
/// gestures, and only where the user can write: in a channel they only read, a reply would go to another chat (a chat
/// picker that looks like forwarding), so a swipe right there goes back, as everywhere in iOS.
public func bubblesSwipeRightReplies(item: ChatMessageItem) -> Bool {
    if bubblesClassicGestures() {
        return false
    }
    return item.controllerInteraction.canSendMessages()
}

/// Bubbles: whether a message's sideways swipe shows the times: any swipe left, or with Telegram's gestures one that
/// starts at the right edge (`startX` in a message `width` wide).
public func bubblesSwipeRevealsTime(translationX: CGFloat, startX: CGFloat, width: CGFloat) -> Bool {
    if translationX >= 0.0 {
        return false
    }
    return !bubblesClassicGestures() || startX > width - 48.0
}

/// Bubbles: the reactions a message shows as a Messages tapback instead of Telegram's reaction buttons; empty for saved
/// message tags (which keep Telegram's tag buttons), previews and messages without reactions.
public func bubblesTapbackReactions(item: ChatMessageItem) -> [MessageReaction] {
    if item.presentationData.isPreview {
        return []
    }
    let message = item.content.firstMessage
    if message.areReactionsTags(accountPeerId: item.context.account.peerId) {
        return []
    }
    guard let attribute = mergedMessageReactions(attributes: message.attributes, isTags: false) else {
        return []
    }
    return attribute.reactions.filter { $0.count > 0 }
}

/// Bubbles: what a reply shows of the message it answers, as Messages draws a reply thread: the original, faded, over
/// the reply, joined to it by a line. nil where the reply keeps Telegram's header inside the bubble (stories, replies
/// from other chats, previews, forum topics).
public struct BubblesReplyPreview: Equatable {
    public let messageId: EngineMessage.Id
    public let text: String
    /// The original's premium emoji in `text`, so the faded original shows them as they are.
    public let entities: [MessageTextEntity]
    public let incoming: Bool
}

/// Bubbles: the room the faded original and its line take above a reply.
public let bubblesReplyTopInset: CGFloat = 38.0

/// Bubbles: the room "N Replies ›" takes under a message others answered.
public let bubblesReplyCountHeight: CGFloat = 20.0

/// Bubbles: the messages of `item` whose photo or video the button beside the bubble saves to the photo library, empty
/// when there is no such button: only received pictures, and only ones their sender lets be saved (Messages).
public func bubblesSavableMessageIds(item: ChatMessageItem) -> [EngineMessage.Id] {
    // `BubblesTabSettings.saveMediaButton`, on unless turned off.
    guard UserDefaults.standard.object(forKey: "bubbles.saveMediaButton") as? Bool ?? true else {
        return []
    }
    guard !item.associatedData.isCopyProtectionEnabled, !item.associatedData.hidesShareButton else {
        return []
    }
    var result: [EngineMessage.Id] = []
    for (message, _) in item.content {
        if message.id.namespace != Namespaces.Message.Cloud || message.isCopyProtected() || message.containsSecretMedia || message.adAttribute != nil {
            return []
        }
        for media in message.media {
            if media is TelegramMediaImage {
                result.append(message.id)
                break
            } else if let file = media as? TelegramMediaFile, file.isVideo, !file.isInstantVideo, !file.isAnimated, !file.isAnimatedSticker, !file.isVideoSticker {
                result.append(message.id)
                break
            }
        }
    }
    return result
}

/// Bubbles: "1 Reply" / "3 ответа" under a message the loaded history answers, or nil.
public func bubblesReplyCountString(item: ChatMessageItem) -> String? {
    if item.presentationData.isPreview || item.associatedData.subject != nil {
        return nil
    }
    let count = item.controllerInteraction.bubblesReplyCounts.count(item.content.firstMessage.id)
    if count <= 0 {
        return nil
    }
    let code = item.presentationData.strings.baseLanguageCode
    if code.hasPrefix("ru") || code.hasPrefix("uk") {
        let mod10 = count % 10
        let mod100 = count % 100
        let isUkrainian = code.hasPrefix("uk")
        let word: String
        if mod10 == 1 && mod100 != 11 {
            word = isUkrainian ? "відповідь" : "ответ"
        } else if (2 ... 4).contains(mod10) && !(12 ... 14).contains(mod100) {
            word = isUkrainian ? "відповіді" : "ответа"
        } else {
            word = isUkrainian ? "відповідей" : "ответов"
        }
        return "\(count) \(word)"
    }
    return count == 1 ? "1 Reply" : "\(count) Replies"
}

public func bubblesReplyPreview(item: ChatMessageItem) -> BubblesReplyPreview? {
    return bubblesReplyPreview(message: item.content.firstMessage, context: item.context, presentationData: item.presentationData, associatedData: item.associatedData)
}

public func bubblesReplyPreview(message: EngineRawMessage, context: AccountContext, presentationData: ChatPresentationData, associatedData: ChatMessageItemAssociatedData) -> BubblesReplyPreview? {
    if presentationData.isPreview || associatedData.subject != nil {
        return nil
    }
    for attribute in message.attributes {
        guard let attribute = attribute as? ReplyMessageAttribute else {
            continue
        }
        if attribute.messageId.peerId != message.id.peerId {
            return nil
        }
        // A forum topic's messages answer its first message: that is the topic, not a reply.
        if let peer = message.peers[message.id.peerId], peer.isForumOrMonoForum {
            return nil
        }
        guard let replyMessage = message.associatedMessages[attribute.messageId] else {
            return nil
        }
        let isRussian = presentationData.strings.baseLanguageCode.hasPrefix("ru") || presentationData.strings.baseLanguageCode.hasPrefix("uk")
        var text = attribute.quote?.text ?? replyMessage.text
        var entities: [MessageTextEntity] = attribute.quote != nil ? (attribute.quote?.entities ?? []) : (replyMessage.textEntitiesAttribute?.entities ?? [])
        // Hidden text stays hidden in the preview: each of its characters becomes a dot (one UTF-16 unit each, so the
        // other entities' ranges still fit), and premium emoji inside it go too.
        let spoilerRanges = entities.compactMap { entity -> Range<Int>? in
            if case .Spoiler = entity.type {
                return entity.range
            }
            return nil
        }
        if !spoilerRanges.isEmpty {
            let hidden = NSMutableString(string: text)
            for range in spoilerRanges {
                let lower = max(0, min(range.lowerBound, hidden.length))
                let upper = max(lower, min(range.upperBound, hidden.length))
                if upper > lower {
                    hidden.replaceCharacters(in: NSRange(location: lower, length: upper - lower), with: String(repeating: "⠿", count: upper - lower))
                }
            }
            text = hidden as String
            entities = entities.filter { entity in
                !spoilerRanges.contains(where: { $0.overlaps(entity.range) })
            }
        }
        entities = entities.filter { entity in
            if case .CustomEmoji = entity.type {
                return true
            }
            return false
        }
        if text.isEmpty {
            text = isRussian ? "Вложение" : "Attachment"
            for media in replyMessage.media {
                if media is TelegramMediaImage {
                    text = isRussian ? "Фото" : "Photo"
                } else if let file = media as? TelegramMediaFile {
                    if file.isVoice {
                        text = isRussian ? "Аудиосообщение" : "Audio Message"
                    } else if file.isInstantVideo || file.isVideo {
                        text = isRussian ? "Видео" : "Video"
                    } else if file.isSticker || file.isAnimatedSticker {
                        text = isRussian ? "Стикер" : "Sticker"
                    } else if let name = file.fileName {
                        text = name
                    }
                }
            }
        }
        text = text.replacingOccurrences(of: "\n", with: " ")
        return BubblesReplyPreview(messageId: replyMessage.id, text: text, entities: entities, incoming: replyMessage.effectivelyIncoming(context.account.peerId))
    }
    return nil
}
