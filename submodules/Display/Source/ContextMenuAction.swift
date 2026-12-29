import UIKit

public enum ContextMenuActionContent {
    case text(title: String, accessibilityLabel: String)
    case icon(UIImage)
    case textWithIcon(title: String, icon: UIImage?)
    case textWithSubtitleAndIcon(title: String, subtitle: String, icon: UIImage?)
}

public struct ContextMenuAction {
    public let content: ContextMenuActionContent
    /// Bubbles: the SF Symbol beside the action where the menu is opened into a list.
    public let symbolName: String?
    public let action: () -> Void
    
    public init(content: ContextMenuActionContent, symbolName: String? = nil, action: @escaping () -> Void) {
        self.content = content
        self.symbolName = symbolName
        self.action = action
    }
}
