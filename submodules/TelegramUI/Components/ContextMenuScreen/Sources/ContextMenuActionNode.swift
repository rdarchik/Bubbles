import Foundation
import UIKit
import Display

/// One action of the menu: a word in the bar, or a row with its icon in the list.
final class ContextMenuActionView: HighlightTrackingButton {
    enum Style {
        case bar
        case list(hasIcons: Bool)
    }
    
    private let style: Style
    private let highlightView = UIView()
    private let titleView = UILabel()
    private let subtitleView = UILabel()
    private let iconView = UIImageView()
    private let action: () -> Void
    
    var dismiss: (() -> Void)?
    
    private static let barInset: CGFloat = 16.0
    private static let barIconSpacing: CGFloat = 8.0
    
    init(action: ContextMenuAction, style: Style, isDark: Bool) {
        self.style = style
        self.action = action.action
        
        super.init(frame: CGRect())
        
        var isList = false
        if case .list = style {
            isList = true
        }
        let color: UIColor = isDark ? .white : .black
        
        var title: String?
        var label: String?
        var subtitle: String?
        var icon: UIImage?
        switch action.content {
        case let .text(titleValue, accessibilityLabel):
            title = titleValue
            label = accessibilityLabel
        case let .icon(image):
            icon = image
        case let .textWithIcon(titleValue, image):
            title = titleValue
            icon = image
        case let .textWithSubtitleAndIcon(titleValue, subtitleValue, image):
            title = titleValue
            subtitle = subtitleValue
            icon = image
        }
        if icon == nil, isList, let symbolName = action.symbolName {
            icon = UIImage(systemName: symbolName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16.0, weight: .regular))?.withRenderingMode(.alwaysTemplate)
        }
        
        self.accessibilityLabel = label ?? title
        self.accessibilityTraits = .button
        
        self.highlightView.isUserInteractionEnabled = false
        self.highlightView.backgroundColor = color.withAlphaComponent(isDark ? 0.14 : 0.08)
        self.highlightView.layer.cornerCurve = .continuous
        self.highlightView.alpha = 0.0
        self.addSubview(self.highlightView)
        
        self.titleView.text = title
        self.titleView.font = isList ? Font.regular(17.0) : Font.medium(15.0)
        self.titleView.textColor = color
        self.addSubview(self.titleView)
        
        self.subtitleView.text = subtitle
        self.subtitleView.font = Font.regular(12.0)
        self.subtitleView.textColor = color.withAlphaComponent(0.5)
        self.addSubview(self.subtitleView)
        
        self.iconView.image = icon
        self.iconView.tintColor = color
        self.iconView.contentMode = .center
        self.addSubview(self.iconView)
        
        self.highligthedChanged = { [weak self] highlighted in
            guard let self else {
                return
            }
            if highlighted {
                self.highlightView.layer.removeAllAnimations()
                self.highlightView.alpha = 1.0
            } else {
                UIView.animate(withDuration: 0.2, animations: {
                    self.highlightView.alpha = 0.0
                })
            }
        }
        self.addTarget(self, action: #selector(self.pressed), for: .touchUpInside)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // A window as the source is taken as screen coordinates: the menu can lie in a window of its own.
    override func convert(_ point: CGPoint, from view: UIView?) -> CGPoint {
        if view is UIWindow {
            return super.convert(point, from: nil)
        } else {
            return super.convert(point, from: view)
        }
    }
    
    @objc private func pressed() {
        self.action()
        self.dismiss?()
    }
    
    private func textSizes(maxWidth: CGFloat) -> (title: CGSize, subtitle: CGSize) {
        func size(_ view: UILabel) -> CGSize {
            guard let text = view.text, !text.isEmpty else {
                return CGSize()
            }
            let size = view.sizeThatFits(CGSize(width: maxWidth, height: 100.0))
            return CGSize(width: min(maxWidth, ceil(size.width)), height: ceil(size.height))
        }
        return (size(self.titleView), size(self.subtitleView))
    }
    
    func measure(maxWidth: CGFloat) -> CGSize {
        switch self.style {
        case .bar:
            let iconWidth = self.iconView.image?.size.width ?? 0.0
            let (title, subtitle) = self.textSizes(maxWidth: maxWidth - Self.barInset * 2.0 - iconWidth - Self.barIconSpacing)
            let textWidth = max(title.width, subtitle.width)
            let spacing = iconWidth > 0.0 && textWidth > 0.0 ? Self.barIconSpacing : 0.0
            return CGSize(width: Self.barInset * 2.0 + textWidth + spacing + iconWidth, height: subtitle.height > 0.0 ? 54.0 : 44.0)
        case .list:
            return CGSize(width: maxWidth, height: self.subtitleView.text != nil ? 54.0 : 42.0)
        }
    }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        
        let size = self.bounds.size
        let iconSize = self.iconView.image?.size ?? CGSize()
        let textX: CGFloat
        let maxTextWidth: CGFloat
        switch self.style {
        case .bar:
            self.highlightView.frame = self.bounds.insetBy(dx: 1.0, dy: 4.0)
            textX = Self.barInset
            maxTextWidth = size.width - Self.barInset * 2.0
            self.iconView.frame = CGRect(x: size.width - Self.barInset - iconSize.width, y: floor((size.height - iconSize.height) * 0.5), width: iconSize.width, height: iconSize.height)
        case let .list(hasIcons):
            self.highlightView.frame = self.bounds.insetBy(dx: 10.0, dy: 0.0)
            textX = hasIcons ? 64.0 : 26.0
            maxTextWidth = size.width - textX - 20.0
            self.iconView.frame = CGRect(x: 24.0, y: 0.0, width: 32.0, height: size.height)
        }
        self.highlightView.layer.cornerRadius = min(self.highlightView.bounds.height * 0.5, 22.0)
        
        let (title, subtitle) = self.textSizes(maxWidth: maxTextWidth)
        let textY = floor((size.height - title.height - subtitle.height) * 0.5)
        self.titleView.frame = CGRect(origin: CGPoint(x: textX, y: textY), size: title)
        self.subtitleView.frame = CGRect(origin: CGPoint(x: textX, y: textY + title.height), size: subtitle)
    }
}
