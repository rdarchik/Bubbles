import Foundation
import UIKit
import Display
import SwiftSignalKit
import ComponentFlow

/// Bubbles: as in Messages, a tap on the microphone says in the field itself how it is used. The field grows for it, and
/// after two seconds goes back.
final class BubblesRecordingHint {
    let label = UILabel()
    var text: String

    private var timer: SwiftSignalKit.Timer?
    private static let font = UIFont.systemFont(ofSize: 13.0)

    init(text: String) {
        self.text = text
        self.label.numberOfLines = 3
        self.label.font = BubblesRecordingHint.font
    }

    deinit {
        self.timer?.invalidate()
    }

    func restart(finished: @escaping () -> Void) {
        self.timer?.invalidate()
        let timer = SwiftSignalKit.Timer(timeout: 2.0, repeat: false, completion: finished, queue: Queue.mainQueue())
        self.timer = timer
        timer.start()
    }

    func size(width: CGFloat) -> CGSize {
        let size = (self.text as NSString).boundingRect(with: CGSize(width: width, height: 60.0), options: .usesLineFragmentOrigin, attributes: [.font: BubblesRecordingHint.font], context: nil).size
        return CGSize(width: min(width, ceil(size.width)), height: ceil(size.height))
    }

    /// What the field grows by.
    func extraHeight(width: CGFloat) -> CGFloat {
        return max(0.0, self.size(width: width).height + 18.0 - 40.0)
    }
}
