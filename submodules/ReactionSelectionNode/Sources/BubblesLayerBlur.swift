import Foundation
import QuartzCore
import Display

extension CALayer {
    /// Bubbles: brings the layer into or out of focus. The blur is gone once it has come to 0.
    func bubblesAnimateBlur(from: CGFloat, to: CGFloat, duration: Double, delay: Double = 0.0) {
        guard let blur = CALayer.blur() else {
            return
        }
        blur.setValue(to as NSNumber, forKey: "inputRadius")
        self.filters = [blur]
        self.animate(from: from as NSNumber, to: to as NSNumber, keyPath: "filters.gaussianBlur.inputRadius", timingFunction: CAMediaTimingFunctionName.easeOut.rawValue, duration: duration, delay: delay, removeOnCompletion: true, completion: { [weak self] _ in
            if to == 0.0 {
                self?.filters = nil
            }
        })
    }
}
