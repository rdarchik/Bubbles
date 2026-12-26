import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import SwiftSignalKit
import TelegramPresentationData
import UniversalMediaPlayer
import AppBundle
import ContextUI
import AnimationUI
import ManagedAnimationNode
import ChatPresentationInterfaceState
import ChatSendButtonRadialStatusNode
import AudioWaveformNode
import ChatInputPanelNode
import TooltipUI
import TelegramNotices
import ComponentFlow
import MediaScrubberComponent
import AnimatedCountLabelNode
import ChatRecordingViewOnceButtonNode
import GlassBackgroundComponent
import ComponentFlow
import ComponentDisplayAdapters

#if SWIFT_PACKAGE
extension AudioWaveformNode: CustomMediaPlayerScrubbingForegroundNode {
}
#else
extension AudioWaveformNode: @retroactive CustomMediaPlayerScrubbingForegroundNode {
}
#endif

final class ChatRecordingPreviewViewForOverlayContent: UIView, ChatInputPanelViewForOverlayContent {
    let ignoreHit: (UIView, CGPoint) -> Bool
    
    init(ignoreHit: @escaping (UIView, CGPoint) -> Bool) {
        self.ignoreHit = ignoreHit
        
        super.init(frame: CGRect())
    }
    
    required init(coder: NSCoder) {
        preconditionFailure()
    }
    
    func maybeDismissContent(point: CGPoint) {
        for subview in self.subviews.reversed() {
            if let _ = subview.hitTest(self.convert(point, to: subview), with: nil) {
                return
            }
        }
    }
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for subview in self.subviews.reversed() {
            if let result = subview.hitTest(self.convert(point, to: subview), with: event) {
                return result
            }
        }
        
        if event == nil || self.ignoreHit(self, point) {
            return nil
        }
        
        return nil
    }
}

/// The Play pill's glass, drawn: the strip under it is in the input field's own glass, and a native glass in a glass's
/// content renders nothing (measured on iOS 27: the strip showed through untouched). A tint of the strip a little
/// lighter than it, solid (glass would blur the waveform under it away), a sheen over its top and a thin rim lit from
/// the top left, as the glass's own edges are.
private final class PlayButtonGlassView: UIView {
    let contentView: UIView
    private let fillView: UIView
    /// The same light as the strip's and the send buttons', over a lighter fill.
    private let highlightLayer: TintedGlassHighlightLayer

    override init(frame: CGRect) {
        self.contentView = UIView()
        self.fillView = UIView()
        self.fillView.clipsToBounds = true
        self.highlightLayer = TintedGlassHighlightLayer()

        super.init(frame: frame)

        self.addSubview(self.fillView)
        self.layer.addSublayer(self.highlightLayer)
        self.addSubview(self.contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(size: CGSize, color: UIColor, transition: ContainedViewLayoutTransition) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        let cornerRadius = size.height * 0.5
        self.fillView.backgroundColor = color.mixedWith(.white, alpha: 0.1)
        transition.updateFrame(view: self.fillView, frame: bounds)
        transition.updateCornerRadius(layer: self.fillView.layer, cornerRadius: cornerRadius)
        transition.updateFrame(layer: self.highlightLayer, frame: bounds)
        self.highlightLayer.update(size: size, cornerRadius: cornerRadius, transition: transition)
        transition.updateFrame(view: self.contentView, frame: bounds)
    }
}

final class PlayButtonNode: ASDisplayNode {
    /// A glass pill on the waveform's strip, with Play and the duration on it in the strip's foreground colour.
    private let backgroundView: PlayButtonGlassView
    let playButton: HighlightableButtonNode
    fileprivate let playPauseIconNode: PlayPauseIconNode
    let durationLabel: MediaPlayerTimeTextNode
    
    private var theme: PresentationTheme
    /// Bubbles, as in Messages: a round Play button alone at the strip's left, the duration elsewhere.
    var bubblesCircle = false
    
    var pressed: () -> Void = {}
    
    init(theme: PresentationTheme) {
        self.theme = theme
        
        self.backgroundView = PlayButtonGlassView()
        
        self.playButton = HighlightableButtonNode()
        self.playButton.displaysAsynchronously = false
        
        self.playPauseIconNode = PlayPauseIconNode()
        self.playPauseIconNode.enqueueState(.play, animated: false)
        self.playPauseIconNode.customColor = bubblesPreviewForeground(theme)
        
        self.durationLabel = MediaPlayerTimeTextNode(textColor: bubblesPreviewForeground(theme), textFont: Font.with(size: 13.0, weight: .semibold, traits: .monospacedNumbers))
        self.durationLabel.alignment = .right
        self.durationLabel.mode = .normal
        self.durationLabel.showDurationIfNotStarted = true
        
        super.init()
        
        self.view.addSubview(self.backgroundView)
        self.addSubnode(self.playButton)
        self.backgroundView.contentView.addSubview(self.playPauseIconNode.view)
        self.backgroundView.contentView.addSubview(self.durationLabel.view)
        
        self.playButton.addTarget(self, action: #selector(self.buttonPressed), forControlEvents: .touchUpInside)
        self.playButton.accessibilityTraits = [.button, .startsMediaSession]
    }
    
    func updateAccessibility(strings: PresentationStrings, isPlaying: Bool) {
        self.playButton.accessibilityLabel = isPlaying ? strings.VoiceOver_Media_PlaybackPause : strings.VoiceOver_Media_PlaybackPlay
    }
    
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return self.backgroundView.frame.contains(point)
    }
    
    @objc private func buttonPressed() {
        self.pressed()
    }
    
    func update(theme: PresentationTheme, size: CGSize, transition: ContainedViewLayoutTransition) {
        if self.theme !== theme {
            self.theme = theme
            self.playPauseIconNode.customColor = bubblesPreviewForeground(theme)
            self.durationLabel.textColor = bubblesPreviewForeground(theme)
        }
        
        if self.bubblesCircle {
            let control = theme.chat.inputPanel.panelControlColor
            self.playPauseIconNode.customColor = control
            let diameter = min(size.width, size.height)
            let backgroundFrame = CGRect(origin: CGPoint(x: 0.0, y: floor((size.height - diameter) / 2.0)), size: CGSize(width: diameter, height: diameter))
            transition.updateFrame(view: self.backgroundView, frame: backgroundFrame)
            self.backgroundView.update(size: backgroundFrame.size, color: control.withMultipliedAlpha(0.14), transition: transition)
            self.playPauseIconNode.frame = CGRect(origin: CGPoint(x: floor((diameter - 21.0) / 2.0) + 1.0, y: floor((diameter - 21.0) / 2.0)), size: CGSize(width: 21.0, height: 21.0))
            self.durationLabel.alpha = 0.0
            self.playButton.frame = CGRect(origin: .zero, size: size)
            return
        }
        self.playPauseIconNode.customColor = bubblesPreviewForeground(theme)
        
        var buttonSize = CGSize(width: 63.0, height: 22.0)
        if size.width < 70.0 {
            buttonSize.width = 27.0
        }
        
        let backgroundFrame = buttonSize.centered(in: CGRect(origin: .zero, size: size))
        transition.updateFrame(view: self.backgroundView, frame: backgroundFrame)
        // On the strip's own colour, which its foreground colour reads on.
        self.backgroundView.update(size: backgroundFrame.size, color: bubblesPreviewFill(theme), transition: transition)
                
        self.playPauseIconNode.frame = CGRect(origin: CGPoint(x: 3.0, y: 1.0 - UIScreenPixel), size: CGSize(width: 21.0, height: 21.0))
                               
        transition.updateFrame(node: self.durationLabel, frame: CGRect(origin: CGPoint(x: 18.0, y: 3.0), size: CGSize(width: 35.0, height: 20.0)))
        transition.updateAlpha(node: self.durationLabel, alpha: buttonSize.width > 27.0 ? 1.0 : 0.0)
        
        self.playButton.frame = CGRect(origin: .zero, size: size)
    }
}

private final class ClippedWaveformNode: ASDisplayNode, CustomMediaPlayerScrubbingForegroundNode {
    let waveformNode: AudioWaveformNode
    let waveformLeftMaskView: UIImageView
    let waveformRightMaskView: UIImageView
    let waveformMaskView: UIView
    let foregroundClippingContainer: ASDisplayNode
    let foregroundWaveformNode: AudioWaveformNode
    
    var progress: CGFloat? {
        didSet {
            if self.progress != oldValue {
                self.waveformNode.progress = self.progress
                self.foregroundWaveformNode.progress = self.progress
            }
        }
    }
    
    override var frame: CGRect {
        didSet {
            self.updateLayout()
        }
    }
    
    override var bounds: CGRect {
        didSet {
            self.updateLayout()
        }
    }
    
    override init() {
        self.waveformNode = AudioWaveformNode()
        
        self.waveformMaskView = UIView()
        self.waveformLeftMaskView = UIImageView()
        self.waveformLeftMaskView.layer.anchorPoint = CGPoint(x: 1.0, y: 0.0)
        self.waveformLeftMaskView.backgroundColor = .white
        self.waveformMaskView.addSubview(self.waveformLeftMaskView)
        self.waveformRightMaskView = UIImageView()
        self.waveformRightMaskView.layer.anchorPoint = CGPoint()
        self.waveformRightMaskView.backgroundColor = .white
        self.waveformMaskView.addSubview(self.waveformRightMaskView)
        
        self.foregroundClippingContainer = ASDisplayNode()
        self.foregroundClippingContainer.clipsToBounds = true
        self.foregroundClippingContainer.anchorPoint = CGPoint()
        
        self.foregroundWaveformNode = AudioWaveformNode()
        self.foregroundWaveformNode.isLayerBacked = true
        self.foregroundClippingContainer.addSubnode(self.foregroundWaveformNode)
        
        super.init()
        
        self.addSubnode(self.waveformNode)
        self.waveformNode.view.mask = self.waveformMaskView
        self.addSubnode(self.foregroundClippingContainer)
    }
    
    private func updateLayout() {
        self.waveformNode.frame = CGRect(origin: CGPoint(), size: self.bounds.size)
        self.foregroundWaveformNode.frame = CGRect(origin: CGPoint(), size: self.bounds.size)
        
        self.waveformLeftMaskView.bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
        self.waveformRightMaskView.bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
    }
    
    func updateClipping(minX: CGFloat, maxX: CGFloat, transition: ContainedViewLayoutTransition) {
        let clippingFrame = CGRect(origin: CGPoint(x: minX, y: 0.0), size: CGSize(width: max(0.0, maxX - minX), height: 40.0 - 2.0 * 2.0))
        transition.updatePosition(node: self.foregroundClippingContainer, position: clippingFrame.origin)
        transition.updateBounds(node: self.foregroundClippingContainer, bounds: CGRect(origin: CGPoint(x: minX, y: 0.0), size: clippingFrame.size))
        
        transition.updatePosition(layer: self.waveformLeftMaskView.layer, position: CGPoint(x: minX, y: 0.0))
        transition.updatePosition(layer: self.waveformRightMaskView.layer, position: CGPoint(x: maxX, y: 0.0))
    }
}

public final class ChatRecordingPreviewInputPanelNodeImpl: ChatInputPanelNode {
    /// The voice message's trim handles moved: the part kept (seconds), and whether the drag is over.
    public var voiceTrimUpdated: ((_ start: Double, _ end: Double, _ isFinal: Bool) -> Void)?

    private let waveformButton: ASButtonNode
    let waveformBackgroundNodeImpl: ASImageNode
    /// The strip is tinted glass: its light, drawn over its fill (it is in the field's glass, where real glass shows
    /// nothing), under the waveform.
    private let waveformHighlightLayer: TintedGlassHighlightLayer
    var waveformBackgroundNode: ASDisplayNode {
        return self.waveformBackgroundNodeImpl
    }
    
    let trimViewImpl: TrimView
    var trimView: UIView {
        return self.trimViewImpl
    }
    let playButtonNodeImpl: PlayButtonNode
    var playButtonNode: ASDisplayNode {
        return self.playButtonNodeImpl
    }
    
    let scrubber = ComponentView<Empty>()

    private let waveformNode: ClippedWaveformNode
    private let tintWaveformNode: AudioWaveformNode
    private let waveformForegroundNode: AudioWaveformNode
    let waveformScrubberNodeImpl: MediaPlayerScrubbingNode
    var waveformScrubberNode: ASDisplayNode {
        return self.waveformScrubberNodeImpl
    }
    
    private var presentationInterfaceState: ChatPresentationInterfaceState?
    
    private var mediaPlayer: MediaPlayer?
    
    private var statusValue: MediaPlayerStatus?
    private let statusDisposable = MetaDisposable()
    private var scrubbingDisposable: Disposable?
    
    private var positionTimer: SwiftSignalKit.Timer?
    /// Bubbles: where the bars go between Play and "+ 0:10" (nil: Telegram's own layout).
    private var bubblesWaveformRange: (minX: CGFloat, maxX: CGFloat)?
    
    private(set) var gestureRecognizer: ContextGesture?
    
    public let tintMaskView: UIView = UIView()

    /// Bubbles, as in Messages: "+ 0:10" at the strip's right — the length so far, and a tap records more.
    private let bubblesRecordMoreButton = HighlightableButtonNode()
    private let bubblesRecordMoreBackground = ASDisplayNode()
    private let bubblesRecordMoreLabel = ImmediateTextNode()
    
    public init(theme: PresentationTheme) {
        self.waveformBackgroundNodeImpl = ASImageNode()
        self.waveformBackgroundNodeImpl.isLayerBacked = true
        self.waveformBackgroundNodeImpl.displaysAsynchronously = false
        self.waveformBackgroundNodeImpl.displayWithoutProcessing = true
        self.waveformBackgroundNodeImpl.image = generateStretchableFilledCircleImage(diameter: 40.0 - 2.0 * 2.0, color: bubblesPreviewFill(theme))
        self.waveformHighlightLayer = TintedGlassHighlightLayer()
        
        self.waveformButton = ASButtonNode()
        self.waveformButton.accessibilityTraits.insert(.startsMediaSession)
        
        self.waveformNode = ClippedWaveformNode()
        self.waveformForegroundNode = AudioWaveformNode()
        self.waveformForegroundNode.isLayerBacked = true
        
        self.tintWaveformNode = AudioWaveformNode()
        self.tintWaveformNode.isLayerBacked = true
        
        self.waveformScrubberNodeImpl = MediaPlayerScrubbingNode(content: .custom(backgroundNode: self.waveformNode, foregroundContentNode: self.waveformForegroundNode))
        
        self.trimViewImpl = TrimView(frame: .zero)
        self.trimViewImpl.isHollow = true
        self.playButtonNodeImpl = PlayButtonNode(theme: theme)
        
        super.init()
        
        self.tintMaskView.layer.addSublayer(self.tintWaveformNode.layer)
        
        self.viewForOverlayContent = ChatRecordingPreviewViewForOverlayContent(
            ignoreHit: { [weak self] view, point in
                guard let strongSelf = self else {
                    return false
                }
                if strongSelf.view.hitTest(view.convert(point, to: strongSelf.view), with: nil) != nil {
                    return true
                }
                if view.convert(point, to: strongSelf.view).y > strongSelf.view.bounds.maxY {
                    return true
                }
                return false
            }
        )
        
        self.addSubnode(self.waveformBackgroundNodeImpl)
        self.layer.addSublayer(self.waveformHighlightLayer)
        self.addSubnode(self.waveformScrubberNode)
        //self.addSubnode(self.waveformButton)
        
        self.view.addSubview(self.trimViewImpl)
        self.addSubnode(self.playButtonNodeImpl)

        self.bubblesRecordMoreBackground.isUserInteractionEnabled = false
        self.bubblesRecordMoreLabel.isUserInteractionEnabled = false
        self.bubblesRecordMoreLabel.displaysAsynchronously = false
        self.bubblesRecordMoreButton.addSubnode(self.bubblesRecordMoreBackground)
        self.bubblesRecordMoreButton.addSubnode(self.bubblesRecordMoreLabel)
        self.bubblesRecordMoreButton.isHidden = true
        self.addSubnode(self.bubblesRecordMoreButton)
        self.bubblesRecordMoreButton.addTarget(self, action: #selector(self.recordMorePressed), forControlEvents: .touchUpInside)
        
        self.playButtonNodeImpl.pressed = { [weak self] in
            guard let self else {
                return
            }
            self.waveformPressed()
        }
                
        self.waveformScrubberNodeImpl.seek = { [weak self] timestamp in
            guard let self else {
                return
            }
            var timestamp = timestamp
            if let recordedMediaPreview = self.presentationInterfaceState?.interfaceState.mediaDraftState, case let .audio(audio) = recordedMediaPreview, let trimRange = audio.trimRange {
                timestamp = max(trimRange.lowerBound, min(timestamp, trimRange.upperBound))
            }
            self.mediaPlayer?.seek(timestamp: timestamp)
        }
        
        self.scrubbingDisposable = (self.waveformScrubberNodeImpl.scrubbingPosition
        |> deliverOnMainQueue).startStrict(next: { [weak self] value in
            guard let self else {
                return
            }
            let transition = ContainedViewLayoutTransition.animated(duration: 0.3, curve: .easeInOut)
            transition.updateAlpha(node: self.playButtonNodeImpl, alpha: value != nil ? 0.0 : 1.0)
        })
        
        self.waveformButton.addTarget(self, action: #selector(self.waveformPressed), forControlEvents: .touchUpInside)
    }
    
    deinit {
        self.mediaPlayer?.pause()
        self.statusDisposable.dispose()
        self.scrubbingDisposable?.dispose()
        self.positionTimer?.invalidate()
    }
    
    override public func didLoad() {
        super.didLoad()
        
        self.view.disablesInteractiveTransitionGestureRecognizer = true
    }
    
    private func ensureHasTimer() {
        if self.positionTimer == nil {
            let timer = SwiftSignalKit.Timer(timeout: 0.5, repeat: true, completion: { [weak self] in
                self?.checkPosition()
            }, queue: Queue.mainQueue())
            self.positionTimer = timer
            timer.start()
        }
    }
    
    func checkPosition() {
        guard let statusValue = self.statusValue, let recordedMediaPreview = self.presentationInterfaceState?.interfaceState.mediaDraftState, case let .audio(audio) = recordedMediaPreview, let trimRange = audio.trimRange, let mediaPlayer = self.mediaPlayer else {
            return
        }
        let timestampSeconds: Double
        if !statusValue.generationTimestamp.isZero {
            timestampSeconds = statusValue.timestamp + (CACurrentMediaTime() - statusValue.generationTimestamp)
        } else {
            timestampSeconds = statusValue.timestamp
        }
        if timestampSeconds >= trimRange.upperBound {
            mediaPlayer.seek(timestamp: trimRange.lowerBound, play: false)
        }
    }
    
    private func stopTimer() {
        self.positionTimer?.invalidate()
        self.positionTimer = nil
    }
    
    private func maybePresentViewOnceTooltip() {
        /*guard let context = self.context else {
            return
        }
        let _ = (ApplicationSpecificNotice.getVoiceMessagesPlayOnceSuggestion(accountManager: context.sharedContext.accountManager)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] counter in
            guard let self, let interfaceState = self.presentationInterfaceState else {
                return
            }
            if counter >= 3 {
                return
            }

            Queue.mainQueue().after(0.3) {
                self.displayViewOnceTooltip(text: interfaceState.strings.Chat_TapToPlayVoiceMessageOnceTooltip, hasIcon: true)
            }
        
            let _ = ApplicationSpecificNotice.incrementVoiceMessagesPlayOnceSuggestion(accountManager: context.sharedContext.accountManager).startStandalone()
        })*/
    }
    
    override public func updateLayout(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat, additionalSideInsets: UIEdgeInsets, maxHeight: CGFloat, maxOverlayHeight: CGFloat, isSecondary: Bool, transition: ContainedViewLayoutTransition, interfaceState: ChatPresentationInterfaceState, metrics: LayoutMetrics, deviceMetrics: DeviceMetrics, isMediaInputExpanded: Bool) -> CGFloat {
        let waveformBackgroundFrame = CGRect(origin: CGPoint(x: 3.0, y: 3.0), size: CGSize(width: width - 3.0 * 2.0, height: 40.0 - 3.0 * 2.0))
        
        if self.presentationInterfaceState != interfaceState {
            let themeUpdated = self.presentationInterfaceState?.theme !== interfaceState.theme
            var updateWaveform = false
            if self.presentationInterfaceState?.interfaceState.mediaDraftState != interfaceState.interfaceState.mediaDraftState {
                updateWaveform = true
            }
            if self.presentationInterfaceState?.strings !== interfaceState.strings {
                self.waveformButton.accessibilityLabel = interfaceState.strings.VoiceOver_Chat_RecordPreviewVoiceMessage
                self.playButtonNodeImpl.updateAccessibility(strings: interfaceState.strings, isPlaying: self.statusValue != nil)
            }
            
            self.presentationInterfaceState = interfaceState
                    
            if let recordedMediaPreview = interfaceState.interfaceState.mediaDraftState, let context = self.context {
                switch recordedMediaPreview {
                case let .audio(audio):
                    self.waveformButton.isHidden = false
                    self.waveformBackgroundNodeImpl.isHidden = false
                    self.waveformForegroundNode.isHidden = false
                    self.waveformScrubberNodeImpl.isHidden = false
                    self.playButtonNodeImpl.isHidden = false
                    
                    if let view = self.scrubber.view, view.superview != nil {
                        view.removeFromSuperview()
                    }
                    
                    if updateWaveform || themeUpdated {
                        if interfaceState.bubbleCorners.bubbleMode {
                            // Messages: grey bars on the field, the played part in the field's own text colour.
                            let control = interfaceState.theme.chat.inputPanel.panelControlColor
                            self.waveformNode.waveformNode.setup(color: control.withMultipliedAlpha(0.35), gravity: .center, waveform: audio.waveform)
                            self.waveformNode.foregroundWaveformNode.setup(color: control.withMultipliedAlpha(0.35), gravity: .center, waveform: audio.waveform)
                            self.waveformForegroundNode.setup(color: control, gravity: .center, waveform: audio.waveform)
                        } else {
                            self.waveformNode.waveformNode.setup(color: interfaceState.theme.chat.inputPanel.panelControlColor.withMultipliedAlpha(0.4), gravity: .center, waveform: audio.waveform)
                            self.waveformNode.foregroundWaveformNode.setup(color: bubblesPreviewForeground(interfaceState.theme).withMultipliedAlpha(0.5), gravity: .center, waveform: audio.waveform)
                            self.waveformForegroundNode.setup(color: bubblesPreviewForeground(interfaceState.theme), gravity: .center, waveform: audio.waveform)
                        }
                        self.tintWaveformNode.setup(color: UIColor(white: 0.0, alpha: 0.5), gravity: .center, waveform: audio.waveform)
                    }
                    if themeUpdated {
                        self.waveformBackgroundNodeImpl.image = generateStretchableFilledCircleImage(diameter: 40.0 - 2.0 * 2.0, color: bubblesPreviewFill(interfaceState.theme))
                    }
                    if updateWaveform {
                        if self.mediaPlayer != nil {
                            self.mediaPlayer?.pause()
                        }
                        let mediaManager = context.sharedContext.mediaManager
                        let mediaPlayer = MediaPlayer(audioSessionManager: mediaManager.audioSession, postbox: context.account.postbox, userLocation: .other, userContentType: .audio, resourceReference: .standalone(resource: audio.resource), streamable: .none, video: false, preferSoftwareDecoding: false, enableSound: true, fetchAutomatically: true)
                        mediaPlayer.actionAtEnd = .action { [weak self] in
                            guard let self else {
                                return
                            }
                            Queue.mainQueue().async {
                                guard let interfaceState = self.presentationInterfaceState else {
                                    return
                                }
                                var timestamp: Double = 0.0
                                if let recordedMediaPreview = interfaceState.interfaceState.mediaDraftState, case let .audio(audio) = recordedMediaPreview, let trimRange = audio.trimRange {
                                    timestamp = trimRange.lowerBound
                                }
                                self.mediaPlayer?.seek(timestamp: timestamp, play: false)
                            }
                        }
                        self.mediaPlayer = mediaPlayer
                        self.playButtonNodeImpl.durationLabel.defaultDuration = Double(audio.duration)
                        self.playButtonNodeImpl.durationLabel.status = mediaPlayer.status
                        self.playButtonNodeImpl.durationLabel.trimRange = audio.trimRange
                        self.waveformScrubberNodeImpl.status = mediaPlayer.status
                        
                        self.statusDisposable.set((mediaPlayer.status
                        |> deliverOnMainQueue).startStrict(next: { [weak self] status in
                            if let self {
                                switch status.status {
                                case .playing, .buffering(_, true, _, _):
                                    self.statusValue = status
                                    if let recordedMediaPreview = self.presentationInterfaceState?.interfaceState.mediaDraftState, case let .audio(audio) = recordedMediaPreview, let _ = audio.trimRange {
                                        self.ensureHasTimer()
                                    }
                                    self.playButtonNodeImpl.playPauseIconNode.enqueueState(.pause, animated: true)
                                    if let strings = self.presentationInterfaceState?.strings {
                                        self.playButtonNodeImpl.updateAccessibility(strings: strings, isPlaying: true)
                                    }
                                default:
                                    self.statusValue = nil
                                    self.stopTimer()
                                    self.playButtonNodeImpl.playPauseIconNode.enqueueState(.play, animated: true)
                                    if let strings = self.presentationInterfaceState?.strings {
                                        self.playButtonNodeImpl.updateAccessibility(strings: strings, isPlaying: false)
                                    }
                                }
                            }
                        }))
                    }
                    
                    // Bubbles, as in Messages: Play at the left, "+ 0:10" at the right, and the bars with their trim
                    // handles between them.
                    let bubblesMode = interfaceState.bubbleCorners.bubbleMode
                    let bubblesPlaySize = CGSize(width: 34.0, height: 34.0)
                    let bubblesPlayX: CGFloat = 16.0
                    var bubblesPillFrame = CGRect()
                    var trimFrame = waveformBackgroundFrame
                    if bubblesMode {
                        let length = audio.trimRange.map { $0.upperBound - $0.lowerBound } ?? Double(audio.duration)
                        bubblesPillFrame = self.updateBubblesRecordMore(width: width, length: length, canRecordMore: true, theme: interfaceState.theme)
                        let trimMinX = bubblesPlayX + bubblesPlaySize.width + 4.0
                        trimFrame = CGRect(x: trimMinX, y: 3.0, width: max(60.0, bubblesPillFrame.minX - 4.0 - trimMinX), height: 40.0 - 3.0 * 2.0)
                    }

                    let minDuration = max(1.0, 56.0 * audio.duration / trimFrame.size.width)
                    let (leftHandleFrame, rightHandleFrame) = self.trimViewImpl.update(
                        style: .voiceMessage,
                        theme: interfaceState.theme,
                        visualInsets: .zero,
                        scrubberSize: trimFrame.size,
                        duration: audio.duration,
                        startPosition: audio.trimRange?.lowerBound ?? 0.0,
                        endPosition: audio.trimRange?.upperBound ?? Double(audio.duration),
                        position: 0.0,
                        minDuration: minDuration,
                        maxDuration: Double(audio.duration),
                        transition: .immediate
                    )
                    
                    let waveformForegroundFrame = CGRect(origin: CGPoint(x: 3.0 + leftHandleFrame.minX, y: 3.0), size: CGSize(width: rightHandleFrame.maxX - leftHandleFrame.minX, height: 40.0 - 3.0 * 2.0))
                    transition.updateFrame(node: self.waveformBackgroundNodeImpl, frame: waveformForegroundFrame)
                    self.waveformHighlightLayer.isHidden = false
                    transition.updateFrame(layer: self.waveformHighlightLayer, frame: waveformForegroundFrame)
                    self.waveformHighlightLayer.update(size: waveformForegroundFrame.size, transition: transition)
                    
                    self.waveformNode.updateClipping(minX: leftHandleFrame.minX - 19.0, maxX: rightHandleFrame.maxX - 19.0, transition: transition)
                    
                    self.trimViewImpl.trimUpdated = { [weak self] start, end, updatedEnd, apply in
                        if let self {
                            self.mediaPlayer?.pause()
                            self.interfaceInteraction?.updateRecordingTrimRange(start, end, updatedEnd, apply)
                            self.voiceTrimUpdated?(start, end, apply)
                            if apply {
                                if !updatedEnd {
                                    self.mediaPlayer?.seek(timestamp: start, play: true)
                                } else {
                                    self.mediaPlayer?.seek(timestamp: max(0.0, end - 1.0), play: true)
                                }
                                self.playButtonNodeImpl.durationLabel.isScrubbing = false
                                Queue.mainQueue().after(0.1) {
                                    self.waveformForegroundNode.alpha = 1.0
                                }
                            } else {
                                self.playButtonNodeImpl.durationLabel.isScrubbing = true
                                self.waveformForegroundNode.alpha = 0.0
                            }
                            
                            let startFraction = start / Double(audio.duration)
                            let endFraction = end / Double(audio.duration)
                            self.waveformForegroundNode.trimRange = startFraction ..< endFraction
                        }
                    }
                    self.trimViewImpl.frame = waveformBackgroundFrame
                    self.trimViewImpl.isHidden = audio.duration < 2.0
                    
                    self.playButtonNodeImpl.bubblesCircle = interfaceState.bubbleCorners.bubbleMode
                    if interfaceState.bubbleCorners.bubbleMode {
                        // Messages: no strip of colour and no trim handles — Play at the left, the bars, then "+ 0:10".
                        self.waveformBackgroundNodeImpl.isHidden = true
                        self.waveformHighlightLayer.isHidden = true
                        self.trimViewImpl.frame = trimFrame
                        self.playButtonNodeImpl.update(theme: interfaceState.theme, size: bubblesPlaySize, transition: transition)
                        transition.updateFrame(node: self.playButtonNodeImpl, frame: CGRect(origin: CGPoint(x: bubblesPlayX, y: floor((40.0 - bubblesPlaySize.height) / 2.0)), size: bubblesPlaySize))
                        self.bubblesRecordMoreButton.isHidden = false
                        self.bubblesRecordMoreButton.accessibilityLabel = interfaceState.strings.VoiceOver_Recording_RecordMore
                        transition.updateFrame(node: self.bubblesRecordMoreButton, frame: bubblesPillFrame)
                        // The bars fill the space inside the handles; what is trimmed off is clipped away.
                        let handleWidth: CGFloat = 16.0
                        self.bubblesWaveformRange = (trimFrame.minX + handleWidth + 2.0, trimFrame.maxX - handleWidth - 2.0)
                        let offset = handleWidth + 2.0
                        self.waveformNode.updateClipping(minX: leftHandleFrame.minX - offset, maxX: rightHandleFrame.maxX - offset, transition: transition)
                    } else {
                        self.bubblesRecordMoreButton.isHidden = true
                        self.bubblesWaveformRange = nil
                        let playButtonSize = CGSize(width: max(0.0, rightHandleFrame.minX - leftHandleFrame.maxX), height: waveformBackgroundFrame.height)
                        self.playButtonNodeImpl.update(theme: interfaceState.theme, size: playButtonSize, transition: transition)
                        transition.updateFrame(node: self.playButtonNodeImpl, frame: CGRect(origin: CGPoint(x: waveformBackgroundFrame.minX + leftHandleFrame.maxX, y: waveformBackgroundFrame.minY), size: playButtonSize))
                    }
                case let .video(video):
                    self.waveformButton.isHidden = true
                    self.waveformBackgroundNodeImpl.isHidden = true
                    self.waveformHighlightLayer.isHidden = true
                    self.waveformForegroundNode.isHidden = true
                    self.waveformScrubberNodeImpl.isHidden = true
                    self.playButtonNodeImpl.isHidden = true
                    
                    // Bubbles: "+ 0:10" at the strip's right, as over a voice message.
                    var scrubberFrame = CGRect(x: 3.0, y: 3.0, width: waveformBackgroundFrame.width, height: 44.0)
                    if interfaceState.bubbleCorners.bubbleMode {
                        let length = video.trimRange.map { $0.upperBound - $0.lowerBound } ?? Double(video.duration)
                        let pillFrame = self.updateBubblesRecordMore(width: width, length: length, canRecordMore: Double(video.duration) < 59.0, theme: interfaceState.theme)
                        self.bubblesRecordMoreButton.isHidden = false
                        self.bubblesRecordMoreButton.accessibilityLabel = interfaceState.strings.VoiceOver_Recording_RecordMore
                        transition.updateFrame(node: self.bubblesRecordMoreButton, frame: pillFrame)
                        scrubberFrame.origin.x = 16.0
                        scrubberFrame.size.width = max(60.0, pillFrame.minX - 10.0 - scrubberFrame.minX)
                    } else {
                        self.bubblesRecordMoreButton.isHidden = true
                    }
                    
                    let scrubberSize = self.scrubber.update(
                        transition: .immediate,
                        component: AnyComponent(
                            MediaScrubberComponent(
                                context: context,
                                style: .videoMessage,
                                theme: interfaceState.theme,
                                generationTimestamp: 0,
                                position: 0,
                                minDuration: 1.0,
                                maxDuration: 60.0,
                                isPlaying: false,
                                tracks: [
                                    MediaScrubberComponent.Track(
                                        id: 0,
                                        content: .video(frames: video.frames, framesUpdateTimestamp: video.framesUpdateTimestamp),
                                        duration: Double(video.duration),
                                        trimRange: video.trimRange,
                                        offset: nil,
                                        isMain: true
                                    )
                                ],
                                isCollage: false,
                                positionUpdated: { _, _ in },
                                trackTrimUpdated: { [weak self] _, start, end, updatedEnd, apply in
                                    if let self {
                                        self.interfaceInteraction?.updateRecordingTrimRange(start, end, updatedEnd, apply)
                                    }
                                },
                                trackOffsetUpdated: { _, _, _ in },
                                trackLongPressed: { _, _ in }
                            )
                        ),
                        environment: {},
                        forceUpdate: false,
                        containerSize: scrubberFrame.size
                    )

                    if let view = self.scrubber.view {
                        if view.superview == nil {
                            self.view.addSubview(view)
                        }
                        view.frame = CGRect(origin: scrubberFrame.origin, size: scrubberSize)
                    }
                }
            }
        }
                
        let panelHeight = 40.0
        
        transition.updateFrame(node: self.waveformButton, frame: waveformBackgroundFrame)
        
        var waveformScrubberFrame = CGRect(origin: CGPoint(x: 21.0, y: floor((40.0 - 13.0) / 2.0)), size: CGSize(width: width - 21.0 * 2.0, height: 13.0))
        if let range = self.bubblesWaveformRange {
            waveformScrubberFrame = CGRect(origin: CGPoint(x: range.minX, y: floor((40.0 - 16.0) / 2.0)), size: CGSize(width: max(0.0, range.maxX - range.minX), height: 16.0))
        }
        transition.updateFrame(node: self.waveformScrubberNodeImpl, frame: waveformScrubberFrame)
        transition.updateFrame(node: self.tintWaveformNode, frame: waveformScrubberFrame)
        
        return panelHeight
    }
    
    override public func canHandleTransition(from prevInputPanelNode: ChatInputPanelNode?) -> Bool {
        return false
    }
    
    @objc private func deletePressed() {
        self.tooltipController?.dismiss()
        
        self.mediaPlayer?.pause()
        self.interfaceInteraction?.deleteRecordedMedia()
    }
    
    private weak var tooltipController: TooltipScreen?
    
    /// Bubbles: the "+ 0:10" button's looks and its frame in the strip. At the length limit only the time is left of it.
    private func updateBubblesRecordMore(width: CGFloat, length: Double, canRecordMore: Bool, theme: PresentationTheme) -> CGRect {
        let seconds = max(0, Int(length.rounded()))
        let control = theme.chat.inputPanel.panelControlColor
        self.bubblesRecordMoreLabel.attributedText = NSAttributedString(string: (canRecordMore ? "+ " : "") + String(format: "%d:%02d", seconds / 60, seconds % 60), font: Font.with(size: 14.0, weight: .medium, traits: .monospacedNumbers), textColor: control)
        let labelSize = self.bubblesRecordMoreLabel.updateLayout(CGSize(width: 120.0, height: 30.0))
        let pillSize = CGSize(width: labelSize.width + 20.0, height: 28.0)
        self.bubblesRecordMoreBackground.frame = CGRect(origin: .zero, size: pillSize)
        self.bubblesRecordMoreBackground.backgroundColor = control.withMultipliedAlpha(0.12)
        self.bubblesRecordMoreBackground.cornerRadius = pillSize.height / 2.0
        self.bubblesRecordMoreLabel.frame = CGRect(origin: CGPoint(x: 10.0, y: floor((pillSize.height - labelSize.height) / 2.0)), size: labelSize)
        self.bubblesRecordMoreButton.isUserInteractionEnabled = canRecordMore
        return CGRect(origin: CGPoint(x: width - 11.0 - pillSize.width, y: floor((40.0 - pillSize.height) / 2.0)), size: pillSize)
    }
    
    @objc private func recordMorePressed() {
        self.tooltipController?.dismiss()
        
        self.interfaceInteraction?.resumeMediaRecording()
    }
    
    /*private func displayViewOnceTooltip(text: String, hasIcon: Bool) {
        guard let context = self.context, let parentController = self.interfaceInteraction?.chatController() else {
            return
        }
        
        let absoluteFrame = self.viewOnceButton.view.convert(self.viewOnceButton.bounds, to: parentController.view)
        let location = CGRect(origin: CGPoint(x: absoluteFrame.midX - 20.0, y: absoluteFrame.midY), size: CGSize())
        
        let tooltipController = TooltipScreen(
            account: context.account,
            sharedContext: context.sharedContext,
            text: .markdown(text: text),
            balancedTextLayout: true,
            constrainWidth: 240.0,
            style: .customBlur(UIColor(rgb: 0x18181a), 0.0),
            arrowStyle: .small,
            icon: hasIcon ? .animation(name: "anim_autoremove_on", delay: 0.1, tintColor: nil) : nil,
            location: .point(location, .right),
            displayDuration: .default,
            inset: 8.0,
            cornerRadius: 8.0,
            shouldDismissOnTouch: { _, _ in
                return .ignore
            }
        )
        self.tooltipController = tooltipController
        
        parentController.present(tooltipController, in: .current)
    }*/
    
    @objc private func waveformPressed() {
        guard let mediaPlayer = self.mediaPlayer else {
            return
        }
        if let recordedMediaPreview = self.presentationInterfaceState?.interfaceState.mediaDraftState, case let .audio(audio) = recordedMediaPreview, let trimRange = audio.trimRange {
            let _ = (mediaPlayer.status
            |> map(Optional.init)
            |> timeout(0.3, queue: Queue.mainQueue(), alternate: .single(nil))
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self] status in
                guard let self, let mediaPlayer = self.mediaPlayer else {
                    return
                }
                if let status {
                    if case .playing = status.status {
                        mediaPlayer.pause()
                    } else if status.timestamp <= trimRange.lowerBound {
                        mediaPlayer.seek(timestamp: trimRange.lowerBound, play: true)
                    } else {
                        mediaPlayer.play()
                    }
                } else {
                    mediaPlayer.seek(timestamp: trimRange.lowerBound, play: true)
                }
            })
        } else {
            mediaPlayer.togglePlayPause()
        }
    }
    
    override public func minimalHeight(interfaceState: ChatPresentationInterfaceState, metrics: LayoutMetrics) -> CGFloat {
        return defaultHeight(metrics: metrics)
    }
}

private enum PlayPauseIconNodeState: Equatable {
    case play
    case pause
}

private final class PlayPauseIconNode: ManagedAnimationNode {
    private let duration: Double = 0.35
    private var iconState: PlayPauseIconNodeState = .pause
    
    init() {
        super.init(size: CGSize(width: 21.0, height: 21.0))
        
        self.trackTo(item: ManagedAnimationItem(source: .local("anim_playpause"), frames: .range(startFrame: 41, endFrame: 41), duration: 0.01))
    }
    
    func enqueueState(_ state: PlayPauseIconNodeState, animated: Bool) {
        guard self.iconState != state else {
            return
        }
        
        let previousState = self.iconState
        self.iconState = state
        
        switch previousState {
            case .pause:
                switch state {
                    case .play:
                        if animated {
                            self.trackTo(item: ManagedAnimationItem(source: .local("anim_playpause"), frames: .range(startFrame: 41, endFrame: 83), duration: self.duration))
                        } else {
                            self.trackTo(item: ManagedAnimationItem(source: .local("anim_playpause"), frames: .range(startFrame: 0, endFrame: 0), duration: 0.01))
                        }
                    case .pause:
                        break
                }
            case .play:
                switch state {
                    case .pause:
                        if animated {
                            self.trackTo(item: ManagedAnimationItem(source: .local("anim_playpause"), frames: .range(startFrame: 0, endFrame: 41), duration: self.duration))
                        } else {
                            self.trackTo(item: ManagedAnimationItem(source: .local("anim_playpause"), frames: .range(startFrame: 41, endFrame: 41), duration: 0.01))
                        }
                    case .play:
                        break
                }
        }
    }
}


/// Bubbles: the recorded voice message waits in the outgoing bubble's blue, white on it, whatever the (monochrome)
/// accent is.
private func bubblesPreviewFill(_ theme: PresentationTheme) -> UIColor {
    return theme.chat.message.outgoing.bubble.withoutWallpaper.fill.last ?? UIColor(rgb: 0x058eff)
}

private func bubblesPreviewForeground(_ theme: PresentationTheme) -> UIColor {
    return theme.chat.message.outgoing.primaryTextColor
}
