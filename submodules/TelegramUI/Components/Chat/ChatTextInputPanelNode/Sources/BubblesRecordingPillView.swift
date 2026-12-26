import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import ChatPresentationInterfaceState
import ComponentFlow
import GlassBackgroundComponent

/// Bubbles: the Messages voice recorder. The field itself grows into a glass capsule, over the "+", with a red waveform
/// that glides in from the right, the time and a round stop button.
final class BubblesRecordingPillView: UIView {
    private let backgroundView = GlassBackgroundView()
    /// What is on the glass, cut to its shape. It outlives the glass while the field's own takes over.
    private let contentView = UIView()
    private let waveformView = WaveformView()
    private let timeLabel = UILabel()
    private let stopButton = HighlightTrackingButton()
    private let stopBackground = UIView()
    private let stopSquare = UIView()

    /// What is being recorded: a voice message or a round video.
    enum Source {
        case audio(ManagedAudioRecorder)
        case video(InstantVideoControllerRecordingStatus)

        fileprivate var object: AnyObject {
            switch self {
            case let .audio(recorder):
                return recorder
            case let .video(status):
                return status
            }
        }
    }

    var stop: (() -> Void)?

    private let levelDisposable = MetaDisposable()
    private let stateDisposable = MetaDisposable()
    private weak var sourceObject: AnyObject?

    static let tint = UIColor(rgb: 0xff5b52)
    private static let waveformInset: CGFloat = 23.0

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.addSubview(self.backgroundView)
        self.contentView.clipsToBounds = true
        self.backgroundView.contentView.addSubview(self.contentView)
        self.contentView.addSubview(self.waveformView)

        self.timeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 14.0, weight: .regular)
        self.timeLabel.text = "0:00"
        self.contentView.addSubview(self.timeLabel)

        self.stopBackground.backgroundColor = BubblesRecordingPillView.tint.withAlphaComponent(0.4)
        self.stopBackground.isUserInteractionEnabled = false
        self.stopSquare.backgroundColor = BubblesRecordingPillView.tint
        self.stopSquare.layer.cornerRadius = 1.5
        self.stopSquare.isUserInteractionEnabled = false
        self.stopButton.addSubview(self.stopBackground)
        self.stopButton.addSubview(self.stopSquare)
        self.stopButton.accessibilityLabel = "Stop"
        self.stopButton.addTarget(self, action: #selector(self.stopPressed), for: .touchUpInside)
        self.stopButton.highligthedChanged = { [weak self] highlighted in
            self?.stopButton.alpha = highlighted ? 0.6 : 1.0
        }
        self.contentView.addSubview(self.stopButton)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.levelDisposable.dispose()
        self.stateDisposable.dispose()
    }

    @objc private func stopPressed() {
        self.stop?()
    }

    private var glassParams: (isDark: Bool, tintColor: GlassBackgroundView.TintColor)?
    /// The capsule's shape in this view while it grows or shrinks; nil once it fills the view.
    private var shape: CGRect?

    /// `isLocked`: no finger is on the microphone, so the button takes touches.
    func update(source: Source, isLocked: Bool, isDark: Bool, tintColor: GlassBackgroundView.TintColor, textColor: UIColor) {
        self.stopButton.isUserInteractionEnabled = isLocked
        self.timeLabel.textColor = textColor
        self.glassParams = (isDark, tintColor)
        if source.object !== self.sourceObject {
            self.sourceObject = source.object
            self.waveformView.reset()
            switch source {
            case let .audio(recorder):
                self.observe(micLevel: recorder.micLevel, duration: recorder.recordingState
                |> mapToSignal { state -> Signal<Double, NoError> in
                    switch state {
                    case let .paused(value):
                        return .single(value)
                    case let .recording(value, _):
                        return .single(value)
                    case .stopped:
                        return .complete()
                    }
                })
            case let .video(status):
                self.observe(micLevel: status.micLevel, duration: status.duration)
            }
        }
        self.setNeedsLayout()
    }

    /// The recording is over and its draft is on the way: everything stays as it is.
    func freeze() {
        self.levelDisposable.set(nil)
        self.stateDisposable.set(nil)
        self.stopButton.isUserInteractionEnabled = false
        self.waveformView.isRunning = false
    }

    private func observe(micLevel: Signal<Float, NoError>, duration: Signal<Double, NoError>) {
        self.waveformView.isRunning = true
        self.levelDisposable.set((micLevel
        |> deliverOnMainQueue).startStrict(next: { [weak self] level in
            self?.waveformView.push(level: CGFloat(level))
        }))
        self.stateDisposable.set((duration
        |> deliverOnMainQueue).startStrict(next: { [weak self] duration in
            guard let self else {
                return
            }
            let seconds = Int(duration)
            let text = String(format: "%d:%02d", seconds / 60, seconds % 60)
            if self.timeLabel.text != text {
                self.timeLabel.text = text
                self.setNeedsLayout()
            }
        }))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if self.shape == nil {
            self.apply(shape: self.bounds, transition: .immediate)
        }
    }

    private func apply(shape: CGRect, transition: ComponentTransition) {
        transition.setFrame(view: self.backgroundView, frame: shape)
        if let glassParams = self.glassParams {
            self.backgroundView.update(size: shape.size, cornerRadius: min(shape.height, self.bounds.height) / 2.0, isDark: glassParams.isDark, tintColor: glassParams.tintColor, isInteractive: true, transition: transition)
        }
        transition.setFrame(view: self.contentView, frame: CGRect(origin: CGPoint(), size: shape.size))
        transition.setCornerRadius(layer: self.contentView.layer, cornerRadius: min(shape.height, self.bounds.height) / 2.0)

        // Sizes are those of the whole capsule all along; only the places follow its edges.
        let stopSize: CGFloat = 32.0
        let stopRight: CGFloat = min(16.0, max(4.0, (shape.height - stopSize) / 2.0))
        let stopCenter = CGPoint(x: shape.width - stopRight - stopSize / 2.0, y: shape.height / 2.0)
        transition.setBounds(view: self.stopButton, bounds: CGRect(x: 0.0, y: 0.0, width: stopSize, height: stopSize))
        transition.setPosition(view: self.stopButton, position: stopCenter)
        self.stopBackground.frame = CGRect(x: 0.0, y: 0.0, width: stopSize, height: stopSize)
        self.stopBackground.layer.cornerRadius = stopSize / 2.0
        let squareSize: CGFloat = 10.0
        self.stopSquare.frame = CGRect(x: (stopSize - squareSize) / 2.0, y: (stopSize - squareSize) / 2.0, width: squareSize, height: squareSize)

        let timeSize = self.timeLabel.sizeThatFits(CGSize(width: 100.0, height: 40.0))
        let timeBounds = CGRect(x: 0.0, y: 0.0, width: ceil(timeSize.width), height: ceil(timeSize.height))
        self.timeLabel.bounds = timeBounds
        transition.setPosition(view: self.timeLabel, position: CGPoint(x: stopCenter.x - stopSize / 2.0 - 13.0 - timeBounds.width / 2.0, y: shape.height / 2.0))

        let waveformRight = stopRight + stopSize + 13.0 + timeBounds.width + 13.0
        let waveformSize = CGSize(width: max(0.0, self.bounds.width - waveformRight - BubblesRecordingPillView.waveformInset), height: self.bounds.height)
        self.waveformView.bounds = CGRect(origin: CGPoint(), size: waveformSize)
        transition.setPosition(view: self.waveformView, position: CGPoint(x: shape.width - waveformRight - waveformSize.width / 2.0, y: shape.height / 2.0))
    }

    /// Grows out of the field at `fieldFrame` (in this view), whose placeholder and microphone fade as it does.
    func animateIn(from fieldFrame: CGRect, placeholder: (text: NSAttributedString, color: UIColor, origin: CGPoint)?, icon: (view: UIView, center: CGPoint)?) {
        self.shape = fieldFrame
        self.apply(shape: fieldFrame, transition: .immediate)

        for view in [self.waveformView, self.timeLabel, self.stopButton] {
            view.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.3)
        }
        self.stopButton.layer.animateSpring(from: 0.6 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.45)

        var ghosts: [UIView] = []
        if let placeholder {
            let label = UILabel()
            let text = NSMutableAttributedString(attributedString: placeholder.text)
            text.addAttribute(.foregroundColor, value: placeholder.color, range: NSRange(location: 0, length: text.length))
            label.attributedText = text
            label.frame = CGRect(origin: placeholder.origin, size: label.sizeThatFits(CGSize(width: fieldFrame.width, height: 100.0)))
            ghosts.append(label)
        }
        if let icon {
            icon.view.center = icon.center
            ghosts.append(icon.view)
        }
        for ghost in ghosts {
            self.contentView.addSubview(ghost)
            ghost.layer.animateAlpha(from: ghost.alpha, to: 0.0, duration: 0.25, removeOnCompletion: false, completion: { [weak ghost] _ in
                ghost?.removeFromSuperview()
            })
        }

        if let icon {
            // It turns into the stop button, so it goes along to where that ends up.
            let stopSize: CGFloat = 32.0
            ComponentTransition.spring(duration: 0.45).setPosition(view: icon.view, position: CGPoint(x: self.bounds.width - 16.0 - stopSize / 2.0, y: self.bounds.height / 2.0))
        }

        self.move(to: self.bounds, completion: { [weak self] in
            self?.shape = nil
            self?.setNeedsLayout()
        })
    }

    private func move(to shape: CGRect, completion: @escaping () -> Void) {
        self.shape = shape
        self.apply(shape: shape, transition: .spring(duration: 0.45))
        Queue.mainQueue().after(0.5, completion)
    }

    /// Back into the field at `fieldFrame`: the recording was sent or thrown away.
    func animateOut(to fieldFrame: CGRect, completion: @escaping () -> Void) {
        self.freeze()
        for view in [self.waveformView, self.timeLabel, self.stopButton] {
            view.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
        }
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.25, delay: 0.08, removeOnCompletion: false)
        self.move(to: fieldFrame, completion: completion)
    }

    /// The recording waits in the field, whose glass is where this view's was: only what is on it goes over. The bars draw
    /// together to where the draft has its own (`waveformFrame`, in this view).
    func animateIntoDraft(waveformFrame: CGRect, completion: @escaping () -> Void) {
        self.freeze()
        self.apply(shape: self.bounds, transition: .immediate)
        self.shape = self.bounds
        self.contentView.frame = self.bounds
        self.addSubview(self.contentView)
        self.backgroundView.removeFromSuperview()
        self.isUserInteractionEnabled = false

        let transition: ComponentTransition = .spring(duration: 0.4)
        transition.setPosition(view: self.waveformView, position: CGPoint(x: waveformFrame.midX, y: waveformFrame.midY))
        transition.setTransform(view: self.waveformView, transform: CATransform3DMakeScale(waveformFrame.width / max(1.0, self.waveformView.bounds.width), 0.6, 1.0))
        self.waveformView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.25, removeOnCompletion: false)
        self.timeLabel.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
        self.stopButton.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.2, removeOnCompletion: false)
        self.stopButton.layer.animateScale(from: 1.0, to: 0.7, duration: 0.25, removeOnCompletion: false)
        Queue.mainQueue().after(0.4, completion)
    }
}

/// Bars gliding in from the right at a steady pace, as in Messages: 2 points wide, 4 apart, 12 a second. Quiet is dots.
private final class WaveformView: UIView {
    private let barsView = BarsView()
    private var pending: CGFloat = 0.0
    private var lastBarTime: Double = 0.0
    private var link: SharedDisplayLinkDriver.Link?

    private static let interval = 1.0 / 12.0

    var isRunning: Bool = false {
        didSet {
            guard self.isRunning != oldValue else {
                return
            }
            if self.isRunning {
                self.lastBarTime = CACurrentMediaTime()
                self.link = SharedDisplayLinkDriver.shared.add(framesPerSecond: .max, { [weak self] _ in
                    self?.tick()
                })
            } else {
                self.link = nil
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.clipsToBounds = true
        self.isUserInteractionEnabled = false
        self.addSubview(self.barsView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // One more bar waits past the right edge.
        self.barsView.bounds = CGRect(x: 0.0, y: 0.0, width: self.bounds.width + BarsView.step, height: self.bounds.height)
        self.barsView.center = CGPoint(x: (self.bounds.width + BarsView.step) / 2.0, y: self.bounds.height / 2.0)
    }

    func reset() {
        self.barsView.levels = []
        self.pending = 0.0
        self.barsView.setNeedsDisplay()
    }

    func push(level: CGFloat) {
        self.pending = max(self.pending, max(0.0, min(1.0, level)))
    }

    private func tick() {
        let now = CACurrentMediaTime()
        if now - self.lastBarTime >= WaveformView.interval {
            // After a stall the pace goes on from now, without catching up.
            self.lastBarTime = now - self.lastBarTime > WaveformView.interval * 3.0 ? now : self.lastBarTime + WaveformView.interval
            self.barsView.append(self.pending)
            self.pending = 0.0
        }
        let progress = min(1.0, max(0.0, (now - self.lastBarTime) / WaveformView.interval))
        self.barsView.transform = CGAffineTransform(translationX: -CGFloat(progress) * BarsView.step, y: 0.0)
    }
}

private final class BarsView: UIView {
    static let barWidth: CGFloat = 2.0
    static let step: CGFloat = 4.0

    var levels: [CGFloat] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isOpaque = false
        self.backgroundColor = .clear
        self.contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func append(_ level: CGFloat) {
        self.levels.append(level)
        let capacity = Int(ceil(self.bounds.width / BarsView.step)) + 1
        if self.levels.count > capacity * 2 {
            self.levels.removeFirst(self.levels.count - capacity)
        }
        self.setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        let size = self.bounds.size
        let capacity = Int(ceil(size.width / BarsView.step))
        guard capacity > 0 else {
            return
        }
        let minHeight = BarsView.barWidth
        let maxHeight = size.height * 0.52
        // Before the first samples, the rest of the line is dots.
        let recent = Array(self.levels.suffix(capacity))
        let padding = capacity - recent.count
        context.setFillColor(BubblesRecordingPillView.tint.cgColor)
        for i in 0 ..< capacity {
            let level: CGFloat = i < padding ? 0.0 : recent[i - padding]
            let height = max(minHeight, min(maxHeight, minHeight + pow(level, 0.7) * (maxHeight - minHeight) * 1.2))
            let x = size.width - CGFloat(capacity - i) * BarsView.step + (BarsView.step - BarsView.barWidth)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: x, y: (size.height - height) / 2.0, width: BarsView.barWidth, height: height), cornerRadius: BarsView.barWidth / 2.0).cgPath)
        }
        context.fillPath()
    }
}
