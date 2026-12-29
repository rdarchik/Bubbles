import Foundation
import UIKit
import AsyncDisplayKit
import TelegramCore
import Display
import SwiftSignalKit
import TelegramPresentationData
import ChatTitleActivityNode
import LocalizedPeerData
import AccountContext
import AvatarNode
import TelegramUIPreferences

/// Bubbles: what the typing bubble shows for `activities`, as in the chat itself: the first one that is not plain typing
/// gives its icon. Nil for those that have no bubble (a game, an emoji tap).
func bubblesTypingBubbleActivity(_ activities: [PeerInputActivity]) -> BubblesTypingBubbleView.Activity? {
    var result: BubblesTypingBubbleView.Activity?
    for item in activities {
        let activity: BubblesTypingBubbleView.Activity
        switch item {
        case .typingText:
            activity = .typing
        case .choosingSticker:
            activity = .sticker
        case .recordingVoice:
            activity = .voice
        case .recordingInstantVideo, .uploadingInstantVideo:
            activity = .instantVideo
        case .uploadingPhoto, .uploadingVideo:
            activity = .media
        case .uploadingFile:
            activity = .file
        case .playingGame, .speakingInGroupCall, .interactingWithEmoji, .seeingEmojiInteraction:
            continue
        }
        if result == nil || result == .typing {
            result = activity
        }
    }
    return result
}

/// Simulator checks: a debug build launched with BUBBLES_FAKE_TYPING=1 (or sticker, voice, video, media, file) shows every
/// chat's last sender as doing that.
let bubblesFakeInputActivity: PeerInputActivity? = {
    #if DEBUG
    switch ProcessInfo.processInfo.environment["BUBBLES_FAKE_TYPING"] {
    case "1": return .typingText
    case "sticker": return .choosingSticker
    case "voice": return .recordingVoice
    case "video": return .recordingInstantVideo
    case "media": return .uploadingPhoto(progress: 0)
    case "file": return .uploadingFile(progress: 0)
    default: return nil
    }
    #else
    return nil
    #endif
}()

final class ChatListInputActivitiesNode: ASDisplayNode {
    private let activityNode: ChatTitleActivityNode
    
    /// The activity line as shown ("typing…", "Alice is recording a voice message"), for the row's VoiceOver value.
    private(set) var displayedText: String?
    
    /// Bubbles: someone types — the row shows the chat's typing bubble, as Messages does, in place of the words; in a
    /// group with the typing member's small avatar before it. Recording or sending something adds its icon to the bubble.
    var bubblesContext: AccountContext?
    private var bubblesTypingView: BubblesTypingBubbleView?
    private var bubblesAvatarNode: AvatarNode?
    private static let bubblesTypingScale: CGFloat = 0.7
    private static let bubblesAvatarSize: CGFloat = 22.0

    override init() {
        self.activityNode = ChatTitleActivityNode()
        
        super.init()
        
        self.addSubnode(self.activityNode)
    }

    private func bubblesUpdateTyping(typingPeer: EnginePeer??, activity: BubblesTypingBubbleView.Activity, theme: PresentationTheme) {
        guard let typingPeer else {
            self.activityNode.isHidden = false
            self.bubblesTypingView?.removeFromSuperview()
            self.bubblesTypingView = nil
            self.bubblesAvatarNode?.removeFromSupernode()
            self.bubblesAvatarNode = nil
            return
        }
        self.activityNode.isHidden = true
        var x: CGFloat = 0.0
        if let peer = typingPeer, let context = self.bubblesContext {
            let avatarNode: AvatarNode
            if let current = self.bubblesAvatarNode {
                avatarNode = current
            } else {
                avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 9.0))
                self.bubblesAvatarNode = avatarNode
                self.addSubnode(avatarNode)
            }
            let side = Self.bubblesAvatarSize
            avatarNode.frame = CGRect(x: 0.0, y: 4.0, width: side, height: side)
            avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: side, height: side))
            x = side + 3.0
        } else {
            self.bubblesAvatarNode?.removeFromSupernode()
            self.bubblesAvatarNode = nil
        }
        let view: BubblesTypingBubbleView
        if let current = self.bubblesTypingView {
            view = current
        } else {
            view = BubblesTypingBubbleView()
            view.layer.anchorPoint = CGPoint()
            view.transform = CGAffineTransform(scaleX: Self.bubblesTypingScale, y: Self.bubblesTypingScale)
            self.bubblesTypingView = view
            self.view.addSubview(view)
            view.startAnimating()
        }
        let colors = BubblesTypingBubbleView.distinctColors(fillColor: theme.chat.message.incoming.bubble.withoutWallpaper.fill.first ?? UIColor(rgb: 0xe9e9eb), dotColor: theme.chat.message.incoming.secondaryTextColor, background: theme.chatList.backgroundColor)
        view.update(fillColor: colors.fill, dotColor: colors.dot, activity: activity)
        // The bubble's view keeps its tail on the left, in an 8pt margin: the tail sits against the avatar, or the text's edge.
        view.bounds = CGRect(origin: CGPoint(), size: CGSize(width: BubblesTypingBubbleView.width(for: activity) + 8.0, height: BubblesTypingBubbleView.size.height + 9.0))
        view.center = CGPoint(x: x - 2.0, y: 2.0)
    }

    override func didEnterHierarchy() {
        super.didEnterHierarchy()
        // A list cell leaves the window and comes back: its dots start again.
        self.bubblesTypingView?.startAnimating()
    }
    
    func asyncLayout() -> (CGSize, ChatListPresentationData, UIColor, EnginePeer.Id?, [(EnginePeer, PeerInputActivity)]) -> (CGSize, () -> Void) {
        return { [weak self] boundingSize, presentationData, color, peerId, activities in
            let strings = presentationData.strings
            
            let textFont = Font.regular(floor(presentationData.fontSize.itemListBaseFontSize * 15.0 / 17.0))
            
            var state = ChatTitleActivityNodeState.none
            
            if !activities.isEmpty {
                var commonKey: Int32? = activities[0].1.key
                for i in 1 ..< activities.count {
                    if activities[i].1.key != commonKey {
                        commonKey = nil
                        break
                    }
                }
                
                let lightColor = color.withAlphaComponent(0.85)
                
                if activities.count == 1 {
                    if activities[0].0.id == peerId {
                        let text: String
                        switch activities[0].1 {
                            case .uploadingVideo:
                                text = strings.Activity_UploadingVideo
                            case .uploadingInstantVideo:
                                text = strings.Activity_UploadingVideoMessage
                            case .uploadingPhoto:
                                text = strings.Activity_UploadingPhoto
                            case .uploadingFile:
                                text = strings.Activity_UploadingDocument
                            case .recordingVoice:
                                text = strings.Activity_RecordingAudio
                            case .recordingInstantVideo:
                                text = strings.Activity_RecordingVideoMessage
                            case .playingGame:
                                text = strings.Activity_PlayingGame
                            case .typingText:
                                text = strings.DialogList_Typing
                            case .choosingSticker:
                                text = strings.Activity_ChoosingSticker
                            case let .interactingWithEmoji(emoticon, _, _):
                                text = strings.Activity_TappingInteractiveEmoji(emoticon).string
                            case .speakingInGroupCall, .seeingEmojiInteraction:
                                text = ""
                        }
                        let string = NSAttributedString(string: text, font: textFont, textColor: color)
                        
                        switch activities[0].1 {
                            case .typingText:
                                state = .typingText(string, lightColor)
                            case .recordingVoice:
                                state = .recordingVoice(string, lightColor)
                            case .recordingInstantVideo:
                                state = .recordingVideo(string, lightColor)
                            case .uploadingFile, .uploadingInstantVideo, .uploadingPhoto, .uploadingVideo:
                                state = .uploading(string, lightColor)
                            case .playingGame:
                                state = .playingGame(string, lightColor)
                            case .speakingInGroupCall:
                                state = .typingText(string, lightColor)
                            case .choosingSticker:
                                state = .choosingSticker(string, lightColor)
                            case .interactingWithEmoji:
                                state = .interactingWithEmoji(string, lightColor)
                            case .seeingEmojiInteraction:
                                state = .none
                        }
                    } else {
                        let text: String
                        if let _ = commonKey {
                            let peerTitle = activities[0].0.compactDisplayTitle
                            switch activities[0].1 {
                                case .uploadingVideo:
                                    text = strings.DialogList_SingleUploadingVideoSuffix(peerTitle).string
                                case .uploadingInstantVideo:
                                    text = strings.DialogList_SingleUploadingVideoSuffix(peerTitle).string
                                case .uploadingPhoto:
                                    text = strings.DialogList_SingleUploadingPhotoSuffix(peerTitle).string
                                case .uploadingFile:
                                    text = strings.DialogList_SingleUploadingFileSuffix(peerTitle).string
                                case .recordingVoice:
                                    text = strings.DialogList_SingleRecordingAudioSuffix(peerTitle).string
                                case .recordingInstantVideo:
                                    text = strings.DialogList_SingleRecordingVideoMessageSuffix(peerTitle).string
                                case .playingGame:
                                    text = strings.DialogList_SinglePlayingGameSuffix(peerTitle).string
                                case .typingText:
                                    text = strings.DialogList_SingleTypingSuffix(peerTitle).string
                                case .choosingSticker:
                                    text = strings.DialogList_SingleChoosingStickerSuffix(peerTitle).string
                                case .speakingInGroupCall, .seeingEmojiInteraction, .interactingWithEmoji:
                                    text = ""
                            }
                        } else {
                            text = activities[0].0.compactDisplayTitle
                        }
                        let string = NSAttributedString(string: text, font: textFont, textColor: color)
                        
                        switch activities[0].1 {
                            case .typingText:
                                state = .typingText(string, lightColor)
                            case .recordingVoice:
                                state = .recordingVoice(string, lightColor)
                            case .recordingInstantVideo:
                                state = .recordingVideo(string, lightColor)
                            case .uploadingFile, .uploadingInstantVideo, .uploadingPhoto, .uploadingVideo:
                                state = .uploading(string, lightColor)
                            case .playingGame:
                                state = .playingGame(string, lightColor)
                            case .speakingInGroupCall:
                                state = .typingText(string, lightColor)
                            case .choosingSticker:
                                state = .choosingSticker(string, lightColor)
                            case .seeingEmojiInteraction, .interactingWithEmoji:
                                state = .none
                        }
                    }
                } else {
                    let string: NSAttributedString
                    if activities.count > 1 {
                        let peerTitle = activities[0].0.compactDisplayTitle
                        if activities.count == 2 {
                            let secondPeerTitle = activities[1].0.compactDisplayTitle
                            string = NSAttributedString(string: strings.DialogList_MultipleTypingPair(peerTitle, secondPeerTitle).string, font: textFont, textColor: color)
                        } else {
                            string = NSAttributedString(string: strings.DialogList_MultipleTyping(peerTitle, strings.DialogList_MultipleTypingSuffix(activities.count - 1).string).string, font: textFont, textColor: color)
                        }
                    } else {
                        string = NSAttributedString(string: strings.DialogList_MultipleTypingSuffix(activities.count).string, font: textFont, textColor: color)
                    }
                    state = .typingText(string, lightColor)
                }
            }
            
            // Bubbles: `.some(nil)` is a private chat's (no avatar).
            var bubblesTypingPeer: EnginePeer?? = nil
            let bubblesActivity = bubblesTypingBubbleActivity(activities.map { $0.1 })
            if bubblesActivity != nil {
                bubblesTypingPeer = activities[0].0.id == peerId ? .some(nil) : .some(activities[0].0)
            }
            let theme = presentationData.theme
            return (boundingSize, {
                if let strongSelf = self {
                    strongSelf.bubblesUpdateTyping(typingPeer: bubblesTypingPeer, activity: bubblesActivity ?? .typing, theme: theme)
                    switch state {
                    case .none:
                        strongSelf.displayedText = nil
                    case let .info(text, _), let .typingText(text, _), let .uploading(text, _), let .recordingVoice(text, _), let .recordingVideo(text, _), let .playingGame(text, _), let .choosingSticker(text, _), let .interactingWithEmoji(text, _):
                        strongSelf.displayedText = text.string.isEmpty ? nil : text.string
                    }
                    let _ = strongSelf.activityNode.transitionToState(state, animation: .none)
                    let size = strongSelf.activityNode.updateLayout(CGSize(width: boundingSize.width - 12.0, height: boundingSize.height), alignment: .left)
                    strongSelf.activityNode.frame = CGRect(origin: CGPoint(x: -3.0, y: 1.0), size: size)
                }
            })
        }
    }
}
