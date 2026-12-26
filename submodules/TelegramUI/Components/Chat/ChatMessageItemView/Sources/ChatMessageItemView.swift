import Foundation
import UIKit
import AsyncDisplayKit
import Display
import PhotoResources
import TelegramCore
import AccountContext
import LocalizedPeerData
import ContextUI
import ChatListUI
import TelegramPresentationData
import SwiftSignalKit
import ChatControllerInteraction
import ChatMessageItemCommon
import TextFormat
import ChatMessageItem
import ChatMessageTransitionNode
import AnimatedStickerNode
import TelegramAnimatedStickerNode
import UrlEscaping
import TextNodeWithEntities

public func chatMessageItemLayoutConstants(_ constants: (ChatMessageItemLayoutConstants, ChatMessageItemLayoutConstants), params: ListViewItemLayoutParams, presentationData: ChatPresentationData) -> ChatMessageItemLayoutConstants {
    var result: ChatMessageItemLayoutConstants
    if params.width > 680.0 {
        result = constants.1
    } else {
        result = constants.0
    }
    // A bubble with a photo in it is always a tall one.
    let mediaCorners = presentationData.chatBubbleCorners.bubblesCorners(height: .greatestFiniteMagnitude)
    result.image.defaultCornerRadius = max(0.0, mediaCorners.mainRadius - 1.0)
    result.image.mergedCornerRadius = max(0.0, ((mediaCorners.mergeBubbleCorners && result.image.defaultCornerRadius >= 10.0) ? mediaCorners.auxiliaryRadius : mediaCorners.mainRadius) - 1.0)
    let minRadius: CGFloat = 4.0
    let maxRadius: CGFloat = 16.0
    let radiusTransition = (presentationData.chatBubbleCorners.mainRadius - minRadius) / (maxRadius - minRadius)
    let minInset: CGFloat = result.text.bubbleInsets.left
    let maxInset: CGFloat = 11.0
    let textInset: CGFloat = min(maxInset, ceil(maxInset * radiusTransition + minInset * (1.0 - radiusTransition)))
    result.text.bubbleInsets.left = textInset
    result.text.bubbleInsets.right = textInset
    result.instantVideo.dimensions = params.width > 320.0 ? constants.1.instantVideo.dimensions : constants.0.instantVideo.dimensions
    return result
}

public enum ChatMessageItemBottomNeighbor {
    case none
    case merged(semi: Bool)
}

private let voiceMessageDurationFormatter: DateComponentsFormatter = {
    let formatter = DateComponentsFormatter()
    formatter.unitsStyle = .spellOut
    formatter.allowedUnits = [.minute, .second]
    return formatter
}()

private let musicDurationFormatter: DateComponentsFormatter = {
    let formatter = DateComponentsFormatter()
    formatter.unitsStyle = .spellOut
    formatter.allowedUnits = [.hour, .minute, .second]
    return formatter
}()

private let fileSizeFormatter: ByteCountFormatter = {
    let formatter = ByteCountFormatter()
    formatter.allowsNonnumericFormatting = true
    return formatter
}()

public enum ChatMessageAccessibilityCustomActionType {
    case reply
    case options
}

public final class ChatMessageAccessibilityCustomAction: UIAccessibilityCustomAction {
    public let action: ChatMessageAccessibilityCustomActionType
    
    public init(name: String, target: Any?, selector: Selector, action: ChatMessageAccessibilityCustomActionType) {
        self.action = action
        
        super.init(name: name, target: target, selector: selector)
    }
}

/// A link of a message's text, as VoiceOver offers it: `concealed` as a tap on it would be (a text link whose text is not
/// its URL asks before opening).
public struct ChatMessageAccessibilityLink {
    public let text: String
    public let url: String
    public let concealed: Bool
}

public final class ChatMessageAccessibilityData {
    public let label: String?
    public let value: String?
    public let hint: String?
    public let traits: UIAccessibilityTraits
    public let customActions: [ChatMessageAccessibilityCustomAction]?
    public let singleUrl: String?
    /// Whether opening `singleUrl` asks first, as a tap on it does.
    public let singleUrlConcealed: Bool
    /// The text's links (URLs and text links) when there are several: one VoiceOver custom action each, named by the
    /// link's text. A single link is `singleUrl`, opened by activating the message.
    public let links: [ChatMessageAccessibilityLink]
    
    public init(item: ChatMessageItem, isSelected: Bool?) {
        var hint: String?
        var traits: UIAccessibilityTraits = []
        var singleUrl: String?
        var singleUrlConcealed = false
        var links: [ChatMessageAccessibilityLink] = []
        
        var customActions: [ChatMessageAccessibilityCustomAction] = []
        
        let isIncoming = item.message.effectivelyIncoming(item.context.account.peerId)
        var announceIncomingAuthors = false
        if let peer = item.message.peers[item.message.id.peerId] {
            if peer is TelegramGroup {
                announceIncomingAuthors = true
            } else if let channel = peer as? TelegramChannel, case .group = channel.info {
                announceIncomingAuthors = true
            }
        }
        
        let dataForMessage: (EngineRawMessage, Bool) -> (String, String) = { message, isReply -> (String, String) in
            var label: String = ""
            var value: String = ""
            
            if let chatPeer = message.peers[item.message.id.peerId] {
                let authorName = message.author.flatMap(EnginePeer.init)?.displayTitle(strings: item.presentationData.strings, displayOrder: item.presentationData.nameDisplayOrder)
                
                let (_, _, messageText, _, _, _, _) = chatListItemStrings(strings: item.presentationData.strings, nameDisplayOrder: item.presentationData.nameDisplayOrder, dateTimeFormat: item.presentationData.dateTimeFormat, contentSettings: item.context.currentContentSettings.with { $0 }, messages: [EngineMessage(message)], chatPeer: EngineRenderedPeer(peer: EnginePeer(chatPeer)), accountPeerId: item.context.account.peerId)
                
                var text = messageText
                
                loop: for media in message.media {
                    if let _ = media as? TelegramMediaImage {
                        traits.insert(.image)
                        if isIncoming {
                            if announceIncomingAuthors, let authorName = authorName {
                                label = item.presentationData.strings.VoiceOver_Chat_PhotoFrom(authorName).string
                            } else {
                                label = item.presentationData.strings.VoiceOver_Chat_Photo
                            }
                        } else {
                            label = item.presentationData.strings.VoiceOver_Chat_YourPhoto
                        }
                        text = ""
                        if !message.text.isEmpty {
                            text.append("\n")
                            
                            text.append(item.presentationData.strings.VoiceOver_Chat_Caption(message.text).string)
                        }
                    } else if let file = media as? TelegramMediaFile {
                        var isSpecialFile = false
                        
                        let isVideo = file.isInstantVideo
                        
                        for attribute in file.attributes {
                            switch attribute {
                                case let .Sticker(displayText, _, _):
                                    isSpecialFile = true
                                    text = displayText
                                    if file.mimeType == "application/x-tgsticker" {
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_AnimatedStickerFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_AnimatedSticker
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourAnimatedSticker
                                        }
                                    } else {
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_StickerFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_Sticker
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourSticker
                                        }
                                    }
                                case let .Audio(isVoice, duration, title, performer, _):
                                    if isVideo {
                                        continue
                                    }
                                    isSpecialFile = true
                                    if isSelected == nil {
                                        hint = item.presentationData.strings.VoiceOver_Chat_PlayHint
                                    }
                                    traits.insert(.startsMediaSession)
                                    if isVoice {
                                        let durationString = voiceMessageDurationFormatter.string(from: Double(duration)) ?? ""
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_VoiceMessageFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_VoiceMessage
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourVoiceMessage
                                        }
                                        text = item.presentationData.strings.VoiceOver_Chat_Duration(durationString).string
                                    } else {
                                        let durationString = musicDurationFormatter.string(from: Double(duration)) ?? ""
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_MusicFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_Music
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourMusic
                                        }
                                        let performer = performer ?? "Unknown"
                                        let title = title ?? "Unknown"
                                        
                                        text = item.presentationData.strings.VoiceOver_Chat_MusicTitle(title, performer).string
                                        text.append(item.presentationData.strings.VoiceOver_Chat_Duration(durationString).string)
                                    }
                                case let .Video(duration, _, flags, _, _, _):
                                    isSpecialFile = true
                                    if isSelected == nil {
                                        hint = item.presentationData.strings.VoiceOver_Chat_PlayHint
                                    }
                                    traits.insert(.startsMediaSession)
                                    let durationString = voiceMessageDurationFormatter.string(from: Double(duration)) ?? ""
                                    if flags.contains(.instantRoundVideo) {
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_VideoMessageFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_VideoMessage
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourVideoMessage
                                        }
                                    } else {
                                        if isIncoming {
                                            if announceIncomingAuthors, let authorName = authorName {
                                                label = item.presentationData.strings.VoiceOver_Chat_VideoFrom(authorName).string
                                            } else {
                                                label = item.presentationData.strings.VoiceOver_Chat_Video
                                            }
                                        } else {
                                            label = item.presentationData.strings.VoiceOver_Chat_YourVideo
                                        }
                                    }
                                    text = item.presentationData.strings.VoiceOver_Chat_Duration(durationString).string
                                default:
                                    break
                            }
                        }
                        if !isSpecialFile {
                            if isSelected == nil {
                                hint = item.presentationData.strings.VoiceOver_Chat_OpenHint
                            }
                            let sizeString = fileSizeFormatter.string(fromByteCount: Int64(file.size ?? 0))
                            if isIncoming {
                                if announceIncomingAuthors, let authorName = authorName {
                                    label = item.presentationData.strings.VoiceOver_Chat_FileFrom(authorName).string
                                } else {
                                    label = item.presentationData.strings.VoiceOver_Chat_File
                                }
                            } else {
                                label = item.presentationData.strings.VoiceOver_Chat_YourFile
                            }
                            text = "\(file.fileName ?? ""). "
                            text.append(item.presentationData.strings.VoiceOver_Chat_Size(sizeString).string)
                        }
                        if !message.text.isEmpty {
                            text.append("\n")
                            text.append(item.presentationData.strings.VoiceOver_Chat_Caption(message.text).string)
                        }
                        break loop
                    } else if let webpage = media as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
                        var contentText = item.presentationData.strings.VoiceOver_Chat_PagePreview + ". "
                        if let title = content.title, !title.isEmpty {
                            contentText.append(item.presentationData.strings.VoiceOver_Chat_Title(title).string)
                            contentText.append(". ")
                        }
                        if let text = content.text, !text.isEmpty {
                            contentText.append(text)
                        }
                        text = "\(message.text)\n\(contentText)"
                    } else if let contact = media as? TelegramMediaContact {
                        if isIncoming {
                            if announceIncomingAuthors, let authorName = authorName {
                                label = item.presentationData.strings.VoiceOver_Chat_ContactFrom(authorName).string
                            } else {
                                label = item.presentationData.strings.VoiceOver_Chat_Contact
                            }
                        } else {
                            label = item.presentationData.strings.VoiceOver_Chat_YourContact
                        }
                        var displayName = ""
                        if !contact.firstName.isEmpty {
                            displayName.append(contact.firstName)
                        }
                        if !contact.lastName.isEmpty {
                            if !displayName.isEmpty {
                                displayName.append(" ")
                            }
                            displayName.append(contact.lastName)
                        }
                        var phoneNumbersString = ""
                        var phoneNumberCount = 0
                        var emailAddressesString = ""
                        var emailAddressCount = 0
                        var organizationString = ""
                        if let vCard = contact.vCardData, let vCardData = vCard.data(using: .utf8), let contactData = DeviceContactExtendedData(vcard: vCardData) {
                            if displayName.isEmpty && !contactData.organization.isEmpty {
                                displayName = contactData.organization
                            }
                            if !contactData.basicData.phoneNumbers.isEmpty {
                                for phone in contactData.basicData.phoneNumbers {
                                    if !phoneNumbersString.isEmpty {
                                        phoneNumbersString.append(", ")
                                    }
                                    for c in phone.value {
                                        phoneNumbersString.append(c)
                                        phoneNumbersString.append(" ")
                                    }
                                    phoneNumberCount += 1
                                }
                            } else {
                                for c in contact.phoneNumber {
                                    phoneNumbersString.append(c)
                                    phoneNumbersString.append(" ")
                                }
                                phoneNumberCount += 1
                            }
                            
                            for email in contactData.emailAddresses {
                                if !emailAddressesString.isEmpty {
                                    emailAddressesString.append(", ")
                                }
                                emailAddressesString.append("\(email.value)")
                                emailAddressCount += 1
                            }
                            if !contactData.organization.isEmpty && displayName != contactData.organization {
                                organizationString = contactData.organization
                            }
                        } else {
                            phoneNumbersString.append("\(contact.phoneNumber)")
                        }
                        text = "\(displayName)."
                        if !phoneNumbersString.isEmpty {
                            if phoneNumberCount > 1 {
                                text.append(item.presentationData.strings.VoiceOver_Chat_ContactPhoneNumberCount(Int32(phoneNumberCount)))
                                text.append(": ")
                            } else {
                                text.append(item.presentationData.strings.VoiceOver_Chat_ContactPhoneNumber)
                            }
                            text.append("\(phoneNumbersString). ")
                        }
                        if !emailAddressesString.isEmpty {
                            if emailAddressCount > 1 {
                                text.append(item.presentationData.strings.VoiceOver_Chat_ContactEmailCount(Int32(emailAddressCount)))
                                text.append(": ")
                            } else {
                                text.append(item.presentationData.strings.VoiceOver_Chat_ContactEmail)
                                text.append(": ")
                            }
                            text.append("\(emailAddressesString). ")
                        }
                        if !organizationString.isEmpty {
                            text.append(item.presentationData.strings.VoiceOver_Chat_ContactOrganization(organizationString).string)
                            text.append(".")
                        }
                    } else if let poll = media as? TelegramMediaPoll {
                        if isIncoming {
                            if announceIncomingAuthors, let authorName = authorName {
                                label = item.presentationData.strings.VoiceOver_Chat_AnonymousPollFrom(authorName).string
                            } else {
                                label = item.presentationData.strings.VoiceOver_Chat_AnonymousPoll
                            }
                        } else {
                            label = item.presentationData.strings.VoiceOver_Chat_YourAnonymousPoll
                        }
                        
                        var optionVoterCount: [Int: Int32] = [:]
                        var maxOptionVoterCount: Int32 = 0
                        var totalVoterCount: Int32 = 0
                        let voters: [TelegramMediaPollOptionVoters]?
                        if poll.isClosed {
                            voters = poll.results.voters ?? []
                        } else {
                            voters = poll.results.voters
                        }
                        var selectedOptionId: Data?
                        if let voters = voters, let totalVoters = poll.results.totalVoters {
                            var didVote = false
                            for voter in voters {
                                if voter.selected {
                                    didVote = true
                                    selectedOptionId = voter.opaqueIdentifier
                                }
                            }
                            totalVoterCount = totalVoters
                            if didVote || poll.isClosed {
                                for i in 0 ..< poll.options.count {
                                    inner: for optionVoters in voters {
                                        if optionVoters.opaqueIdentifier == poll.options[i].opaqueIdentifier {
                                            optionVoterCount[i] = optionVoters.count
                                            //TODO:correct
                                            maxOptionVoterCount = max(maxOptionVoterCount, optionVoters.count ?? 0)
                                            break inner
                                        }
                                    }
                                }
                            }
                        }
                        
                        var optionVoterCounts: [Int]
                        if totalVoterCount != 0 {
                            optionVoterCounts = countNicePercent(votes: (0 ..< poll.options.count).map({ Int(optionVoterCount[$0] ?? 0) }), total: Int(totalVoterCount))
                        } else {
                            optionVoterCounts = Array(repeating: 0, count: poll.options.count)
                        }
                        
                        text = item.presentationData.strings.VoiceOver_Chat_Title(poll.text).string
                        text.append(". ")
                        
                        text.append(item.presentationData.strings.VoiceOver_Chat_PollOptionCount(Int32(poll.options.count)))
                        text.append(": ")
                        var optionsText = ""
                        for i in 0 ..< poll.options.count {
                            let option = poll.options[i]
                            
                            if !optionsText.isEmpty {
                                optionsText.append(", ")
                            }
                            optionsText.append(option.text)
                            if let selectedOptionId = selectedOptionId, selectedOptionId == option.opaqueIdentifier {
                                optionsText.append(", ")
                                optionsText.append(item.presentationData.strings.VoiceOver_Chat_OptionSelected)
                            }
                            
                            if let _ = optionVoterCount[i] {
                                if maxOptionVoterCount != 0 && totalVoterCount != 0 {
                                    optionsText.append(", \(optionVoterCounts[i])%")
                                }
                            }
                        }
                        text.append("\(optionsText). ")
                        if totalVoterCount != 0 {
                            text.append(item.presentationData.strings.VoiceOver_Chat_PollVotes(Int32(totalVoterCount)))
                        } else {
                            text.append(item.presentationData.strings.VoiceOver_Chat_PollNoVotes)
                        }
                        if poll.isClosed {
                            text.append(item.presentationData.strings.VoiceOver_Chat_PollFinalResults)
                        }
                    } else if let action = media as? TelegramMediaAction {
                        // The call bubble draws the duration beside the time (ChatMessageCallBubbleContentNode);
                        // chatListItemStrings, shared with the chat list preview, does not include it.
                        var callDuration: Int32?
                        if case let .phoneCall(_, _, duration, _) = action.action {
                            callDuration = duration
                        } else if case let .conferenceCall(conferenceCall) = action.action {
                            callDuration = conferenceCall.duration
                        }
                        if let callDuration, callDuration > 1, !text.isEmpty {
                            text = item.presentationData.strings.Notification_CallTimeFormat(text, callDurationString(strings: item.presentationData.strings, value: callDuration)).string
                        }
                    }
                }
                
                var result = ""
                
                if let isSelected = isSelected {
                    if isSelected {
                        result += item.presentationData.strings.VoiceOver_Chat_Selected
                        result += "\n"
                    }
                    traits.insert(.startsMediaSession)
                }
                
                result += "\(text)"
                
                let dateString = DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double(message.timestamp)), dateStyle: .medium, timeStyle: .short)
                
                result += "\n\(dateString)"
                if !isIncoming && !isReply {
                    result += "\n"
                    if item.sending {
                        result += item.presentationData.strings.VoiceOver_Chat_Sending
                    } else if item.failed {
                        result += item.presentationData.strings.VoiceOver_Chat_Failed
                    } else {
                        if item.read {
                            if announceIncomingAuthors {
                                result += item.presentationData.strings.VoiceOver_Chat_SeenByRecipients
                            } else {
                                result += item.presentationData.strings.VoiceOver_Chat_SeenByRecipient
                            }
                        }
                        for attribute in message.attributes {
                            if let attribute = attribute as? ConsumableContentMessageAttribute {
                                if !attribute.consumed {
                                    if announceIncomingAuthors {
                                        result += item.presentationData.strings.VoiceOver_Chat_NotPlayedByRecipients
                                    } else {
                                        result += item.presentationData.strings.VoiceOver_Chat_NotPlayedByRecipient
                                    }
                                } else {
                                    if announceIncomingAuthors {
                                        result += item.presentationData.strings.VoiceOver_Chat_PlayedByRecipients
                                    } else {
                                        result += item.presentationData.strings.VoiceOver_Chat_PlayedByRecipient
                                    }
                                }
                            }
                        }
                    }
                }
                value = result
            } else {
                value = ""
            }
            
            if label.isEmpty {
                if let author = message.author {
                    if isIncoming {
                        label = EnginePeer(author).displayTitle(strings: item.presentationData.strings, displayOrder: item.presentationData.nameDisplayOrder)
                    } else {
                        label = item.presentationData.strings.VoiceOver_Chat_YourMessage
                    }
                } else {
                    label = item.presentationData.strings.VoiceOver_Chat_Message
                }
            }
            
            return (label, value)
        }
        
        var (label, value) = dataForMessage(item.message, false)
        var replyValue: String?
        
        for attribute in item.message.attributes {
            if let attribute = attribute as? TextEntitiesMessageAttribute {
                // A link a spoiler covers is neither read nor opened by a tap while the spoiler hides it (one only partly
                // covered still opens from its visible part).
                let spoilerRanges = attribute.entities.compactMap { entity -> Range<Int>? in
                    if case .Spoiler = entity.type {
                        return entity.range
                    }
                    return nil
                }
                for entity in attribute.entities {
                    if spoilerRanges.contains(where: { $0.lowerBound <= entity.range.lowerBound && $0.upperBound >= entity.range.upperBound }) {
                        continue
                    }
                    let rawText = Range<String.Index>(NSRange(location: entity.range.lowerBound, length: entity.range.count), in: item.message.text).map { String(item.message.text[$0]) }
                    let text = rawText.flatMap { rawText in
                        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                        return text.isEmpty ? nil : text
                    }
                    // `concealed` as the tap path computes it (`ChatMessageTextBubbleContentNode`): a link whose text is
                    // not its URL, or a text with a right-to-left override, asks before opening.
                    switch entity.type {
                        case .Url:
                            if let rawText, let text {
                                links.append(ChatMessageAccessibilityLink(text: text, url: rawText, concealed: !doesUrlMatchText(url: rawText, text: rawText, fullText: item.message.text)))
                            }
                        case let .TextUrl(url):
                            links.append(ChatMessageAccessibilityLink(text: text ?? url, url: url, concealed: !doesUrlMatchText(url: url, text: rawText ?? "", fullText: item.message.text)))
                        default:
                            break
                    }
                }
                if links.count == 1 {
                    singleUrl = links[0].url
                    singleUrlConcealed = links[0].concealed
                    links = []
                }
            } else if let attribute = attribute as? ReplyMessageAttribute, let replyMessage = item.message.associatedMessages[attribute.messageId] {
                var replyLabel: String
                if replyMessage.flags.contains(.Incoming) {
                    if let author = replyMessage.author {
                        replyLabel = item.presentationData.strings.VoiceOver_Chat_ReplyFrom(EnginePeer(author).displayTitle(strings: item.presentationData.strings, displayOrder: item.presentationData.nameDisplayOrder)).string
                    } else {
                        replyLabel = item.presentationData.strings.VoiceOver_Chat_Reply
                    }
                } else {
                    replyLabel = item.presentationData.strings.VoiceOver_Chat_ReplyToYourMessage
                }
                
                let (_, replyMessageValue) = dataForMessage(replyMessage, true)
                replyValue = replyMessageValue
                
                label = "\(replyLabel) . \(label)"
            } else if let attribute = attribute as? ReplyMessageAttribute, item.message.associatedMessages[attribute.messageId] == nil, item.context.account.viewTracker.pendingMessageReferences.hasLoadingReferences(messageId: item.message.id) {
                // The reply's target is being fetched; the header draws as a skeleton.
                label = "\(item.presentationData.strings.VoiceOver_Chat_Reply), \(item.presentationData.strings.Channel_NotificationLoading) . \(label)"
            }
        }
        
        if hint == nil && singleUrl != nil {
            hint = item.presentationData.strings.VoiceOver_Chat_OpenLinkHint
        }
        
        if let forwardInfo = item.message.forwardInfo {
            let forwardLabel: String
            if let author = forwardInfo.author, author.id == item.context.account.peerId {
                forwardLabel = item.presentationData.strings.VoiceOver_Chat_ForwardedFromYou
            } else {
                let peerString: String
                if let peer = forwardInfo.author {
                    if let authorName = forwardInfo.authorSignature {
                        peerString = "\(EnginePeer(peer).displayTitle(strings: item.presentationData.strings, displayOrder: item.presentationData.nameDisplayOrder)) (\(authorName))"
                    } else {
                        peerString = EnginePeer(peer).displayTitle(strings: item.presentationData.strings, displayOrder: item.presentationData.nameDisplayOrder)
                    }
                } else if let authorName = forwardInfo.authorSignature {
                    peerString = authorName
                } else {
                    peerString = ""
                }
                forwardLabel = item.presentationData.strings.VoiceOver_Chat_ForwardedFrom(peerString).string
            }
            label = "\(forwardLabel). \(label)"
        }
        
        if isSelected == nil {
            var canReply = item.controllerInteraction.canSetupReply(item.message) == .reply
            for media in item.content.firstMessage.media {
                if let _ = media as? TelegramMediaExpiredContent {
                    canReply = false
                }
                else if let media = media as? TelegramMediaAction {
                    if case .phoneCall = media.action {
                    } else if case .conferenceCall = media.action {
                    } else {
                        canReply = false
                    }
                }
            }
            
            if canReply {
                customActions.append(ChatMessageAccessibilityCustomAction(name: item.presentationData.strings.VoiceOver_MessageContextReply, target: nil, selector: #selector(self.noop), action: .reply))
            }
            customActions.append(ChatMessageAccessibilityCustomAction(name: item.presentationData.strings.VoiceOver_MessageContextOpenMessageMenu, target: nil, selector: #selector(self.noop), action: .options))
        }
        
        if let replyValue {
            value = "\(value). \(item.presentationData.strings.VoiceOver_Chat_ReplyingToMessage(replyValue).string)"
        }
        
        self.label = label
        self.value = value
        self.hint = hint
        self.traits = traits
        self.customActions = customActions.isEmpty ? nil : customActions
        self.singleUrl = singleUrl
        self.singleUrlConcealed = singleUrlConcealed
        self.links = links
    }
    
    @objc private func noop() {
    }
}

public enum InternalBubbleTapAction {
    public struct Action {
        public var action: () -> Void
        public var actionWithLongTapRecognizer: ((TapLongTapOrDoubleTapGestureRecognizer) -> Void)?
        public var contextMenuOnLongPress: Bool
        
        public init(_ action: @escaping () -> Void, actionWithLongTapRecognizer: ((TapLongTapOrDoubleTapGestureRecognizer) -> Void)? = nil, contextMenuOnLongPress: Bool = false) {
            self.action = action
            self.actionWithLongTapRecognizer = actionWithLongTapRecognizer
            self.contextMenuOnLongPress = contextMenuOnLongPress
        }
    }
    
    public struct OpenContextMenu {
        public var tapMessage: EngineRawMessage
        public var selectAll: Bool
        public var subFrame: CGRect
        public var disableDefaultPressAnimation: Bool
        
        public init(tapMessage: EngineRawMessage, selectAll: Bool, subFrame: CGRect, disableDefaultPressAnimation: Bool = false) {
            self.tapMessage = tapMessage
            self.selectAll = selectAll
            self.subFrame = subFrame
            self.disableDefaultPressAnimation = disableDefaultPressAnimation
        }
    }
    
    case action(Action)
    case optionalAction(() -> Void)
    case openContextMenu(OpenContextMenu)
}

/// A row whose selection checkmark stays under the chat's visible top without bubbles while a message taller than the
/// screen scrolls (spec 5.8). The history list passes the visible top from the rows' rendered frames.
public protocol ChatMessageBubblelessStickySelectionCheck: AnyObject {
    /// `visibleTop` in the row's own coordinates (its bounds).
    func updateBubblelessSelectionVisibleTop(_ visibleTop: CGFloat)
}

open class ChatMessageItemView: ListViewItemNode, ChatMessageItemNodeProtocol {
    public let layoutConstants = (ChatMessageItemLayoutConstants.compact, ChatMessageItemLayoutConstants.regular)
    
    open var item: ChatMessageItem?
    open var accessibilityData: ChatMessageAccessibilityData?
    open var safeInsets = UIEdgeInsets()
    open var scrollTiltProvider: ((CFTimeInterval) -> Float)?
    
    open var awaitingAppliedReaction: (MessageReaction.Reaction?, () -> Void)?
    /// The edge of the message that stays put on screen when its next height change lands (a message widget's resize
    /// anchor); nil leaves the list's own placement. Read when the message asks to be updated.
    open var resizeAnchor: ListViewItemResizeAnchor? {
        return nil
    }

    /// While a streamed message's text is still arriving or being revealed: the chat list then lets it grow below the
    /// screen rather than pushing what is on screen up (`CoreListItemView.growsTowardTopEdge`).
    open var isStreamingContent: Bool {
        return false
    }
    
    private var fetchEffectDisposable: Disposable?
    
    public var playedEffectAnimation: Bool = false
    public var effectAnimationNodes: [ChatMessageTransitionNode.DecorationItemNode] = []
    
    public required init(rotated: Bool) {
        super.init(layerBacked: false, rotated: rotated)
        if rotated {
            self.transform = CATransform3DMakeRotation(CGFloat.pi, 0.0, 0.0, 1.0)
        }
    }

    required public init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        self.fetchEffectDisposable?.dispose()
    }
    
    override open func reuse() {
        super.reuse()
        
        self.item = nil
        self.scrollTiltProvider = nil
        self.frame = CGRect()
    }
    
    open func setupItem(_ item: ChatMessageItem, synchronousLoad: Bool) {
        self.item = item
    }
    
    open func updateAccessibilityData(_ accessibilityData: ChatMessageAccessibilityData) {
        self.accessibilityData = accessibilityData
    }
    
    override open func layoutForParams(_ params: ListViewItemLayoutParams, item: ListViewItem, neighbors: ListViewItemNeighbors) {
        if let item = item as? ChatMessageItem {
            let doLayout = self.asyncLayout()
            let merged = item.merged(with: ChatHistoryItemNeighbors(neighbors), isRotated: item.controllerInteraction.chatIsRotated)
            let (layout, apply) = doLayout(item, params, merged.top, merged.bottom, merged.dateAtBottom)
            self.contentSize = layout.contentSize
            self.insets = layout.insets
            apply(.None, ListViewItemApply(), false)
        }
    }
    
    /// Bubbles: shows the message's time beside it, the list slid left by `offset` (0 hides it).
    /// A message snapshot reveals it only as far as it needs the room (`isSnapshot`): at full strength then, and right at
    /// the row's edge, less the offset.
    open func bubblesApplyTimeReveal(offset: CGFloat, isSnapshot: Bool = false, transition: ContainedViewLayoutTransition) {
        guard let item = self.item else {
            return
        }
        if item.message.media.contains(where: { $0 is TelegramMediaAction }) {
            // Service messages stay centered and carry no time, like in Messages.
            return
        }
        // Wider with seconds, so "12:03:45 PM" fits, and room for the checks after the time.
        let revealWidth: CGFloat = (UserDefaults.standard.bool(forKey: "bubbles.messageSeconds") ? 84.0 : 64.0) + 16.0
        var clamped = offset
        if clamped < -revealWidth {
            // A short rubber band past the reveal, as in Messages: a few points however far the finger goes.
            let limit: CGFloat = 14.0
            clamped = -revealWidth - (1.0 - 1.0 / ((-clamped - revealWidth) * 0.35 / limit + 1.0)) * limit
        }
        clamped = min(0.0, clamped)
        let progress = isSnapshot ? 1.0 : min(1.0, -clamped / revealWidth)
        let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)

        if !incoming {
            var bounds = self.bounds
            bounds.origin.x = -clamped
            transition.updateBounds(node: self, bounds: bounds)
            for node in self.bubblesTimeRevealShiftedNodes {
                var nodeBounds = node.bounds
                nodeBounds.origin.x = -clamped
                transition.updateBounds(node: node, bounds: nodeBounds)
            }
        }

        if progress <= 0.0 && self.bubblesTimeLabel == nil {
            return
        }
        let label: ImmediateTextNode
        if let current = self.bubblesTimeLabel {
            label = current
        } else {
            label = ImmediateTextNode()
            label.displaysAsynchronously = false
            label.isUserInteractionEnabled = false
            label.alpha = 0.0
            self.bubblesTimeLabel = label
            self.addSubnode(label)
        }
        label.attributedText = self.bubblesTimeRevealText(item: item)
        let size = label.updateLayout(CGSize(width: 100.0, height: 20.0))
        var x = self.bounds.width + 8.0
        if isSnapshot {
            x += incoming ? clamped : 0.0
        } else {
            // Fully revealed, the time (with its checks) ends 10 pt before the screen's edge, clear of the widest
            // incoming bubbles, which stay where they are.
            let restingInset = max(8.0, revealWidth - 10.0 - self.bubblesTimeRevealContentWidth())
            x = self.bounds.width + restingInset + (incoming ? clamped : 0.0)
        }
        defer {
            // The label and checks were just drawn in the theme's colour: style them again.
            self.bubblesBareStyles[ObjectIdentifier(label)] = nil
            if let checks = self.bubblesTimeChecks {
                self.bubblesBareStyles[ObjectIdentifier(checks)] = nil
            }
            self.bubblesRestyleBareText()
        }
        // Beside the bubble's middle, not the row's: a name or a reply's original above it does not push the time up.
        let y = floorToScreenPixels((self.bubblesContentFrame?.midY ?? self.bounds.height / 2.0) - size.height / 2.0)
        transition.updateFrame(node: label, frame: CGRect(origin: CGPoint(x: x, y: y), size: size))
        transition.updateAlpha(node: label, alpha: progress)

        // Telegram's checks after the time of an outgoing message: one once sent, two once read.
        let checkCount = bubblesTimeRevealCheckCount(item: item, incoming: incoming)
        if checkCount > 0 {
            let checks: ASImageNode
            if let current = self.bubblesTimeChecks {
                checks = current
            } else {
                checks = ASImageNode()
                checks.displaysAsynchronously = false
                checks.isUserInteractionEnabled = false
                checks.alpha = 0.0
                self.bubblesTimeChecks = checks
                self.addSubnode(checks)
            }
            let image = bubblesTimeRevealChecksImage(count: checkCount, color: item.presentationData.theme.theme.list.itemSecondaryTextColor)
            checks.image = image
            let checksSize = image?.size ?? CGSize()
            transition.updateFrame(node: checks, frame: CGRect(origin: CGPoint(x: x + size.width + 3.0, y: floorToScreenPixels(y + (size.height - checksSize.height) / 2.0)), size: checksSize))
            transition.updateAlpha(node: checks, alpha: progress)
        } else if let checks = self.bubblesTimeChecks {
            self.bubblesTimeChecks = nil
            checks.removeFromSupernode()
        }
    }

    private func bubblesTimeRevealText(item: ChatMessageItem) -> NSAttributedString {
        let timeString = stringForMessageTimestamp(timestamp: item.message.timestamp, dateTimeFormat: item.presentationData.dateTimeFormat, withSeconds: UserDefaults.standard.bool(forKey: "bubbles.messageSeconds"))
        return NSAttributedString(string: timeString, font: Font.regular(12.0), textColor: item.presentationData.theme.theme.list.itemSecondaryTextColor)
    }

    /// Bubbles: the bubble (or the sticker, the round video) in this view, without the name and the reply's original
    /// above it and the labels under it.
    public var bubblesContentFrame: CGRect?

    /// Bubbles: how wide the time beside the message is, its checks included; 0 for a message that shows none.
    public func bubblesTimeRevealContentWidth() -> CGFloat {
        guard let item = self.item, !item.message.media.contains(where: { $0 is TelegramMediaAction }) else {
            return 0.0
        }
        var width = ceil(self.bubblesTimeRevealText(item: item).size().width)
        let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
        let checkCount = bubblesTimeRevealCheckCount(item: item, incoming: incoming)
        if checkCount > 0, let image = bubblesTimeRevealChecksImage(count: checkCount, color: .white) {
            width += 3.0 + image.size.width
        }
        return width
    }

    private var bubblesTimeChecks: ASImageNode?

    private var bubblesTimeLabel: ImmediateTextNode?

    private var bubblesReceiptNode: ImmediateTextNode?

    private var bubblesTapbackView: BubblesTapbackView?

    /// Bubbles: where a chosen reaction flies to, when the message shows a tapback.
    public var bubblesTapbackTargetView: UIView? {
        return self.bubblesTapbackView?.targetView
    }

    /// Bubbles: whether the message shows a tapback, so a reaction just set pops it instead of Telegram's flight and burst.
    public var bubblesHasTapback: Bool {
        return self.bubblesTapbackView != nil
    }

    /// Bubbles: the tapback pops, as in Messages when a tapback is set: it grows from small with a short overshoot.
    public func bubblesPopTapback() {
        guard let view = self.bubblesTapbackView else {
            return
        }
        view.layer.removeAllAnimations()
        view.layer.animateSpring(from: 0.3 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.5, damping: 28.0)
        view.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.12)
    }

    /// Bubbles: Messages-style tapback over the top corner of `anchorFrame` (the bubble) — away from the tail side —
    /// or removes it when `reactions` is empty. Tapping it opens the reactions list.
    public func bubblesUpdateTapback(reactions: [MessageReaction], anchorFrame: CGRect, item: ChatMessageItem, animation: ListViewItemUpdateAnimation) {
        self.bubblesContentFrame = anchorFrame
        let animated = animation.isAnimated
        if reactions.isEmpty {
            if let view = self.bubblesTapbackView {
                self.bubblesTapbackView = nil
                if animated {
                    view.layer.animateScale(from: 1.0, to: 0.01, duration: 0.2, removeOnCompletion: false)
                    view.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false, completion: { [weak view] _ in
                        view?.removeFromSuperview()
                    })
                } else {
                    view.removeFromSuperview()
                }
            }
            return
        }
        let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
        let view: BubblesTapbackView
        var isNew = false
        if let current = self.bubblesTapbackView {
            view = current
        } else {
            view = BubblesTapbackView()
            self.bubblesTapbackView = view
            self.view.addSubview(view)
            isNew = true
        }
        view.action = { [weak self, weak view] in
            guard let self, let view, let item = self.item, let first = reactions.first else {
                return
            }
            item.controllerInteraction.openMessageReactionContextMenu(item.message, view.containerView, nil, first.value)
        }
        view.longPressAction = { [weak self, weak view] in
            guard let self, let view, let item = self.item, let first = reactions.first else {
                return
            }
            item.controllerInteraction.bubblesOpenAllReactions(item.message, view.containerView, first.value)
        }
        let theme = item.presentationData.theme.theme
        let isSelected = reactions.contains(where: { $0.isSelected })
        let fillColor: UIColor
        let textColor: UIColor
        if isSelected {
            // Your own reaction is in your bubbles' colour, as in Messages (a theme's accent can be black).
            fillColor = theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x3361fa)
            textColor = .white
        } else {
            // Messages' tapback gray: a theme's bubble colour over a wallpaper can be a faint tint that turns black when solid.
            fillColor = theme.overallDarkAppearance ? UIColor(rgb: 0x3a3a3c) : UIColor(rgb: 0xe9e9eb)
            textColor = theme.chat.message.incoming.primaryTextColor
        }
        // Solid, as in Messages: a frosted backdrop cut to the tapback's shape came out black in some chats.
        let frostedTint: UIColor? = nil
        let _ = view.updateFrosted(hasWallpaper: false, isDark: theme.overallDarkAppearance)
        var strokeColor = theme.list.plainBackgroundColor
        if case let .color(color) = item.presentationData.theme.wallpaper {
            strokeColor = UIColor(rgb: color)
        }
        let size = view.update(context: item.context, reactions: reactions, fillColor: fillColor, frostedTint: frostedTint, strokeColor: strokeColor, textColor: textColor, incoming: incoming)
        var x: CGFloat
        // Off the corner away from the tail, outside the bubble: only the small tail dot touches its edge.
        let edgeOverlap: CGFloat = 0.0
        if incoming {
            x = anchorFrame.maxX - edgeOverlap - BubblesTapbackView.tailWidth
        } else {
            x = anchorFrame.minX + edgeOverlap - (size.width - BubblesTapbackView.tailWidth)
        }
        // A bubble as wide as the screen has no room past its corner: the tapback comes in over the bubble instead.
        let containerWidth = self.bounds.width
        if containerWidth > 0.0 {
            x = max(4.0, min(x, containerWidth - size.width - 4.0))
        }
        let frame = CGRect(origin: CGPoint(x: x, y: anchorFrame.minY - BubblesTapbackView.height + BubblesTapbackView.bubbleOverlap), size: size)
        if isNew {
            view.frame = frame
        } else {
            animation.transition.updateFrame(view: view, frame: frame)
        }
        if isNew && animated {
            view.layer.animateSpring(from: 0.01 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.45)
        }
        self.view.bringSubviewToFront(view)
    }

    private var bubblesReplyView: BubblesReplyThreadView?

    /// Bubbles: the message `preview` answers, faded above `anchorFrame` (the reply's bubble) and joined to it by the
    /// Messages thread line, or nothing when nil. Tapping it opens the thread.
    public func bubblesUpdateReply(preview: BubblesReplyPreview?, anchorFrame: CGRect, item: ChatMessageItem, nameGap: CGFloat? = nil) {
        guard let preview else {
            if let view = self.bubblesReplyView {
                self.bubblesReplyView = nil
                view.removeFromSuperview()
            }
            return
        }
        let view: BubblesReplyThreadView
        if let current = self.bubblesReplyView {
            view = current
        } else {
            view = BubblesReplyThreadView()
            self.bubblesReplyView = view
            self.view.addSubview(view)
        }
        let messageId = item.message.id
        view.action = { [weak self] in
            guard let self, let item = self.item else {
                return
            }
            item.controllerInteraction.bubblesOpenThread(messageId)
        }
        let theme = item.presentationData.theme.theme
        let replyIncoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
        let width = self.bounds.width > 0.0 ? self.bounds.width : anchorFrame.maxX + 8.0
        let sideInset: CGFloat = 12.0
        let minX = sideInset
        let maxX = width - sideInset
        // A tapback hangs off the bubble's top corner: the faded original stands above it, at full width, instead of
        // sharing its row (benzyl: the tapback covered the original).
        var gap = bubblesReplyGap
        if let nameGap {
            gap = nameGap
        } else if let tapback = self.bubblesTapbackView, !tapback.isHidden {
            gap = max(gap, BubblesTapbackView.height - BubblesTapbackView.bubbleOverlap + 2.0)
        }
        let bubbleColor: UIColor
        if preview.incoming {
            bubbleColor = theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0xe9e9eb)
        } else {
            bubbleColor = theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x3361fa)
        }
        // A photo or video original shows its picture at the start of the faded original.
        var thumbnailDimensions: CGSize?
        var thumbnailMediaId: EngineMedia.Id?
        if let original = item.message.associatedMessages[preview.messageId] {
            for media in original.media {
                if let image = media as? TelegramMediaImage, let largest = largestImageRepresentation(image.representations) {
                    thumbnailDimensions = largest.dimensions.cgSize
                    thumbnailMediaId = image.imageId
                    if view.thumbnailMediaId != image.imageId {
                        view.thumbnailNode.setSignal(chatMessagePhotoThumbnail(account: item.context.account, userLocation: .peer(original.id.peerId), photoReference: .message(message: MessageReference(original), media: image)))
                    }
                    break
                } else if let file = media as? TelegramMediaFile, file.isVideo, let dimensions = file.dimensions {
                    thumbnailDimensions = dimensions.cgSize
                    thumbnailMediaId = file.fileId
                    if view.thumbnailMediaId != file.fileId {
                        view.thumbnailNode.setSignal(mediaGridMessageVideo(postbox: item.context.account.postbox, userLocation: .peer(original.id.peerId), videoReference: .message(message: MessageReference(original), media: file)))
                    }
                    break
                }
            }
        }
        view.thumbnailMediaId = thumbnailMediaId
        let lineColor = theme.list.itemSecondaryTextColor.withAlphaComponent(0.55)
        // The original's text with its premium emoji, drawn as Telegram's reply header draws them.
        let textColor = theme.list.itemPrimaryTextColor.withAlphaComponent(0.6)
        let textFont = Font.regular(14.0)
        let attributedText: NSAttributedString
        if !preview.entities.isEmpty {
            attributedText = stringWithAppliedEntities(preview.text, entities: preview.entities, baseColor: textColor, linkColor: textColor, baseFont: textFont, linkFont: textFont, boldFont: textFont, italicFont: textFont, boldItalicFont: textFont, fixedFont: textFont, blockQuoteFont: textFont, underlineLinks: false, message: item.message.associatedMessages[preview.messageId])
        } else {
            attributedText = NSAttributedString(string: preview.text, font: textFont, textColor: textColor)
        }
        let textArguments = TextNodeWithEntities.Arguments(context: item.context, cache: item.controllerInteraction.presentationContext.animationCache, renderer: item.controllerInteraction.presentationContext.animationRenderer, placeholderColor: textColor.withAlphaComponent(0.2), attemptSynchronous: false)
        view.update(text: attributedText, textArguments: textArguments, thumbnailDimensions: thumbnailDimensions, originalIncoming: preview.incoming, replyIncoming: replyIncoming, bubbleFrame: anchorFrame, gap: gap, minX: minX, maxX: maxX, fillColor: bubbleColor.withAlphaComponent(0.5), textColor: textColor, lineColor: lineColor)
    }

    private var bubblesReplyCountView: BubblesReplyCountView?

    /// Bubbles: "N Replies ›" when `point` (in this view) falls on it, for a `hitTest` that routes touches itself.
    public func bubblesReplyCountHitView(_ point: CGPoint) -> UIView? {
        return self.bubblesReplyCountContains(point) ? self.bubblesReplyCountView : nil
    }

    /// Bubbles: whether `point` (in this view) falls on "N Replies ›", which takes the tap from the message under it.
    public func bubblesReplyCountContains(_ point: CGPoint) -> Bool {
        guard let view = self.bubblesReplyCountView else {
            return false
        }
        return view.point(inside: self.view.convert(point, to: view), with: nil)
    }

    /// Bubbles: "N Replies ›" under `anchorFrame` on the message's own side, or nothing when nil. Opens the thread.
    public func bubblesUpdateReplyCount(text: String?, anchorFrame: CGRect, item: ChatMessageItem) {
        guard let text else {
            if let view = self.bubblesReplyCountView {
                self.bubblesReplyCountView = nil
                view.removeFromSuperview()
            }
            return
        }
        let view: BubblesReplyCountView
        if let current = self.bubblesReplyCountView {
            view = current
        } else {
            view = BubblesReplyCountView()
            self.bubblesReplyCountView = view
            self.view.addSubview(view)
        }
        let messageId = item.message.id
        view.action = { [weak self] in
            guard let self, let item = self.item else {
                return
            }
            item.controllerInteraction.bubblesOpenThread(messageId)
        }
        let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
        view.update(text: text, incoming: incoming, anchorFrame: anchorFrame, color: item.presentationData.theme.theme.list.itemSecondaryTextColor)
        self.bubblesBareStyles[ObjectIdentifier(view)] = nil
        self.bubblesRestyleBareText()
    }

    private var bubblesEditedNode: ImmediateTextNode?

    /// Bubbles: hides "Edited" and Delivered/Read under the bubble (a message snapshot without times).
    public func bubblesSetStatusLabelsHidden(_ hidden: Bool) {
        self.bubblesEditedNode?.isHidden = hidden
        self.bubblesReceiptNode?.isHidden = hidden
    }

    /// Bubbles: "Edited" under `anchorFrame` on the bubble's own side, in Messages' blue (over a wallpaper, in the bare
    /// text's colour), or nothing when nil.
    public func bubblesUpdateEdited(text: String?, anchorFrame: CGRect, item: ChatMessageItem) {
        guard let text else {
            if let node = self.bubblesEditedNode {
                self.bubblesEditedNode = nil
                node.removeFromSupernode()
            }
            return
        }
        let node: ImmediateTextNode
        if let current = self.bubblesEditedNode {
            node = current
        } else {
            node = ImmediateTextNode()
            node.displaysAsynchronously = false
            node.isUserInteractionEnabled = false
            self.bubblesEditedNode = node
            self.addSubnode(node)
        }
        // Messages' blue: the own bubble's colour (a monochrome theme's accent would be white).
        let editedColor = item.presentationData.theme.theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? item.presentationData.theme.theme.list.itemAccentColor
        node.attributedText = NSAttributedString(string: text, font: Font.semibold(11.0), textColor: editedColor)
        let size = node.updateLayout(CGSize(width: 200.0, height: 20.0))
        let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
        let x = incoming ? anchorFrame.minX + 12.0 : anchorFrame.maxX - size.width - 8.0
        node.frame = CGRect(origin: CGPoint(x: x, y: anchorFrame.maxY + 2.0), size: size)
        self.bubblesBareStyles[ObjectIdentifier(node)] = nil
        self.bubblesRestyleBareText()
    }

    /// Bubbles: shows `text` (Delivered/Read) right-aligned under `anchorFrame`, or removes it when nil.
    public func bubblesUpdateReceipt(text: String?, anchorFrame: CGRect, item: ChatMessageItem) {
        guard let text else {
            if let node = self.bubblesReceiptNode {
                self.bubblesReceiptNode = nil
                node.removeFromSupernode()
            }
            return
        }
        let node: ImmediateTextNode
        if let current = self.bubblesReceiptNode {
            node = current
        } else {
            node = ImmediateTextNode()
            node.displaysAsynchronously = false
            node.isUserInteractionEnabled = false
            self.bubblesReceiptNode = node
            self.addSubnode(node)
        }
        node.attributedText = NSAttributedString(string: text, font: Font.semibold(11.0), textColor: item.presentationData.theme.theme.list.itemSecondaryTextColor)
        let size = node.updateLayout(CGSize(width: 200.0, height: 20.0))
        node.frame = CGRect(origin: CGPoint(x: anchorFrame.maxX - size.width - 8.0, y: anchorFrame.maxY + 3.0), size: size)
        self.bubblesBareStyles[ObjectIdentifier(node)] = nil
        self.bubblesRestyleBareText()
    }

    /// Bubbles: whether each piece of bare text last sat on a light part of the wallpaper (nil: not styled yet).
    private var bubblesBareStyles: [ObjectIdentifier: Bool] = [:]

    /// Bubbles: text without a bubble or plate (the swiped-in time, Delivered/Read, "Edited", "N Replies") takes its colour
    /// from the wallpaper right under it — dark on a light part, light on a dark one, each with a shadow of the opposite
    /// brightness — so it never melts into the picture. Without a wallpaper the theme's colours stay. Called as the
    /// message moves (scrolling, the time reveal) and whenever one of them is laid out.
    public func bubblesRestyleBareText() {
        guard let item = self.item, item.presentationData.chatBubbleCorners.bubbleMode, item.presentationData.theme.wallpaper.hasWallpaper, let backgroundNode = item.controllerInteraction.presentationContext.backgroundNode, backgroundNode.view.window != nil, self.view.window != nil else {
            return
        }
        let bounds = backgroundNode.bounds
        // Over a mid-tone, light text with a dark shadow reads better than dark text: hence the default above the middle.
        func isLight(_ view: UIView, key: ObjectIdentifier, revealBand: Bool, threshold: CGFloat = 0.6) -> Bool? {
            if view.bounds.width < 1.0 || view.bounds.height < 1.0 {
                return nil
            }
            var rect = view.convert(view.bounds, to: backgroundNode.view)
            if revealBand {
                // The time comes in from the right edge as the list slides: read the strip it stops in.
                rect.origin.x = bounds.width - rect.width - 12.0
            }
            guard let luminance = backgroundNode.bubblesLuminance(in: rect.intersection(bounds).isNull ? rect : rect.intersection(bounds)) else {
                return nil
            }
            // A little hysteresis, so text over a mid-grey part does not flicker while scrolling.
            if let previous = self.bubblesBareStyles[key] {
                return luminance > threshold + (previous ? -0.08 : 0.08)
            }
            return luminance > threshold
        }
        func style(light: Bool) -> (UIColor, UIColor) {
            return light ? (UIColor(white: 0.0, alpha: 0.62), UIColor(white: 1.0, alpha: 0.9)) : (UIColor(white: 1.0, alpha: 0.88), UIColor(white: 0.0, alpha: 0.75))
        }
        func restyle(_ node: ImmediateTextNode, revealBand: Bool = false) {
            let key = ObjectIdentifier(node)
            guard let light = isLight(node.view, key: key, revealBand: revealBand), self.bubblesBareStyles[key] != light else {
                return
            }
            self.bubblesBareStyles[key] = light
            let (color, shadow) = style(light: light)
            if let text = node.attributedText, text.length > 0 {
                let updated = NSMutableAttributedString(attributedString: text)
                updated.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: updated.length))
                node.attributedText = updated
                let _ = node.updateLayout(CGSize(width: max(node.bounds.width, 200.0), height: 20.0))
            }
            bubblesApplyBareShadow(to: node.layer, color: shadow)
        }
        if let label = self.bubblesTimeLabel {
            restyle(label, revealBand: true)
            if let checks = self.bubblesTimeChecks, let light = self.bubblesBareStyles[ObjectIdentifier(label)], self.bubblesBareStyles[ObjectIdentifier(checks)] != light {
                self.bubblesBareStyles[ObjectIdentifier(checks)] = light
                let (color, shadow) = style(light: light)
                let incoming = item.content.effectivelyIncoming(item.context.account.peerId, associatedData: item.associatedData)
                checks.image = bubblesTimeRevealChecksImage(count: bubblesTimeRevealCheckCount(item: item, incoming: incoming), color: color)
                bubblesApplyBareShadow(to: checks.layer, color: shadow)
            }
        }
        if let node = self.bubblesReceiptNode {
            restyle(node)
        }
        if let node = self.bubblesEditedNode {
            // Messages' blue only without a wallpaper: it melted into a blue one.
            restyle(node)
        }
        if let view = self.bubblesReplyCountView {
            let key = ObjectIdentifier(view)
            if let light = isLight(view, key: key, revealBand: false), self.bubblesBareStyles[key] != light {
                self.bubblesBareStyles[key] = light
                let (color, shadow) = style(light: light)
                view.applyBareStyle(color: color, shadow: shadow)
            }
        }
        self.bubblesRestyleOwnBareText(isLight: { view in
            let key = ObjectIdentifier(view)
            let light = isLight(view, key: key, revealBand: false, threshold: 0.5)
            if let light {
                self.bubblesBareStyles[key] = light
            }
            return light
        })
    }

    /// Bubbles: a message's own text on the wallpaper (a name above the bubble, a service message) restyled for what
    /// lies under it; `isLight` tells whether a view sits on a light part of the wallpaper (nil: cannot tell).
    open func bubblesRestyleOwnBareText(isLight: (UIView) -> Bool?) {
    }

    override open func updateAbsoluteRect(_ rect: CGRect, within containerSize: CGSize) {
        super.updateAbsoluteRect(rect, within: containerSize)
        self.bubblesRestyleBareText()
    }

    /// Nodes outside this view's subtree (a bubble's shadow) that slide with it during the time reveal.
    open var bubblesTimeRevealShiftedNodes: [ASDisplayNode] {
        return []
    }
    
    open func cancelInsertionAnimations() {
    }
    
    /// The message arrived at the chat's newest edge while the chat was open, on the CoreList backend, which calls this
    /// instead of `animateInsertion` (that one's slide is inert there; `docs/chat/corelist-chat-history-backend.md`).
    /// Content that plays once when a message comes in starts here, as it does in `animateInsertion` under `ListViewImpl`:
    /// a received dice's roll.
    open func animateArrival() {
    }
    
    override open func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        if options.short {
            //self.layer.animateBoundsOriginYAdditive(from: -self.bounds.size.height, to: 0.0, duration: 0.4, timingFunction: kCAMediaTimingFunctionSpring)
        } else {
            self.transitionOffset = options.invertOffsetDirection ? self.bounds.size.height * 1.4 : -self.bounds.size.height * 1.6
            self.addTransitionOffsetAnimation(0.0, duration: duration, beginAt: currentTimestamp)
        }
    }
    
    open func asyncLayout() -> (_ item: ChatMessageItem, _ params: ListViewItemLayoutParams, _ mergedTop: ChatMessageMerge, _ mergedBottom: ChatMessageMerge, _ dateHeaderAtBottom: ChatMessageHeaderSpec) -> (ListViewItemNodeLayout, (ListViewItemUpdateAnimation, ListViewItemApply, Bool) -> Void) {
        return { _, _, _, _, _ in
            return (ListViewItemNodeLayout(contentSize: CGSize(width: 32.0, height: 32.0), insets: UIEdgeInsets()), { _, _, _ in
                
            })
        }
    }
    
    public func matchesMessage(id: EngineMessage.Id) -> Bool {
        if let item = self.item {
            for (message, _) in item.content {
                if message.id == id {
                    return true
                }
            }
        }
        return false
    }
    
    public func messages() -> [EngineRawMessage] {
        guard let item = self.item else {
            return []
        }
        var messages: [EngineRawMessage] = []
        for (message, _) in item.content {
            messages.append(message)
        }
        return messages
    }
    
    open func transitionNode(id: EngineMessage.Id, media: EngineRawMedia, adjustRect: Bool) -> (ASDisplayNode, CGRect, () -> (UIView?, UIView?))? {
        return nil
    }
    
    open func makeContentSnapshot() -> (UIImage, CGRect)? {
        return nil
    }

    /// Whether `gesture` at `point` (in this node) is the message's own: a tap on a link, a mention or its media, a
    /// long press on a link. A host laying the message out among its own content (the News tab's post row) leaves
    /// those to the message and takes the rest itself, taps on plain text and long presses included.
    open func ownsGesture(_ gesture: TapLongTapOrDoubleTapGesture, at point: CGPoint) -> Bool {
        return false
    }
    
    open func getMessageContextSourceNode(stableId: UInt32?) -> ContextExtractedContentContainingNode? {
        return nil
    }
    
    open func updateHiddenMedia() {
    }
    
    /// Makes the message's text selectable outside a context menu's extraction, as it is inside one: a host that shows
    /// the bubble on its own preview (a feed post's card) turns it on. Its interaction must provide the selection's
    /// hooks (`chatControllerNode`, `presentGlobalOverlayController`, `performTextSelectionAction`).
    open func setTextSelectionAvailable(_ value: Bool) {
    }
    
    open func updateSelectionState(animated: Bool) {
    }
    
    open func updateSearchTextHighlightState() {
    }
    
    open func updateHighlightedState(animated: Bool) {
        var isHighlightedInOverlay = false
        if let item = self.item, let contextHighlightedState = item.controllerInteraction.contextHighlightedState {
            switch item.content {
                case let .message(message, _, _, _, _):
                    if contextHighlightedState.messageStableId == message.stableId {
                        isHighlightedInOverlay = true
                    }
                case let .group(messages):
                    for (message, _, _, _, _) in messages {
                        if contextHighlightedState.messageStableId == message.stableId {
                            isHighlightedInOverlay = true
                            break
                        }
                    }
            }
        }
        self.isHighlightedInOverlay = isHighlightedInOverlay
    }
    
    open func updateAutomaticMediaDownloadSettings() {
    }
    
    open func updateStickerSettings(forceStopAnimations: Bool) {
    }
    
    open func playMediaWithSound() -> ((Double?) -> Void, Bool, Bool, Bool, ASDisplayNode?)? {
        return nil
    }
    
    override open func headers() -> [ListViewItemHeader]? {
        if let item = self.item {
            return item.headers
        } else {
            return nil
        }
    }
    
    public func performMessageButtonAction(button: ReplyMarkupButton, progress: Promise<Bool>?) {
        if let item = self.item {
            switch button.action {
                case .text:
                    item.controllerInteraction.sendMessage(button.title, item.message.id)
                case let .url(url):
                    var concealed = true
                    if url.hasPrefix("tg://") {
                        concealed = false
                    }
                item.controllerInteraction.openUrl(ChatControllerInteraction.OpenUrl(url: url, concealed: concealed, progress: progress))
                case .requestMap:
                    item.controllerInteraction.shareCurrentLocation(item.message.id)
                case .requestPhone:
                    item.controllerInteraction.shareAccountContact(item.message.id)
                case .openWebApp:
                    item.controllerInteraction.requestMessageActionCallback(item.message, nil, true, false, progress)
                case let .callback(requiresPassword, data):
                    item.controllerInteraction.requestMessageActionCallback(item.message, data, false, requiresPassword, progress)
                case let .switchInline(samePeer, query, peerTypes):
                    var botPeer: EngineRawPeer?
                    
                    var found = false
                    for attribute in item.message.attributes {
                        if let attribute = attribute as? InlineBotMessageAttribute {
                            if let peerId = attribute.peerId {
                                botPeer = item.message.peers[peerId]
                                found = true
                            }
                        }
                    }
                    if !found {
                        botPeer = item.message.author
                    }
                    
                    var peerId: EnginePeer.Id?
                    if samePeer {
                        peerId = item.message.id.peerId
                    }
                    if let botPeer = botPeer, let addressName = botPeer.addressName {
                        item.controllerInteraction.activateSwitchInline(peerId, "@\(addressName) \(query)", peerTypes)
                    }
                case .payment:
                    item.controllerInteraction.openCheckoutOrReceipt(item.message.id, nil)
                case let .urlAuth(url, buttonId):
                    item.controllerInteraction.requestMessageActionUrlAuth(url, .message(id: item.message.callbackTargetMessageId, buttonId: buttonId))
                case .setupPoll:
                    break
                case let .openUserProfile(peerId):
                    let _ = (item.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
                    |> deliverOnMainQueue).startStandalone(next: { peer in
                        if let peer = peer {
                            item.controllerInteraction.openPeer(peer, .info(nil), nil, .default)
                        }
                    })
                case let .openWebView(url, simple):
                    item.controllerInteraction.openWebView(button.title, url, simple, .generic, progress)
                case .requestPeer:
                    break
                case let .copyText(payload):
                    item.controllerInteraction.copyText(payload)
                case .disabled:
                    // A forward stripped this button's behaviour; it renders dimmed and does
                    // nothing. The tap is also blocked upstream in ChatMessageActionButtonsNode.
                    break
            }
        }
    }
    
    open func presentMessageButtonContextMenu(button: ReplyMarkupButton) {
        if let item = self.item {
            switch button.action {
                case let .url(url):
                    item.controllerInteraction.longTap(.url(url), ChatControllerInteraction.LongTapParams(message: item.message))
                default:
                    break
            }
        }
    }
    
    open func openMessageContextMenu() {
    }
    
    open func makeProgress() -> Promise<Bool>? {
        return nil
    }
    
    open func targetReactionView(value: MessageReaction.Reaction) -> UIView? {
        return nil
    }
    
    open func targetForStoryTransition(id: EngineStoryId) -> UIView? {
        return nil
    }
    
    open func getStatusNode() -> ASDisplayNode? {
        return nil
    }
    
    open func getAuthorNameNode() -> ASDisplayNode? {
        return nil
    }

    private var attachedAvatarNodeOffset: CGFloat = 0.0
    /// Bubbles: how far the run's avatar rises from the row's bottom, to stand level with the bubble's bottom
    /// (the labels and buttons under a bubble make the row taller than it).
    private var bubblesAvatarLift: CGFloat = 0.0
    /// Bubbles: how far the row is lifted while the chat's springy scroll makes it lag (screen points, up).
    private var bubblesSpringShift: CGFloat = 0.0
    private var attachedAvatarNodeIsHidden: Bool = false
    
    private var attachedDateHeader: (hasDate: Bool, hasPeer: Bool) = (false, false)

    override open func attachedHeaderNodesUpdated() {
        if !self.attachedAvatarNodeOffset.isZero || !self.bubblesAvatarLift.isZero || !self.bubblesSpringShift.isZero {
            self.updateAttachedAvatarNodeOffset(offset: self.attachedAvatarNodeOffset, transition: .immediate)
        } else {
            for headerNode in self.attachedHeaderNodes {
                if let headerNode = headerNode as? ChatMessageAvatarHeaderNode {
                    headerNode.updateSelectionState(animated: false)
                }
            }
        }
        
        for headerNode in self.attachedHeaderNodes {
            if let headerNode = headerNode as? ChatMessageAvatarHeaderNode {
                headerNode.updateAvatarIsHidden(isHidden: self.attachedAvatarNodeIsHidden, transition: .immediate)
            }
        }
        
        for headerNode in self.attachedHeaderNodes {
            if let headerNode = headerNode as? ChatMessageDateHeaderNode {
                headerNode.updateItem(hasDate: self.attachedDateHeader.hasDate, hasPeer: self.attachedDateHeader.hasPeer)
            }
        }
    }

    open func updateAttachedAvatarNodeOffset(offset: CGFloat, transition: ContainedViewLayoutTransition) {
        self.attachedAvatarNodeOffset = offset
        for headerNode in self.attachedHeaderNodes {
            if let headerNode = headerNode as? ChatMessageAvatarHeaderNode {
                transition.updateSublayerTransformOffset(layer: headerNode.layer, offset: CGPoint(x: offset, y: -self.bubblesAvatarLift - self.bubblesSpringShift))
            }
        }
    }

    /// Bubbles: raises the run's avatar by `lift` from where the row's bottom puts it.
    public func bubblesUpdateAvatarLift(_ lift: CGFloat) {
        if self.bubblesAvatarLift == lift {
            return
        }
        self.bubblesAvatarLift = lift
        self.updateAttachedAvatarNodeOffset(offset: self.attachedAvatarNodeOffset, transition: .immediate)
    }
    
    /// Bubbles: the run's avatar goes with its row while the springy scroll lifts it.
    public func bubblesUpdateSpringShift(_ shift: CGFloat) {
        if self.bubblesSpringShift == shift {
            return
        }
        self.bubblesSpringShift = shift
        self.updateAttachedAvatarNodeOffset(offset: self.attachedAvatarNodeOffset, transition: .immediate)
    }

    open func updateAttachedAvatarNodeIsHidden(isHidden: Bool, transition: ContainedViewLayoutTransition) {
        self.attachedAvatarNodeIsHidden = isHidden
        for headerNode in self.attachedHeaderNodes {
            if let headerNode = headerNode as? ChatMessageAvatarHeaderNode {
                headerNode.updateAvatarIsHidden(isHidden: self.attachedAvatarNodeIsHidden, transition: transition)
            }
        }
    }
    
    /// The space this row reserves in its top layout inset for the date (and topic) header attached to it,
    /// which the first message of a day carries. Positioning on the message rather than its row leaves it
    /// out: the header moves to an older message of the same day once that one loads. `compact` and
    /// `regular` agree on both heights. A row that never reports its header here answers 0.
    public var attachedDateHeaderInset: CGFloat {
        let constants = ChatMessageItemLayoutConstants.compact
        switch (self.attachedDateHeader.hasDate, self.attachedDateHeader.hasPeer) {
        case (true, true):
            return constants.timestampDateAndTopicHeaderHeight
        case (true, false), (false, true):
            return constants.timestampHeaderHeight
        case (false, false):
            return 0.0
        }
    }

    /// Bubble mode off: what this row's selection and highlight bands are laid out from, recorded at its last layout.
    /// Nil with bubbles, where no band exists.
    public final var bubblelessRowBandInputs: ChatMessageBubblelessRowBandInputs?
    private var bubblelessSelectionBandNode: ASDisplayNode?
    private var bubblelessHighlightBandNode: ASDisplayNode?
    
    /// Shows, moves or fades out the rounded band behind this row in selection without bubbles (spec 5.8).
    /// `contentShift` is the selection shift the row's content takes now and `previousContentShift` the one it is
    /// animating from: the band gives the shift back, so it stays put while the content moves.
    public final func updateBubblelessSelectionBand(isSelected: Bool, contentShift: CGFloat, previousContentShift: CGFloat, animated: Bool) {
        guard isSelected, let item = self.item, let inputs = self.bubblelessRowBandInputs, inputs.hasSelectionBand else {
            if let bandNode = self.bubblelessSelectionBandNode {
                self.bubblelessSelectionBandNode = nil
                if animated {
                    let slideBack = previousContentShift - contentShift
                    if slideBack != 0.0 {
                        bandNode.layer.animatePosition(from: CGPoint(), to: CGPoint(x: slideBack, y: 0.0), duration: 0.2, timingFunction: CAMediaTimingFunctionName.easeOut.rawValue, removeOnCompletion: false, additive: true)
                    }
                    bandNode.layer.animateAlpha(from: CGFloat(bandNode.layer.presentation()?.opacity ?? 1.0), to: 0.0, duration: chatMessageBubblelessSelectionBandFadeOutDuration, removeOnCompletion: false, completion: { [weak bandNode] _ in
                        bandNode?.removeFromSupernode()
                    })
                } else {
                    bandNode.removeFromSupernode()
                }
            }
            return
        }
        let joins = chatMessageBubblelessBandJoins(isSelected: true, aboveSelected: inputs.selectedAbove, belowSelected: inputs.selectedBelow, headerBetweenAbove: false, headerBetweenBelow: false)
        let color = item.presentationData.theme.theme.list.itemAccentColor.withMultipliedAlpha(chatMessageBubblelessSelectionBandAlpha)
        let bandNode: ASDisplayNode
        let isNew: Bool
        if let current = self.bubblelessSelectionBandNode {
            bandNode = current
            isNew = false
        } else {
            bandNode = ASDisplayNode()
            bandNode.isLayerBacked = true
            self.insertSubnode(bandNode, at: 0)
            self.bubblelessSelectionBandNode = bandNode
            isNew = true
        }
        self.layoutBubblelessRowBand(bandNode, inputs: inputs, joins: joins, contentShift: contentShift, color: color, mainRadius: item.presentationData.chatBubbleCorners.mainRadius)
        if isNew && animated {
            let slideIn = contentShift - previousContentShift
            if slideIn != 0.0 {
                bandNode.layer.animatePosition(from: CGPoint(x: slideIn, y: 0.0), to: CGPoint(), duration: 0.2, timingFunction: CAMediaTimingFunctionName.easeOut.rawValue, additive: true)
            }
            bandNode.layer.animateAlpha(from: 0.0, to: 1.0, duration: chatMessageBubblelessBandFadeInDuration)
        }
    }
    
    /// Shows, moves or fades out the band that replaces the bubble's flash when a reply or link leads here without
    /// bubbles; `color` nil fades it out.
    public final func updateBubblelessHighlightBand(color: UIColor?, contentShift: CGFloat, animated: Bool) {
        guard let color, let item = self.item, let inputs = self.bubblelessRowBandInputs, inputs.hasHighlightBand else {
            if let bandNode = self.bubblelessHighlightBandNode {
                self.bubblelessHighlightBandNode = nil
                if animated {
                    bandNode.layer.animateAlpha(from: CGFloat(bandNode.layer.presentation()?.opacity ?? 1.0), to: 0.0, duration: chatMessageBubblelessHighlightBandFadeOutDuration, removeOnCompletion: false, completion: { [weak bandNode] _ in
                        bandNode?.removeFromSupernode()
                    })
                } else {
                    bandNode.removeFromSupernode()
                }
            }
            return
        }
        let bandNode: ASDisplayNode
        let isNew: Bool
        if let current = self.bubblelessHighlightBandNode {
            bandNode = current
            isNew = false
        } else {
            bandNode = ASDisplayNode()
            bandNode.isLayerBacked = true
            self.insertSubnode(bandNode, at: 0)
            self.bubblelessHighlightBandNode = bandNode
            isNew = true
        }
        self.layoutBubblelessRowBand(bandNode, inputs: inputs, joins: ChatMessageBubblelessBandJoins(above: false, below: false), contentShift: contentShift, color: color.withMultipliedAlpha(chatMessageBubblelessHighlightBandAlpha), mainRadius: item.presentationData.chatBubbleCorners.mainRadius)
        if isNew && animated {
            bandNode.layer.animateAlpha(from: 0.0, to: 1.0, duration: chatMessageBubblelessBandFadeInDuration)
        }
    }
    
    /// Removes both bands at once (the mode came back to bubbles, or the row cannot have them).
    public final func removeBubblelessRowBands() {
        if let bandNode = self.bubblelessSelectionBandNode {
            self.bubblelessSelectionBandNode = nil
            bandNode.removeFromSupernode()
        }
        if let bandNode = self.bubblelessHighlightBandNode {
            self.bubblelessHighlightBandNode = nil
            bandNode.removeFromSupernode()
        }
    }
    
    private func layoutBubblelessRowBand(_ bandNode: ASDisplayNode, inputs: ChatMessageBubblelessRowBandInputs, joins: ChatMessageBubblelessBandJoins, contentShift: CGFloat, color: UIColor, mainRadius: CGFloat) {
        // The row's own coordinates start `insets.top` above its content; the name's top is in content coordinates.
        let rowBounds = self.bounds
        let top = chatMessageBubblelessRowBandTop(dateHeaderInset: self.attachedDateHeaderInset, nameTop: inputs.nameTop.map { $0 + self.insets.top }, layoutTopInset: self.insets.top, joinsAbove: joins.above)
        var frame = chatMessageBubblelessRowBandFrame(rowSize: rowBounds.size, leftSafeInset: self.safeInsets.left, rightSafeInset: self.safeInsets.right, top: top)
        frame.origin.x += rowBounds.minX - contentShift
        frame.origin.y += rowBounds.minY
        bandNode.frame = frame
        bandNode.backgroundColor = color
        bandNode.cornerRadius = chatMessageBubblelessRowBandCornerRadius(mainRadius: mainRadius, height: frame.height)
        var maskedCorners: CACornerMask = []
        if !joins.above {
            maskedCorners.insert([.layerMinXMinYCorner, .layerMaxXMinYCorner])
        }
        if !joins.below {
            maskedCorners.insert([.layerMinXMaxYCorner, .layerMaxXMaxYCorner])
        }
        bandNode.layer.maskedCorners = maskedCorners
    }
    
    open func updateAttachedDateHeader(hasDate: Bool, hasPeer: Bool) {
        self.attachedDateHeader = (hasDate, hasPeer)
        for headerNode in self.attachedHeaderNodes {
            if let headerNode = headerNode as? ChatMessageDateHeaderNode {
                headerNode.updateItem(hasDate: hasDate, hasPeer: hasPeer)
            }
        }
    }
    
    open func unreadMessageRangeUpdated() {
    }
    
    open func contentFrame() -> CGRect {
        return self.bounds
    }

    /// Bubbles: what winter snow settles on (`BubblesSnow`): the bubble's frame and the view it is in, which moves with
    /// it. Nil for a message without a bubble. `room` is how
    /// high the snow may pile before it covers what the message itself has above the bubble.
    open func bubblesSnowSurface() -> (view: UIView, frame: CGRect, room: CGFloat)? {
        return nil
    }

    /// The bottom of everything the item draws for its message (in this node): `contentFrame()`'s, or lower where
    /// something hangs under it (the buttons under a bubble). A host laying the message out among its own content (the
    /// News tab's post row) makes room down to here.
    open func contentBottom() -> CGFloat {
        return self.contentFrame().maxY
    }
    
    private func playEffectAnimation(effect: AvailableMessageEffects.MessageEffect, force: Bool) {
        guard let item = self.item else {
            return
        }
        if self.playedEffectAnimation && !force {
            return
        }
        self.playedEffectAnimation = true
        // Bubbles: the effect's screen effect too (confetti, hearts, fireworks, balloons), as Messages does.
        BubblesScreenEffects.play(emoticon: effect.emoticon, in: self.view.window)
        
        if let effectAnimation = effect.effectAnimation?._parse() {
            self.playEffectAnimation(resource: effectAnimation.resource)
            if self.fetchEffectDisposable == nil {
                self.fetchEffectDisposable = freeMediaFileResourceInteractiveFetched(account: item.context.account, userLocation: .other, fileReference: .standalone(media: effectAnimation), resource: effectAnimation.resource).startStrict()
            }
        } else {
            let effectSticker = effect.effectSticker._parse()
            if let effectFile = effectSticker.videoThumbnails.first {
                self.playEffectAnimation(resource: effectFile.resource)
                if self.fetchEffectDisposable == nil {
                    self.fetchEffectDisposable = freeMediaFileResourceInteractiveFetched(account: item.context.account, userLocation: .other, fileReference: .standalone(media: effectSticker), resource: effectFile.resource).startStrict()
                }
            }
        }
    }
    
    open func messageEffectTargetView() -> UIView? {
        return nil
    }
    
    private func playEffectAnimation(resource: EngineRawMediaResource) {
        guard let item = self.item else {
            return
        }
        guard let transitionNode = item.controllerInteraction.getMessageTransitionNode() as? ChatMessageTransitionNode else {
            return
        }
        
        let source = AnimatedStickerResourceSource(account: item.context.account, resource: resource, fitzModifier: nil)
        
        let animationSize = CGSize(width: 380.0, height: 380.0)
        let animationNodeFrame: CGRect
        
        guard let messageEffectView = self.messageEffectTargetView() else {
            return
        }
        
        animationNodeFrame = animationSize.centered(around: messageEffectView.convert(messageEffectView.bounds, to: self.view).center)
        
        if self.effectAnimationNodes.count >= 2 {
            return
        }
        
        let incomingMessage = item.message.effectivelyIncoming(item.context.account.peerId)

        do {
            let pathPrefix = item.context.engine.resources.shortLivedResourceCachePathPrefix(id: EngineMediaResource.Id(resource.id))
            
            let additionalAnimationNode: AnimatedStickerNode
            var effectiveScale: CGFloat = 1.0
            #if targetEnvironment(simulator)
            additionalAnimationNode = DirectAnimatedStickerNode()
            effectiveScale = 1.4
            #else
            additionalAnimationNode = DirectAnimatedStickerNode()
            effectiveScale = 1.4
            #endif
            additionalAnimationNode.updateLayout(size: animationSize)
            additionalAnimationNode.setup(source: source, width: Int(animationSize.width * effectiveScale), height: Int(animationSize.height * effectiveScale), playbackMode: .once, mode: .direct(cachePathPrefix: pathPrefix))
            var animationFrame: CGRect
            let offsetScale: CGFloat = 0.3
            animationFrame = animationNodeFrame.offsetBy(dx: incomingMessage ? animationNodeFrame.width * offsetScale : -animationNodeFrame.width * offsetScale, dy: -10.0)
            
            animationFrame = animationFrame.offsetBy(dx: 0.0, dy: self.insets.top)
            additionalAnimationNode.frame = animationFrame
            if incomingMessage {
                additionalAnimationNode.transform = CATransform3DMakeScale(-1.0, 1.0, 1.0)
            }

            let decorationNode = transitionNode.add(decorationView: additionalAnimationNode.view, itemNode: self, aboveEverything: true)
            additionalAnimationNode.completed = { [weak self, weak decorationNode, weak transitionNode] _ in
                guard let decorationNode = decorationNode else {
                    return
                }
                self?.effectAnimationNodes.removeAll(where: { $0 === decorationNode })
                transitionNode?.remove(decorationNode: decorationNode)
            }
            additionalAnimationNode.isPlayingChanged = { [weak self, weak decorationNode, weak transitionNode] isPlaying in
                if !isPlaying {
                    guard let decorationNode = decorationNode else {
                        return
                    }
                    self?.effectAnimationNodes.removeAll(where: { $0 === decorationNode })
                    transitionNode?.remove(decorationNode: decorationNode)
                }
            }

            self.effectAnimationNodes.append(decorationNode)

            additionalAnimationNode.visibility = true
        }
    }
    
    public func removeEffectAnimations() {
        for decorationNode in self.effectAnimationNodes {
            if let additionalAnimationNode = decorationNode.contentView.asyncdisplaykit_node as? AnimatedStickerNode {
                additionalAnimationNode.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false, completion: { [weak additionalAnimationNode] _ in
                    additionalAnimationNode?.visibility = false
                })
            }
        }
    }
    
    public func currentMessageEffect() -> AvailableMessageEffects.MessageEffect? {
        guard let item = self.item else {
            return nil
        }
        var messageEffect: AvailableMessageEffects.MessageEffect?
        for attribute in item.message.attributes {
            if let attribute = attribute as? EffectMessageAttribute {
                if let availableMessageEffects = item.associatedData.availableMessageEffects {
                    for effect in availableMessageEffects.messageEffects {
                        if effect.id == attribute.id {
                            messageEffect = effect
                            break
                        }
                    }
                }
                break
            }
        }
        return messageEffect
    }
    
    public func playMessageEffect(force: Bool) {
        if let messageEffect = self.currentMessageEffect() {
            self.playEffectAnimation(effect: messageEffect, force: force)
        }
    }
}

/// Bubbles: how many checks follow the time of a message when the time is revealed: 0 for incoming, unsent, failed or
/// channel posts, 1 once sent, 2 once read (always 2 in Saved Messages, which has no reader).
private func bubblesTimeRevealCheckCount(item: ChatMessageItem, incoming: Bool) -> Int {
    let message = item.message
    if incoming || message.flags.contains(.Failed) || message.flags.isSending || message.id.namespace != Namespaces.Message.Cloud {
        return 0
    }
    if let channel = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = channel.info {
        return 0
    }
    if message.id.peerId == item.context.account.peerId {
        return 2
    }
    return item.read ? 2 : 1
}

private var bubblesTimeRevealChecksCache: [String: UIImage] = [:]

/// Bubbles: one or two overlapping checkmarks, sized for the 12pt time.
private func bubblesTimeRevealChecksImage(count: Int, color: UIColor) -> UIImage? {
    let key = "\(count)-\(color.argb)"
    if let image = bubblesTimeRevealChecksCache[key] {
        return image
    }
    let configuration = UIImage.SymbolConfiguration(pointSize: 10.0, weight: .semibold)
    guard let check = UIImage(systemName: "checkmark", withConfiguration: configuration)?.withTintColor(color, renderingMode: .alwaysOriginal) else {
        return nil
    }
    let step: CGFloat = 4.5
    let size = CGSize(width: ceil(check.size.width + (count > 1 ? step : 0.0)), height: ceil(check.size.height))
    let image = UIGraphicsImageRenderer(size: size).image { _ in
        for index in 0 ..< count {
            check.draw(at: CGPoint(x: CGFloat(index) * step, y: (size.height - check.size.height) / 2.0))
        }
    }
    bubblesTimeRevealChecksCache[key] = image
    return image
}
