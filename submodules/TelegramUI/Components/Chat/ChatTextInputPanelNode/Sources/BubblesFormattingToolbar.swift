import Foundation
import UIKit
import Display
import TelegramPresentationData
import GlassBackgroundComponent
import ChatInputTextNode
import ChatInputDictation
import AccountContext
import TextFormat

/// Bubbles: a row of formatting buttons under the chat's text field while it is focused (Settings ▸ Bubbles ▸
/// Formatting Bar). Ported from Ghostgram's GGFormattingToolbar (GPLv2, github.com/ichmagmaus111/ghostgram): it
/// formats through the panel's own code, as the Format menu does. With nothing selected a style is switched on for what is
/// typed next, as in Messages, and its button is lit; a quote and a link take the word before the caret.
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

        /// The attribute a style switches on for the text typed next; nil for a quote and a link.
        var typingAttribute: NSAttributedString.Key? {
            switch self {
            case .bold:
                return ChatTextInputAttributes.bold
            case .italic:
                return ChatTextInputAttributes.italic
            case .underline:
                return ChatTextInputAttributes.underline
            case .strikethrough:
                return ChatTextInputAttributes.strikethrough
            case .monospace:
                return ChatTextInputAttributes.monospace
            case .spoiler:
                return ChatTextInputAttributes.spoiler
            case .quote, .link:
                return nil
            }
        }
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

    static let typingAttributes: [NSAttributedString.Key] = actions.compactMap { $0.format.typingAttribute }

    static let height: CGFloat = 40.0
    /// The gap between the text field and the bar, and under the bar.
    static let spacing: CGFloat = 6.0
    /// What the bar adds to the panel's height.
    static var totalHeight: CGFloat {
        return spacing + height + spacing
    }

    private let backgroundView = GlassBackgroundView()
    private var buttons: [UIButton] = []
    /// Behind the symbol of a style that is on.
    private var activeViews: [UIView] = []
    private var activeAttributes = Set<NSAttributedString.Key>()
    private var currentTheme: PresentationTheme?
    /// False in secret chats: quotes and spoilers are not offered there (as in Telegram's Format menu).
    var allowsQuoteAndSpoiler = true
    var perform: ((Format) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.addSubview(self.backgroundView)
        for (index, action) in BubblesFormattingToolbar.actions.enumerated() {
            let button = UIButton(type: .system)
            let activeView = UIView(frame: CGRect(origin: CGPoint(), size: CGSize(width: 38.0, height: 30.0)))
            activeView.layer.cornerRadius = 15.0
            activeView.isUserInteractionEnabled = false
            activeView.alpha = 0.0
            button.insertSubview(activeView, at: 0)
            self.activeViews.append(activeView)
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
            self.updateButtonColors(theme: theme)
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
            self.activeViews[index].center = CGPoint(x: frame.width * 0.5, y: frame.height * 0.5)
            transition.updatePosition(layer: button.layer, position: CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    /// Lights the buttons of the styles the selection has, or the next typed letter gets.
    func updateActive(_ attributes: Set<NSAttributedString.Key>) {
        guard self.activeAttributes != attributes, let theme = self.currentTheme else {
            return
        }
        self.activeAttributes = attributes
        self.updateButtonColors(theme: theme)
    }

    private func updateButtonColors(theme: PresentationTheme) {
        for (index, button) in self.buttons.enumerated() {
            let isActive = BubblesFormattingToolbar.actions[index].format.typingAttribute.map { self.activeAttributes.contains($0) } ?? false
            button.tintColor = theme.chat.inputPanel.panelControlColor
            let activeView = self.activeViews[index]
            activeView.backgroundColor = theme.chat.inputPanel.panelControlColor.withAlphaComponent(0.18)
            let alpha: CGFloat = isActive ? 1.0 : 0.0
            if activeView.alpha != alpha {
                UIView.animate(withDuration: 0.15, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    activeView.alpha = alpha
                })
            }
            button.accessibilityTraits = isActive ? [.button, .selected] : .button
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

/// The styles switched on or off at the caret, for the text typed from `start` on.
struct BubblesTypingStyle {
    var attributes: [NSAttributedString.Key: Bool]
    private(set) var start: Int
    private(set) var text: String
    private(set) var caret: Int

    init(attributes: [NSAttributedString.Key: Bool], caret: Int, text: String) {
        self.attributes = attributes
        self.start = caret
        self.caret = caret
        self.text = text
    }

    /// Follows an edit and gives the range to style: what was typed since the style was switched on. A word before it that
    /// autocorrection replaces moves the start along.
    mutating func textChanged(to newText: String, caret: Int) -> NSRange {
        self.start = BubblesTypingStyle.movedStart(self.start, from: self.text as NSString, to: newText as NSString)
        self.text = newText
        self.caret = caret
        return NSRange(location: self.start, length: max(0, caret - self.start))
    }

    static func movedStart(_ start: Int, from old: NSString, to new: NSString) -> Int {
        let shortest = min(old.length, new.length)
        var prefix = 0
        while prefix < shortest && old.character(at: prefix) == new.character(at: prefix) {
            prefix += 1
        }
        if prefix >= start {
            return start
        }
        var suffix = 0
        while suffix < shortest - prefix && old.character(at: old.length - 1 - suffix) == new.character(at: new.length - 1 - suffix) {
            suffix += 1
        }
        if old.length - suffix <= start {
            return max(prefix, start + new.length - old.length)
        }
        return prefix
    }

    func apply(to storage: NSTextStorage, range: NSRange) {
        guard range.length > 0, range.location + range.length <= storage.length else {
            return
        }
        for (key, isOn) in self.attributes {
            if isOn {
                storage.addAttribute(key, value: true as Bool, range: range)
            } else {
                storage.removeAttribute(key, range: range)
            }
        }
    }
}

extension ChatTextInputPanelNode {
    private var bubblesLegacyTextView: UITextView? {
        guard let input = self.richTextInputNode, !input.usesNativeRichTextEngine else {
            return nil
        }
        return input.inputView as? ChatInputTextView
    }

    /// The text changed under the user's hand: what was typed takes the styles switched on in the bar.
    func bubblesApplyTypingStyle() {
        guard var style = self.bubblesTypingStyle, let textView = self.bubblesLegacyTextView, textView.markedTextRange == nil else {
            return
        }
        let range = style.textChanged(to: textView.text ?? "", caret: textView.selectedRange.location)
        self.bubblesTypingStyle = style
        style.apply(to: textView.textStorage, range: range)
    }

    /// Drops the styles once the caret goes elsewhere or the message is sent, and lights the bar's buttons.
    func bubblesUpdateFormattingState() {
        guard let textView = self.bubblesLegacyTextView else {
            self.bubblesTypingStyle = nil
            self.bubblesFormattingToolbar?.updateActive([])
            return
        }
        let text = textView.text ?? ""
        let selection = textView.selectedRange
        if let style = self.bubblesTypingStyle {
            let wasMoved = style.text == text && selection != NSRange(location: style.caret, length: 0)
            let wasSent = text.isEmpty && !style.text.isEmpty
            if wasMoved || wasSent {
                self.bubblesTypingStyle = nil
            }
        }
        self.bubblesFormattingToolbar?.updateActive(self.bubblesActiveAttributes(textView: textView))
    }

    private func bubblesActiveAttributes(textView: UITextView) -> Set<NSAttributedString.Key> {
        let storage = textView.textStorage
        let selection = textView.selectedRange
        var result = Set<NSAttributedString.Key>()
        if selection.length > 0 {
            guard selection.location + selection.length <= storage.length else {
                return result
            }
            for key in BubblesFormattingToolbar.typingAttributes {
                var covers = true
                storage.enumerateAttribute(key, in: selection, options: []) { value, _, stop in
                    if value == nil {
                        covers = false
                        stop.pointee = true
                    }
                }
                if covers {
                    result.insert(key)
                }
            }
            return result
        }
        // What the next letter takes by itself (`refreshChatTextInputTypingAttributes`).
        for key in BubblesFormattingToolbar.typingAttributes where storage.length > 0 && textView.typingAttributes[key] != nil {
            result.insert(key)
        }
        for (key, isOn) in self.bubblesTypingStyle?.attributes ?? [:] {
            if isOn {
                result.insert(key)
            } else {
                result.remove(key)
            }
        }
        return result
    }

    /// Whether the style was switched at the caret (nothing is selected).
    private func bubblesToggleTypingStyle(_ key: NSAttributedString.Key) -> Bool {
        guard let textView = self.bubblesLegacyTextView, textView.selectedRange.length == 0 else {
            return false
        }
        var attributes = self.bubblesTypingStyle?.attributes ?? [:]
        attributes[key] = !self.bubblesActiveAttributes(textView: textView).contains(key)
        self.bubblesTypingStyle = BubblesTypingStyle(attributes: attributes, caret: textView.selectedRange.location, text: textView.text ?? "")
        self.bubblesUpdateFormattingState()
        return true
    }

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
            self.bubblesTypingStyle = nil
            return 0.0
        }
        defer {
            self.bubblesUpdateFormattingState()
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
            let caret = input.selectedRange
            var tookWord = false
            if caret.length == 0, let text = input.attributedText?.string, let word = BubblesFormattingToolbar.lastWordRange(in: text as NSString, caret: input.selectedRange.location) {
                input.selectedRange = word
                tookWord = true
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
                return
            }
            if tookWord && format != .quote {
                // A word left selected would be replaced by the next letter.
                input.selectedRange = caret
            }
            return
        }
        if let key = format.typingAttribute, self.bubblesToggleTypingStyle(key) {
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
