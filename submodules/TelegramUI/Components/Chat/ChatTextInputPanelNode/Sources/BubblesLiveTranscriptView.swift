import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import GlassBackgroundComponent
import ChatInputDictation

/// Bubbles: while a voice message records, what is said so far is written out in a small glass bubble right over the
/// recording pill (Telegram's full-screen live card stays off). On the device with Telegram's speech models
/// (`ChatInputDictationSession`), heard through its own tap on the recorder; only the last lines show.
final class BubblesLiveTranscriptView: UIView {
    private let backgroundView = GlassBackgroundView()
    private let label = UILabel()

    private var tap: ChatInputDictationRecordingTap?
    private var session: ChatInputDictationSession?
    private(set) weak var recorder: ManagedAudioRecorder?
    private var text: String = ""

    var layoutUpdated: (() -> Void)?

    static let maximumLines = 4

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.alpha = 0.0
        self.addSubview(self.backgroundView)
        self.label.font = Font.regular(16.0)
        self.label.numberOfLines = BubblesLiveTranscriptView.maximumLines
        // The newest words matter: an overlong text loses its start.
        self.label.lineBreakMode = .byTruncatingHead
        self.backgroundView.contentView.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.session?.cancel()
        self.tap?.stopListening()
    }

    /// Starts hearing `recorder` (once per recorder).
    func start(recorder: ManagedAudioRecorder, languages: ChatInputDictationLanguages) {
        if self.recorder === recorder {
            return
        }
        self.finish()
        self.recorder = recorder
        let tap = ChatInputDictationRecordingTap(recorder: recorder)
        self.tap = tap
        let session = ChatInputDictationSession(audio: tap.fork(), languages: languages)
        self.session = session
        session.transcriptUpdated = { [weak self, weak session] transcript, _ in
            guard let self, let session, self.session === session else {
                return
            }
            self.setText(transcript.text)
        }
        session.finished = { [weak self, weak session] transcript in
            guard let self, let session, self.session === session else {
                return
            }
            self.setText(transcript.text)
        }
        session.start()
    }

    /// Stops hearing; the text stays for the view's fade-out.
    func finish() {
        self.session?.stop()
        self.session = nil
        self.tap?.stopListening()
        self.tap = nil
    }

    private func setText(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text == self.text {
            return
        }
        let wasEmpty = self.text.isEmpty
        self.text = text
        self.label.text = text
        self.layoutUpdated?()
        if wasEmpty != text.isEmpty {
            UIView.animate(withDuration: 0.2, animations: {
                self.alpha = text.isEmpty ? 0.0 : 1.0
            })
        }
    }

    var hasText: Bool {
        return !self.text.isEmpty
    }

    /// The bubble's size for `width` at most (it hugs short text).
    func size(maxWidth: CGFloat) -> CGSize {
        let inset = UIEdgeInsets(top: 10.0, left: 14.0, bottom: 10.0, right: 14.0)
        let textSize = self.label.sizeThatFits(CGSize(width: maxWidth - inset.left - inset.right, height: .greatestFiniteMagnitude))
        let lineHeight = self.label.font.lineHeight
        let height = min(ceil(textSize.height), ceil(lineHeight * CGFloat(BubblesLiveTranscriptView.maximumLines)))
        return CGSize(width: min(maxWidth, ceil(textSize.width) + inset.left + inset.right), height: max(lineHeight, height) + inset.top + inset.bottom)
    }

    func update(size: CGSize, isDark: Bool, tintColor: GlassBackgroundView.TintColor, textColor: UIColor) {
        self.label.textColor = textColor
        self.backgroundView.frame = CGRect(origin: CGPoint(), size: size)
        self.backgroundView.update(size: size, cornerRadius: min(20.0, size.height * 0.5), isDark: isDark, tintColor: tintColor, transition: .immediate)
        self.label.frame = CGRect(origin: CGPoint(), size: size).insetBy(dx: 14.0, dy: 10.0)
    }
}
