import Foundation
import UIKit
import Display
import TelegramPresentationData
import GlassBackgroundComponent
import ChatInputTextNode
import ChatInputDictation
import AccountContext

/// Bubbles: a row of formatting buttons under the chat's text field while it is focused (Settings ▸ Bubbles ▸
/// Formatting Bar). Ported from Ghostgram's GGFormattingToolbar (GPLv2, github.com/ichmagmaus111/ghostgram): it
/// formats through the panel's own code, as the Format menu does; with nothing selected, the word before the caret.
final class BubblesFormattingToolbar: UIView {
    enum Format {
        case bold
        case italic
        case underline
        case strikethrough
        case monospace
        case spoiler
        case quote
        case link
    }

    private static let actions: [(format: Format, symbol: String)] = [
        (.bold, "bold"),
        (.italic, "italic"),
        (.underline, "underline"),
        (.strikethrough, "strikethrough"),
        (.monospace, "chevron.left.forwardslash.chevron.right"),
        (.spoiler, "eye.slash"),
        (.quote, "text.quote"),
        (.link, "link")
    ]

    static let height: CGFloat = 40.0
    /// The gap between the text field and the bar, and under the bar.
    static let spacing: CGFloat = 6.0
    /// What the bar adds to the panel's height.
    static var totalHeight: CGFloat {
        return spacing + height + spacing
    }

    private let backgroundView = GlassBackgroundView()
    private var buttons: [UIButton] = []
    private var currentTheme: PresentationTheme?
    /// False in secret chats: quotes and spoilers are not offered there (as in Telegram's Format menu).
    var allowsQuoteAndSpoiler = true
    var perform: ((Format) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.backgroundView)
        for (index, action) in BubblesFormattingToolbar.actions.enumerated() {
            let button = UIButton(type: .system)
            button.tag = index
            button.setImage(UIImage(systemName: action.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15.0, weight: .semibold)), for: .normal)
            button.addTarget(self, action: #selector(self.buttonPressed(_:)), for: .touchUpInside)
            self.addSubview(button)
            self.buttons.append(button)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func buttonPressed(_ sender: UIButton) {
        guard sender.tag >= 0 && sender.tag < BubblesFormattingToolbar.actions.count else {
            return
        }
        let format = BubblesFormattingToolbar.actions[sender.tag].format
        if !self.allowsQuoteAndSpoiler && (format == .quote || format == .spoiler) {
            return
        }
        self.perform?(format)
    }

    /// The glass and the buttons go to `width` on `transition`, as the text field above does with the keyboard.
    func update(theme: PresentationTheme, width: CGFloat, transition: ContainedViewLayoutTransition) {
        if self.currentTheme !== theme {
            self.currentTheme = theme
            for button in self.buttons {
                button.tintColor = theme.chat.inputPanel.panelControlColor
            }
        }
        for (index, button) in self.buttons.enumerated() {
            let format = BubblesFormattingToolbar.actions[index].format
            button.isEnabled = self.allowsQuoteAndSpoiler || (format != .quote && format != .spoiler)
        }
        let size = CGSize(width: width, height: BubblesFormattingToolbar.height)
        transition.updateFrame(view: self.backgroundView, frame: CGRect(origin: CGPoint(), size: size))
        self.backgroundView.update(size: size, cornerRadius: size.height * 0.5, isDark: theme.overallDarkAppearance, tintColor: .init(kind: .panel), isInteractive: false, transition: chatInputDictationComponentTransition(transition))
        let inset: CGFloat = 4.0
        let buttonWidth = floor((width - inset * 2.0) / CGFloat(self.buttons.count))
        for (index, button) in self.buttons.enumerated() {
            // Only the position animates: a button centres its symbol in its new bounds at once.
            let frame = CGRect(x: inset + CGFloat(index) * buttonWidth, y: 0.0, width: buttonWidth, height: size.height)
            button.bounds = CGRect(origin: CGPoint(), size: frame.size)
            transition.updatePosition(layer: button.layer, position: CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    /// The UTF-16 range of the last word before `caret` in `text` (whitespace before the caret skipped), nil if none.
    static func lastWordRange(in text: NSString, caret: Int) -> NSRange? {
        let length = text.length
        if length == 0 || caret <= 0 {
            return nil
        }
        let boundaries = CharacterSet.whitespacesAndNewlines
        func isBoundary(_ index: Int) -> Bool {
            guard let scalar = Unicode.Scalar(text.character(at: index)) else {
                // A surrogate half belongs to a word (emoji, rare scripts).
                return false
            }
            return boundaries.contains(scalar)
        }
        var end = min(caret, length) - 1
        while end >= 0 && isBoundary(end) {
            end -= 1
        }
        if end < 0 {
            return nil
        }
        var start = end
        while start > 0 && !isBoundary(start - 1) {
            start -= 1
        }
        return NSRange(location: start, length: end - start + 1)
    }
}

extension ChatTextInputPanelNode {
    /// Bubbles: places the formatting bar under the text field (`contentFrame` is the panel's content without the
    /// bar) and returns the height it adds, or removes it and returns 0.
    func bubblesUpdateFormattingToolbar(contentFrame: CGRect, isVisible: Bool, theme: PresentationTheme, allowsQuoteAndSpoiler: Bool, transition: ContainedViewLayoutTransition) -> CGFloat {
        let sideInset: CGFloat = 8.0
        let width = max(0.0, contentFrame.width - sideInset * 2.0)
        let frame = CGRect(x: contentFrame.minX + sideInset, y: contentFrame.maxY + BubblesFormattingToolbar.spacing, width: width, height: BubblesFormattingToolbar.height)
        guard isVisible else {
            if let toolbar = self.bubblesFormattingToolbar {
                self.bubblesFormattingToolbar = nil
                // It narrows with the text field as the keyboard closes, fading out.
                toolbar.update(theme: theme, width: width, transition: transition)
                transition.updateFrame(view: toolbar, frame: frame)
                transition.updateAlpha(layer: toolbar.layer, alpha: 0.0, completion: { [weak toolbar] _ in
                    toolbar?.removeFromSuperview()
                })
            }
            return 0.0
        }
        if let toolbar = self.bubblesFormattingToolbar {
            toolbar.allowsQuoteAndSpoiler = allowsQuoteAndSpoiler
            toolbar.update(theme: theme, width: width, transition: transition)
            transition.updateFrame(view: toolbar, frame: frame)
        } else {
            // A new bar appears where it belongs and fades in; it never flies in from a stale frame.
            let toolbar = BubblesFormattingToolbar(frame: frame)
            toolbar.allowsQuoteAndSpoiler = allowsQuoteAndSpoiler
            toolbar.update(theme: theme, width: width, transition: .immediate)
            toolbar.perform = { [weak self] format in
                self?.bubblesPerformFormat(format)
            }
            self.view.addSubview(toolbar)
            self.bubblesFormattingToolbar = toolbar
            if transition.isAnimated {
                toolbar.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.2)
            }
        }
        return BubblesFormattingToolbar.totalHeight
    }

    /// The native editor applies a format through its own engine (as its edit menu does); the legacy field through
    /// the panel's `formatAttributes*`, which edit the composer state.
    private func bubblesPerformFormat(_ format: BubblesFormattingToolbar.Format) {
        if let input = self.richTextInputNode, input.usesNativeRichTextEngine {
            if input.selectedRange.length == 0, let text = input.attributedText?.string, let word = BubblesFormattingToolbar.lastWordRange(in: text as NSString, caret: input.selectedRange.location) {
                input.selectedRange = word
            }
            switch format {
            case .bold:
                input.performFormatAction(.bold)
            case .italic:
                input.performFormatAction(.italic)
            case .underline:
                input.performFormatAction(.underline)
            case .strikethrough:
                input.performFormatAction(.strikethrough)
            case .monospace:
                input.performFormatAction(.monospace)
            case .spoiler:
                input.performFormatAction(.spoiler)
            case .quote:
                input.performFormatAction(.quote)
            case .link:
                self.interfaceInteraction?.openLinkEditing()
            }
            return
        }
        self.interfaceInteraction?.updateTextInputStateAndMode { current, inputMode in
            let selection = current.selectionRange
            guard selection.isEmpty, let word = BubblesFormattingToolbar.lastWordRange(in: current.inputText.string as NSString, caret: selection.lowerBound) else {
                return (current, inputMode)
            }
            return (ChatTextInputState(content: current.content, selectionRange: word.location ..< (word.location + word.length)), inputMode)
        }
        switch format {
        case .bold:
            self.formatAttributesBold(self)
        case .italic:
            self.formatAttributesItalic(self)
        case .underline:
            self.formatAttributesUnderline(self)
        case .strikethrough:
            self.formatAttributesStrikethrough(self)
        case .monospace:
            self.formatAttributesMonospace(self)
        case .spoiler:
            self.formatAttributesSpoiler(self)
        case .quote:
            self.formatAttributesQuote(self)
        case .link:
            self.formatAttributesLink(self)
        }
    }
}
