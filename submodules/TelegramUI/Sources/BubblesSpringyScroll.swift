import Foundation
import UIKit
import AsyncDisplayKit
import Display
import ChatMessageItemView

/// Bubbles: Messages' springy scroll. While the history moves, each message's content trails its row a little, more the
/// farther it is from the finger, and springs back to it: the bubbles spread apart and close up again.
///
/// The rows are placed by the list backend (CoreList owns their frames), so nothing here touches a frame: every frame
/// the row's on-screen position is read as the truth, the content's lag behind it is integrated as a damped spring, and
/// the lag is drawn as the vertical part of the row's `sublayerTransform`, which moves its contents only. The horizontal
/// part, the selection mode's shift, is kept.
final class BubblesSpringyScroll: NSObject {
    private struct RowState {
        var lastPosition: CGFloat
        var offset: CGFloat
        var velocity: CGFloat
    }

    /// The visible message rows, each frame. Empty when the effect does not apply (bubble-free chat, Reduce Motion).
    private let rows: () -> [ChatMessageItemView]
    /// The finger on the history, in window coordinates, while it is down.
    private let fingerLocation: () -> CGPoint?

    private var displayLink: CADisplayLink?
    private var states: [ObjectIdentifier: RowState] = [:]
    private var lastTimestamp: CFTimeInterval?
    /// Where the finger last touched, in window coordinates: the rows near it move with it, the far ones trail.
    private var anchorY: CGFloat?
    private var isTouching = false
    private var quietFrames = 0

    // How far a row's content trails per point the row moves, at the far end of the screen.
    private let maxLag: CGFloat = 0.32
    // The distance from the finger at which a row trails fully.
    private let lagDistance: CGFloat = 520.0
    private let maxOffset: CGFloat = 36.0
    private let stiffness: CGFloat = 260.0
    private let damping: CGFloat = 26.0

    init(rows: @escaping () -> [ChatMessageItemView], fingerLocation: @escaping () -> CGPoint?) {
        self.rows = rows
        self.fingerLocation = fingerLocation
        super.init()
    }

    deinit {
        self.displayLink?.invalidate()
    }

    /// The history moved: wake up and follow it until every row has caught up.
    func contentMoved() {
        self.start()
    }

    private func start() {
        self.quietFrames = 0
        if self.displayLink != nil {
            return
        }
        let link = CADisplayLink(target: BubblesSpringyScrollTarget(owner: self), selector: #selector(BubblesSpringyScrollTarget.tick(_:)))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60.0, maximum: 120.0, preferred: 120.0)
        }
        link.add(to: .main, forMode: .common)
        self.displayLink = link
        self.lastTimestamp = nil
    }

    private func stop() {
        self.displayLink?.invalidate()
        self.displayLink = nil
        self.lastTimestamp = nil
        // A move that no drag starts (a message arriving, the keyboard) then has no finger to trail from.
        self.anchorY = nil
        for row in self.rows() {
            BubblesSpringyScroll.apply(offset: 0.0, to: row)
        }
        self.states.removeAll()
    }

    fileprivate func tick(_ link: CADisplayLink) {
        let rows = self.rows()
        if rows.isEmpty || UIAccessibility.isReduceMotionEnabled {
            self.stop()
            return
        }
        let finger = self.fingerLocation()
        self.isTouching = finger != nil
        if let finger {
            self.anchorY = finger.y
        }
        let timestamp = link.targetTimestamp
        let dt = min(1.0 / 30.0, max(1.0 / 240.0, CGFloat(timestamp - (self.lastTimestamp ?? (timestamp - 1.0 / 60.0)))))
        self.lastTimestamp = timestamp

        var updated: [ObjectIdentifier: RowState] = [:]
        var isMoving = false
        for row in rows {
            let id = ObjectIdentifier(row)
            let position = row.view.convert(CGPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil).y
            guard var state = self.states[id] else {
                updated[id] = RowState(lastPosition: position, offset: 0.0, velocity: 0.0)
                continue
            }
            let delta = position - state.lastPosition
            state.lastPosition = position
            if abs(delta) > 250.0 {
                // A row reused for another message, or a jump scroll: start over rather than fling its content.
                state.offset = 0.0
                state.velocity = 0.0
            } else if abs(delta) > 0.01 {
                let distance = abs(position - (self.anchorY ?? position))
                let lag = self.maxLag * min(1.0, distance / self.lagDistance)
                state.offset -= delta * lag
                isMoving = true
            }
            let acceleration = -self.stiffness * state.offset - self.damping * state.velocity
            state.velocity += acceleration * dt
            state.offset += state.velocity * dt
            state.offset = max(-self.maxOffset, min(self.maxOffset, state.offset))
            if abs(state.offset) > 0.05 || abs(state.velocity) > 0.5 {
                isMoving = true
            } else {
                state.offset = 0.0
                state.velocity = 0.0
            }
            updated[id] = state
            BubblesSpringyScroll.apply(offset: state.offset, to: row)
        }
        self.states = updated

        if isMoving || self.isTouching {
            self.quietFrames = 0
        } else {
            self.quietFrames += 1
            if self.quietFrames > 20 {
                self.stop()
            }
        }
    }

    /// The offset is in screen points, downward positive; a row of the rotated history is itself turned, so its own
    /// y axis may point up.
    private static func apply(offset: CGFloat, to row: ChatMessageItemView) {
        let layer = row.layer
        let origin = row.view.convert(CGPoint(x: 0.0, y: 0.0), to: nil).y
        let unit = row.view.convert(CGPoint(x: 0.0, y: 1.0), to: nil).y
        let localOffset = unit >= origin ? offset : -offset
        var transform = layer.sublayerTransform
        if abs(transform.m42 - localOffset) < 0.01 {
            return
        }
        transform.m42 = localOffset
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayerTransform = transform
        CATransaction.commit()
    }
}

/// A display link retains its target; this one holds the effect weakly so the chat can go away mid-scroll.
private final class BubblesSpringyScrollTarget: NSObject {
    weak var owner: BubblesSpringyScroll?

    init(owner: BubblesSpringyScroll) {
        self.owner = owner
    }

    @objc func tick(_ link: CADisplayLink) {
        if let owner = self.owner {
            owner.tick(link)
        } else {
            link.invalidate()
        }
    }
}
