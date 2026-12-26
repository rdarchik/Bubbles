import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import ChatPresentationInterfaceState
import ComponentFlow
import GlassBackgroundComponent

/// Bubbles: the Messages voice recorder — a glass pill that takes the composer's place with a red waveform scrolling in from the right
/// (dots for quiet, bars as loud as the mic), the red time and a round stop button.
final class BubblesRecordingPillView: UIView {
    private let backgroundView = GlassBackgroundView()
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
    private var showsStop = true

    private let levelDisposable = MetaDisposable()
    private let stateDisposable = MetaDisposable()
    private weak var sourceObject: AnyObject?

    static let tint = UIColor(rgb: 0xeb5545)

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.addSubview(self.backgroundView)
        let content = self.backgroundView.contentView
        content.addSubview(self.waveformView)

        self.timeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 17.0, weight: .regular)
        self.timeLabel.textColor = BubblesRecordingPillView.tint
        self.timeLabel.text = "0:00"
        content.addSubview(self.timeLabel)

        self.stopBackground.backgroundColor = BubblesRecordingPillView.tint.withAlphaComponent(0.25)
        self.stopBackground.isUserInteractionEnabled = false
        self.stopSquare.backgroundColor = BubblesRecordingPillView.tint
        self.stopSquare.layer.cornerRadius = 3.0
        self.stopSquare.isUserInteractionEnabled = false
        self.stopButton.addSubview(self.stopBackground)
        self.stopButton.addSubview(self.stopSquare)
        self.stopButton.accessibilityLabel = "Stop"
        self.stopButton.addTarget(self, action: #selector(self.stopPressed), for: .touchUpInside)
        self.stopButton.highligthedChanged = { [weak self] highlighted in
            self?.stopButton.alpha = highlighted ? 0.6 : 1.0
        }
        content.addSubview(self.stopButton)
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

    func update(source: Source?, showsStop: Bool, isDark: Bool, tintColor: GlassBackgroundView.TintColor) {
        if self.showsStop != showsStop {
            self.showsStop = showsStop
            UIView.animate(withDuration: 0.2, animations: {
                self.stopButton.alpha = showsStop ? 1.0 : 0.0
            })
            self.stopButton.isUserInteractionEnabled = showsStop
        }
        self.glassParams = (isDark, tintColor)
        if source?.object !== self.sourceObject {
            self.sourceObject = source?.object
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
            case nil:
                self.levelDisposable.set(nil)
                self.stateDisposable.set(nil)
            }
        }
        self.setNeedsLayout()
    }

    private func observe(micLevel: Signal<Float, NoError>, duration: Signal<Double, NoError>) {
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
        let size = self.bounds.size
        self.backgroundView.frame = CGRect(origin: .zero, size: size)
        if let glassParams = self.glassParams {
            self.backgroundView.update(size: size, cornerRadius: size.height / 2.0, isDark: glassParams.isDark, tintColor: glassParams.tintColor, isInteractive: true, transition: .immediate)
        }

        let stopSize = min(36.0, size.height - 6.0)
        let stopFrame = CGRect(x: size.width - stopSize - (size.height - stopSize) / 2.0, y: (size.height - stopSize) / 2.0, width: stopSize, height: stopSize)
        self.stopButton.frame = stopFrame
        self.stopBackground.frame = CGRect(origin: .zero, size: stopFrame.size)
        self.stopBackground.layer.cornerRadius = stopSize / 2.0
        let squareSize: CGFloat = floor(stopSize * 0.36)
        self.stopSquare.frame = CGRect(x: (stopSize - squareSize) / 2.0, y: (stopSize - squareSize) / 2.0, width: squareSize, height: squareSize)

        let timeSize = self.timeLabel.sizeThatFits(CGSize(width: 100.0, height: size.height))
        let timeFrame = CGRect(x: stopFrame.minX - 12.0 - ceil(timeSize.width), y: floor((size.height - timeSize.height) / 2.0), width: ceil(timeSize.width), height: ceil(timeSize.height))
        self.timeLabel.frame = timeFrame

        let waveLeft: CGFloat = 24.0
        self.waveformView.frame = CGRect(x: waveLeft, y: 0.0, width: max(0.0, timeFrame.minX - 12.0 - waveLeft), height: size.height)
    }

    func animateIn() {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
        self.backgroundView.layer.animateSpring(from: 0.85 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale.x", duration: 0.4)
        self.stopButton.layer.animateSpring(from: 0.3 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.45)
    }

    func animateOut(completion: @escaping () -> Void) {
        self.layer.animateAlpha(from: self.alpha, to: 0.0, duration: 0.18, removeOnCompletion: false, completion: { _ in
            completion()
        })
    }
}

/// Bars drawn right-aligned, newest at the right; quiet samples are dots.
private final class WaveformView: UIView {
    private var levels: [CGFloat] = []
    private var smoothed: CGFloat = 0.0
    private var lastPush: Double = 0.0

    private let barWidth: CGFloat = 3.0
    private let barSpacing: CGFloat = 3.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isOpaque = false
        self.backgroundColor = .clear
        self.contentMode = .redraw
        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reset() {
        self.levels = []
        self.smoothed = 0.0
        self.setNeedsDisplay()
    }

    func push(level: CGFloat) {
        // micLevel arrives faster than the bars move: keep the loudest of a ~70ms window as one bar.
        let now = CACurrentMediaTime()
        let value = max(0.0, min(1.0, level))
        self.smoothed = max(self.smoothed, value)
        if now - self.lastPush < 0.07 {
            return
        }
        self.lastPush = now
        self.levels.append(self.smoothed)
        self.smoothed = 0.0
        let capacity = Int(ceil(self.bounds.width / (self.barWidth + self.barSpacing))) + 1
        if self.levels.count > max(capacity, 1) * 2 {
            self.levels.removeFirst(self.levels.count - max(capacity, 1))
        }
        self.setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        let size = self.bounds.size
        let step = self.barWidth + self.barSpacing
        let capacity = Int(floor((size.width + self.barSpacing) / step))
        guard capacity > 0 else {
            return
        }
        let maxHeight = size.height * 0.4
        let minHeight: CGFloat = self.barWidth
        let recent = Array(self.levels.suffix(capacity))
        // Before the first samples, the rest of the line is dots, as in Messages.
        let padding = capacity - recent.count
        context.setFillColor(BubblesRecordingPillView.tint.cgColor)
        for i in 0 ..< capacity {
            let level: CGFloat = i < padding ? 0.0 : recent[i - padding]
            let height = max(minHeight, min(maxHeight, minHeight + pow(level, 0.7) * (maxHeight - minHeight) * 1.3))
            let x = size.width - CGFloat(capacity - i) * step + self.barSpacing
            let barRect = CGRect(x: x, y: (size.height - height) / 2.0, width: self.barWidth, height: height)
            let alpha: CGFloat = i < padding ? 0.55 : 1.0
            context.setFillColor(BubblesRecordingPillView.tint.withAlphaComponent(alpha).cgColor)
            context.addPath(UIBezierPath(roundedRect: barRect, cornerRadius: self.barWidth / 2.0).cgPath)
            context.fillPath()
        }
    }
}
