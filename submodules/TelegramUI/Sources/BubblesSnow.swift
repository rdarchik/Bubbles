import Foundation
import UIKit
import CoreMotion
import Display
import ChatMessageItemView
import TelegramUIPreferences
import TelegramPresentationData

/// Bubbles: snow falling in a chat in winter (`BubblesWinter`), settling in drifts on the messages and the input field.
///
/// The flakes fall between the wallpaper and the history, so they go behind the bubbles and never cover text. The drifts
/// do not count flakes: each grows with the time its message has been on screen, up to a limit set by the room above it.
/// A drift is a subview of the surface it lies on, so it scrolls, swipes and lifts with the bubble by itself.
///
/// The snow answers to the hand: a finger over a drift brushes it off, a fast scroll shakes half of it down, shaking the
/// phone drops all of it, and tilting the phone slants the snowfall. What fell off settles again.
final class BubblesSnow {
    private final class Drift {
        weak var row: ChatMessageItemView?
        let messageId: AnyHashable
        let view: BubblesSnowDriftView

        init(row: ChatMessageItemView, messageId: AnyHashable, view: BubblesSnowDriftView) {
            self.row = row
            self.messageId = messageId
            self.view = view
        }
    }

    let flakesView = BubblesSnowFlakesView()

    private let rows: () -> [ChatMessageItemView]
    private let inputField: () -> UIView?
    private let isOnLightBackground: () -> Bool

    private var isVisible = false
    private var isRunning = false
    private var timer: Foundation.Timer?
    private var observers: [NSObjectProtocol] = []

    private var drifts: [ObjectIdentifier: Drift] = [:]
    /// Seconds of snowfall each message has had, kept while the chat is open.
    private var snowfall: [AnyHashable: Double] = [:]
    private var inputDrift: BubblesSnowDriftView?
    private var inputSnowfall: Double = 0.0

    private let motionManager = CMMotionManager()
    private var tilt: CGFloat = 0.0
    private var lastShakeTime: CFTimeInterval = 0.0
    /// The drift whose movement tells how fast the history scrolls.
    private var scrollProbe: (view: BubblesSnowDriftView, y: CGFloat, time: CFTimeInterval)?
    private var lastScrollShedTime: CFTimeInterval = 0.0
    private lazy var feedback = UIImpactFeedbackGenerator(style: .soft)

    private static let interval: Double = 1.0
    private static let maxDepth: CGFloat = 15.0

    init(rows: @escaping () -> [ChatMessageItemView], inputField: @escaping () -> UIView?, isOnLightBackground: @escaping () -> Bool) {
        self.rows = rows
        self.inputField = inputField
        self.isOnLightBackground = isOnLightBackground

        let names: [Notification.Name] = [
            BubblesTabSettings.didChangeNotification,
            .NSProcessInfoPowerStateDidChange,
            UIAccessibility.reduceMotionStatusDidChangeNotification,
            UIApplication.didBecomeActiveNotification
        ]
        for name in names {
            self.observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: { [weak self] _ in
                self?.update()
            }))
        }
    }

    deinit {
        self.timer?.invalidate()
        self.motionManager.stopAccelerometerUpdates()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func setIsVisible(_ isVisible: Bool) {
        self.isVisible = isVisible
        self.update()
    }

    private func update() {
        let isEnabled = BubblesWinter.showsSnow && !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled
        if !isEnabled {
            self.pause()
            self.flakesView.setIsSnowing(false, onLight: false)
            for (_, drift) in self.drifts {
                drift.view.removeFromSuperview()
            }
            self.drifts.removeAll()
            self.snowfall.removeAll()
            self.inputDrift?.removeFromSuperview()
            self.inputDrift = nil
            self.inputSnowfall = 0.0
            return
        }
        guard self.isVisible else {
            // Covered or left: what has settled stays, nothing more falls on it.
            self.pause()
            return
        }
        self.flakesView.setIsSnowing(true, onLight: self.isOnLightBackground())
        if !self.isRunning {
            self.isRunning = true
            let timer = Foundation.Timer(timeInterval: BubblesSnow.interval, repeats: true, block: { [weak self] _ in
                self?.settle(elapsed: BubblesSnow.interval)
            })
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            self.settle(elapsed: 0.0)
            self.startMotion()
        }
    }

    private func pause() {
        self.isRunning = false
        self.timer?.invalidate()
        self.timer = nil
        self.scrollProbe = nil
        self.motionManager.stopAccelerometerUpdates()
    }

    private func startMotion() {
        guard self.motionManager.isAccelerometerAvailable, !self.motionManager.isAccelerometerActive else {
            return
        }
        self.motionManager.accelerometerUpdateInterval = 1.0 / 20.0
        self.motionManager.startAccelerometerUpdates(to: .main, withHandler: { [weak self] data, _ in
            guard let self, self.isRunning, let acceleration = data?.acceleration else {
                return
            }
            let force = sqrt(acceleration.x * acceleration.x + acceleration.y * acceleration.y + acceleration.z * acceleration.z)
            if force > 2.3 {
                let time = CACurrentMediaTime()
                if time - self.lastShakeTime > 1.0 {
                    self.lastShakeTime = time
                    self.shedAll(keeping: 0.0)
                }
                return
            }
            // Gravity along the screen's horizontal axis, whichever way the interface is turned.
            let sideways: Double
            switch self.flakesView.window?.windowScene?.interfaceOrientation ?? .portrait {
            case .landscapeRight:
                sideways = -acceleration.y
            case .landscapeLeft:
                sideways = acceleration.y
            case .portraitUpsideDown:
                sideways = -acceleration.x
            default:
                sideways = acceleration.x
            }
            self.tilt += (CGFloat(max(-1.0, min(1.0, sideways))) - self.tilt) * 0.15
            self.flakesView.setTilt(self.tilt)
        })
    }

    /// A finger is at `point` of `view`: the drift under it is brushed off.
    func touched(at point: CGPoint, in view: UIView) {
        guard self.isRunning else {
            return
        }
        for (_, drift) in self.drifts where drift.view.isTouched(at: view.convert(point, to: drift.view)) {
            self.snowfall[drift.messageId] = 0.0
            drift.view.shed(keeping: 0.0)
            self.feedback.impactOccurred()
        }
        if let inputDrift = self.inputDrift, inputDrift.window != nil, inputDrift.isTouched(at: view.convert(point, to: inputDrift)) {
            self.inputSnowfall = 0.0
            inputDrift.shed(keeping: 0.0)
            self.feedback.impactOccurred()
        }
    }

    /// Everything on screen falls off, except the `keeping` part of it.
    private func shedAll(keeping: CGFloat) {
        for (_, drift) in self.drifts {
            self.snowfall[drift.messageId] = (self.snowfall[drift.messageId] ?? 0.0) * Double(keeping)
            drift.view.shed(keeping: keeping)
        }
        if keeping == 0.0 {
            self.inputSnowfall = 0.0
            self.inputDrift?.shed(keeping: 0.0)
        }
        self.feedback.impactOccurred()
    }

    private func shedOnFastScroll() {
        let time = CACurrentMediaTime()
        if let probe = self.scrollProbe, probe.view.window != nil {
            let elapsed = time - probe.time
            if elapsed < 0.012 {
                return
            }
            let y = probe.view.convert(CGPoint(), to: nil).y
            self.scrollProbe = (probe.view, y, time)
            // A pause between two moves, or a jump to another place, is not a speed.
            let distance = abs(y - probe.y)
            if elapsed < 0.1, distance < 400.0, distance / CGFloat(elapsed) > 2200.0, time - self.lastScrollShedTime > 0.5 {
                self.lastScrollShedTime = time
                self.shedAll(keeping: 0.5)
            }
        } else if let view = self.drifts.values.first(where: { $0.view.window != nil })?.view {
            self.scrollProbe = (view, view.convert(CGPoint(), to: nil).y, time)
        } else {
            self.scrollProbe = nil
        }
    }

    /// The history moved: rows that came on screen, or were reused for another message, get their own drift at once.
    func contentMoved() {
        guard self.isRunning else {
            return
        }
        self.shedOnFastScroll()
        // The keyboard moves the history and widens the field.
        if let field = self.inputField(), let inputDrift = self.inputDrift, inputDrift.superview === field, inputDrift.frame.size != field.bounds.size {
            self.settle(elapsed: 0.0)
            return
        }
        for row in self.rows() {
            guard let messageId = row.item?.message.id else {
                continue
            }
            if let drift = self.drifts[ObjectIdentifier(row)], drift.row === row, drift.messageId == AnyHashable(messageId) {
                continue
            }
            self.settle(elapsed: 0.0)
            return
        }
    }

    private func settle(elapsed: Double) {
        let onLight = self.isOnLightBackground()
        self.flakesView.setIsSnowing(true, onLight: onLight)

        var surfaces: [(row: ChatMessageItemView, id: AnyHashable, host: UIView, frame: CGRect, screen: CGRect, room: CGFloat)] = []
        for row in self.rows() {
            guard let messageId = row.item?.message.id, let surface = row.bubblesSnowSurface(), surface.view.window != nil else {
                continue
            }
            surfaces.append((row, AnyHashable(messageId), surface.view, surface.frame, surface.view.convert(surface.frame, to: nil), surface.room))
        }

        var updated: [ObjectIdentifier: Drift] = [:]
        for surface in surfaces {
            // Snow piles only as high as the room up to the bubble right above allows.
            var room = surface.room
            for other in surfaces where other.row !== surface.row && other.screen.midY < surface.screen.midY {
                if min(other.screen.maxX, surface.screen.maxX) - max(other.screen.minX, surface.screen.minX) > 24.0 {
                    room = min(room, surface.screen.minY - other.screen.maxY)
                }
            }
            let limit = max(2.5, min(BubblesSnow.maxDepth, room - 1.0))

            let snowfall = (self.snowfall[surface.id] ?? 0.0) + elapsed
            self.snowfall[surface.id] = snowfall

            let key = ObjectIdentifier(surface.row)
            let drift: Drift
            let isNew: Bool
            if let current = self.drifts[key], current.row === surface.row, current.messageId == surface.id {
                drift = current
                isNew = false
            } else {
                self.drifts[key]?.view.removeFromSuperview()
                drift = Drift(row: surface.row, messageId: surface.id, view: BubblesSnowDriftView(seed: UInt64(bitPattern: Int64(surface.id.hashValue))))
                isNew = true
            }
            if drift.view.superview !== surface.host {
                surface.host.addSubview(drift.view)
            }
            drift.view.update(frame: surface.frame, cornerRadius: PresentationChatBubbleCorners.bubblesTallRadius, depth: BubblesSnow.depth(snowfall: snowfall, limit: limit), onLight: onLight, duration: isNew || elapsed == 0.0 ? 0.0 : elapsed)
            updated[key] = drift
        }
        for (key, drift) in self.drifts where updated[key] == nil {
            drift.view.removeFromSuperview()
        }
        self.drifts = updated

        if let field = self.inputField() {
            self.inputSnowfall += elapsed
            let view: BubblesSnowDriftView
            if let current = self.inputDrift {
                view = current
            } else {
                view = BubblesSnowDriftView(seed: 7)
                self.inputDrift = view
            }
            if view.superview !== field {
                field.addSubview(view)
            }
            view.update(frame: field.bounds, cornerRadius: min(20.0, field.bounds.height * 0.5), depth: BubblesSnow.depth(snowfall: self.inputSnowfall, limit: 12.0), onLight: onLight, duration: elapsed)
        } else {
            self.inputDrift?.removeFromSuperview()
        }
    }

    /// Quick at first, then slower and slower: visible in a few seconds, full in about a minute and a half.
    private static func depth(snowfall: Double, limit: CGFloat) -> CGFloat {
        return limit * CGFloat(1.0 - exp(-snowfall / 25.0))
    }
}

/// The falling flakes: three sizes, the larger ones faster, as if nearer.
final class BubblesSnowFlakesView: UIView {
    private var emitter: CAEmitterLayer?
    private var onLight = false
    private var slant: CGFloat = 0.0
    private static let maxSlant: CGFloat = 0.4

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = false
        self.clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setIsSnowing(_ isSnowing: Bool, onLight: Bool) {
        if !isSnowing {
            self.emitter?.removeFromSuperlayer()
            self.emitter = nil
            return
        }
        if self.emitter != nil && self.onLight == onLight {
            return
        }
        self.onLight = onLight
        self.emitter?.removeFromSuperlayer()

        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        // White does not show on a light background: there the flakes are a pale blue.
        let color = onLight ? UIColor(red: 0.62, green: 0.76, blue: 0.9, alpha: 1.0) : UIColor.white
        let kinds: [(radius: CGFloat, speed: CGFloat, rate: Float, alpha: CGFloat)] = [
            (1.5, 34.0, 5.6, 0.6),
            (2.4, 48.0, 4.2, 0.8),
            (3.6, 64.0, 2.0, 0.95)
        ]
        emitter.emitterCells = kinds.map { kind in
            let cell = CAEmitterCell()
            cell.contents = BubblesSnowFlakesView.flakeImage(radius: kind.radius)
            cell.contentsScale = UIScreen.main.scale
            cell.color = color.withAlphaComponent(kind.alpha).cgColor
            cell.birthRate = kind.rate
            cell.lifetime = Float(1400.0 / kind.speed)
            cell.velocity = kind.speed
            cell.velocityRange = kind.speed * 0.3
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 9.0
            cell.scaleRange = 0.25
            return cell
        }
        self.emitter = emitter
        self.layer.addSublayer(emitter)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let emitter = self.emitter else {
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Not the frame: the emitter is slanted by its transform. The line is wide enough to cover both corners then.
        emitter.bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
        emitter.position = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        emitter.emitterPosition = CGPoint(x: self.bounds.midX, y: -10.0)
        emitter.emitterSize = CGSize(width: self.bounds.width + self.bounds.height * BubblesSnowFlakesView.maxSlant, height: 1.0)
        emitter.setAffineTransform(CGAffineTransform(a: 1.0, b: 0.0, c: self.slant, d: 1.0, tx: 0.0, ty: 0.0))
        CATransaction.commit()
    }

    /// The phone is tilted sideways, -1...1: the snow falls that way.
    func setTilt(_ tilt: CGFloat) {
        let slant = max(-1.0, min(1.0, tilt * 1.4)) * BubblesSnowFlakesView.maxSlant
        if abs(slant - self.slant) < 0.004 {
            return
        }
        self.slant = slant
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.12)
        self.emitter?.setAffineTransform(CGAffineTransform(a: 1.0, b: 0.0, c: slant, d: 1.0, tx: 0.0, ty: 0.0))
        CATransaction.commit()
    }

    /// A soft-edged dot.
    fileprivate static func flakeImage(radius: CGFloat) -> CGImage? {
        let side = ceil(radius * 2.0 + 2.0)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let colors = [UIColor.white.cgColor, UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) else {
                return
            }
            let center = CGPoint(x: side * 0.5, y: side * 0.5)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0.0, endCenter: center, endRadius: side * 0.5, options: [])
        }.cgImage
    }
}

/// A drift along the top edge of a rounded surface: it follows the corners, is uneven on top and hangs over the edge a bit.
final class BubblesSnowDriftView: UIView {
    private let shadeLayer = CAShapeLayer()
    private let snowLayer = CAShapeLayer()
    private let phases: [CGFloat]
    private var current: (size: CGSize, cornerRadius: CGFloat, depth: CGFloat)?

    init(seed: UInt64) {
        var state = seed
        self.phases = (0 ..< 4).map { _ in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) % 6283) / 1000.0
        }
        super.init(frame: CGRect())
        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = false
        self.layer.addSublayer(self.shadeLayer)
        self.layer.addSublayer(self.snowLayer)
        self.snowLayer.fillColor = UIColor.white.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(frame: CGRect, cornerRadius: CGFloat, depth: CGFloat, onLight: Bool, duration: Double) {
        guard frame.width > 30.0, frame.height > 10.0, frame.minX.isFinite, frame.minY.isFinite else {
            self.isHidden = true
            return
        }
        self.isHidden = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.frame = frame
        // The shade under the snow keeps it apart from a light bubble or background.
        self.shadeLayer.fillColor = UIColor(red: 0.45, green: 0.62, blue: 0.8, alpha: onLight ? 0.75 : 0.5).cgColor
        CATransaction.commit()

        let radius = min(cornerRadius, frame.height * 0.5)
        if let current = self.current, current.size == frame.size, current.cornerRadius == radius, abs(current.depth - depth) < 0.02 {
            return
        }
        let resized = self.current.map { $0.size != frame.size || $0.cornerRadius != radius } ?? true
        self.current = (frame.size, radius, depth)
        self.setPaths(width: frame.width, radius: radius, depth: depth, duration: resized ? 0.0 : duration)
    }

    private func setPaths(width: CGFloat, radius: CGFloat, depth: CGFloat, duration: Double) {
        for (layer, outset) in [(self.shadeLayer, CGFloat(1.0)), (self.snowLayer, CGFloat(0.0))] {
            let path = self.path(width: width, radius: radius, depth: depth, outset: outset)
            // The same width gives the same number of points, so the old outline grows into the new one.
            if duration > 0.0, let previous = layer.path {
                let animation = CABasicAnimation(keyPath: "path")
                animation.fromValue = layer.presentation()?.path ?? previous
                animation.toValue = path
                animation.duration = duration
                layer.add(animation, forKey: "path")
            } else {
                layer.removeAnimation(forKey: "path")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.path = path
            CATransaction.commit()
        }
    }

    /// Whether a finger at `point` is on the snow; a thin dusting is left alone.
    func isTouched(at point: CGPoint) -> Bool {
        guard !self.isHidden, let current = self.current, current.depth > 1.5 else {
            return false
        }
        return CGRect(x: 0.0, y: -current.depth - 8.0, width: current.size.width, height: current.depth + 14.0).contains(point)
    }

    /// Snow falls off in crumbs; the `keeping` part of it stays.
    func shed(keeping: CGFloat) {
        guard !self.isHidden, let current = self.current, current.depth > 1.0 else {
            return
        }
        self.setPaths(width: current.size.width, radius: current.cornerRadius, depth: current.depth * keeping, duration: 0.22)
        self.current = (current.size, current.cornerRadius, current.depth * keeping)

        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterPosition = CGPoint(x: current.size.width * 0.5, y: -current.depth * 0.5)
        emitter.emitterSize = CGSize(width: max(10.0, current.size.width - 20.0), height: 1.0)
        // A new emitter otherwise starts as if it had been running all along.
        emitter.beginTime = CACurrentMediaTime()
        let cell = CAEmitterCell()
        cell.contents = BubblesSnowFlakesView.flakeImage(radius: 2.6)
        cell.contentsScale = UIScreen.main.scale
        cell.birthRate = Float(current.size.width * (1.0 - keeping) * 2.5)
        cell.lifetime = 0.9
        cell.lifetimeRange = 0.3
        cell.velocity = 45.0
        cell.velocityRange = 40.0
        cell.emissionLongitude = -.pi * 0.5
        cell.emissionRange = .pi * 0.8
        cell.yAcceleration = 420.0
        cell.scaleRange = 0.5
        cell.alphaSpeed = -1.0
        emitter.emitterCells = [cell]
        self.layer.addSublayer(emitter)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: {
            emitter.birthRate = 0.0
        })
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: {
            emitter.removeFromSuperlayer()
        })
    }

    private func path(width: CGFloat, radius: CGFloat, depth: CGFloat, outset: CGFloat) -> CGPath {
        // Snow starts a little way up each corner, where it is no longer too steep to hold.
        let inset = radius * 0.28
        let count = max(10, Int(width / 6.0))
        var top: [CGPoint] = []
        var bottom: [CGPoint] = []
        for i in 0 ... count {
            let t = CGFloat(i) / CGFloat(count)
            let x = inset + (width - inset * 2.0) * t
            let fromEdge = min(x, width - x)
            var surface: CGFloat = 0.0
            if fromEdge < radius {
                let dx = radius - fromEdge
                surface = radius - sqrt(max(0.0, radius * radius - dx * dx))
            }
            // Thin at the ends, full within 26 points of them.
            let edge = min(1.0, min(x - inset, width - inset - x) / 26.0)
            let envelope = sin(max(0.0, edge) * .pi * 0.5)
            let lumps = 0.66 + 0.24 * sin(x * 0.045 + self.phases[0]) + 0.1 * sin(x * 0.11 + self.phases[1])
            let drip = 0.5 + 0.35 * sin(x * 0.16 + self.phases[2]) + 0.15 * sin(x * 0.31 + self.phases[3])
            top.append(CGPoint(x: x, y: surface - depth * envelope * lumps))
            bottom.append(CGPoint(x: x, y: surface + envelope * (min(1.0, depth / 5.0) * (0.6 + 3.0 * drip) + outset)))
        }
        let path = CGMutablePath()
        path.move(to: top[0])
        BubblesSnowDriftView.addSmoothLine(top, to: path)
        let back = Array(bottom.reversed())
        path.addLine(to: back[0])
        BubblesSnowDriftView.addSmoothLine(back, to: path)
        path.closeSubpath()
        return path
    }

    private static func addSmoothLine(_ points: [CGPoint], to path: CGMutablePath) {
        for i in 1 ..< points.count - 1 {
            let next = points[i + 1]
            path.addQuadCurve(to: CGPoint(x: (points[i].x + next.x) * 0.5, y: (points[i].y + next.y) * 0.5), control: points[i])
        }
        path.addLine(to: points[points.count - 1])
    }
}

/// Watches the fingers over the chat without ever recognizing anything, so every other gesture works as before.
final class BubblesSnowTouchRecognizer: UIGestureRecognizer {
    private let touched: (CGPoint, UIView) -> Void

    init(touched: @escaping (CGPoint, UIView) -> Void) {
        self.touched = touched
        super.init(target: nil, action: nil)
        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
    }

    private func report(_ touches: Set<UITouch>) {
        guard let view = self.view else {
            return
        }
        for touch in touches {
            self.touched(touch.location(in: view), view)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        self.report(touches)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        self.report(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        self.state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        self.state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        return false
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        return false
    }
}
