import Foundation
import UIKit
import Display
import TelegramPresentationData
import ContextUI
import TelegramCore
import ChatListV2Model
import SwiftSignalKit
import AccountContext
import ComponentFlow
import MultilineTextWithEntitiesComponent
import TextFormat

/// Bubbles: the root's one button at the top right, as Messages has it: a round filter button whose menu holds what the
/// bar's buttons did (a new message, a new story) and the folders to show.
extension ChatListV2Screen {
    static func bubblesFilterIcon() -> UIImage? {
        let configuration = UIImage.SymbolConfiguration(pointSize: 17.0, weight: .semibold)
        return UIImage(systemName: "line.3.horizontal.decrease", withConfiguration: configuration)?.withRenderingMode(.alwaysTemplate)
    }

    private static func bubblesMenuIcon(_ name: String, theme: PresentationTheme) -> UIImage? {
        // The pencil's square is drawn a size up: at one point size its square reads smaller than the dashed circle.
        let pointSize: CGFloat = name == "square.and.pencil" ? 18.5 : 17.0
        let configuration = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        guard let source = UIImage(systemName: name, withConfiguration: configuration), let symbol = generateTintedImage(image: source, color: theme.contextMenu.primaryColor) else {
            return nil
        }
        // Every icon in one square, centred on what the eye reads as its body. For the pencil that is the square
        // alone: the pencil sticks out to the top right (measured on the simulator: the square spans 88% of the
        // glyph's width from the left and 89% of its height from the bottom), so centring the whole glyph left the
        // square below and left of the dashed circle's centre.
        let side: CGFloat = 26.0
        let imageRect = CGRect(origin: CGPoint(), size: symbol.size)
        let bodyRect: CGRect
        if name == "square.and.pencil" {
            bodyRect = CGRect(x: 0.0, y: imageRect.height * 0.107, width: imageRect.width * 0.877, height: imageRect.height * 0.893)
        } else {
            bodyRect = imageRect
        }
        return generateImage(CGSize(width: side, height: side), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
            UIGraphicsPushContext(context)
            let x = ((size.width * 0.5 - bodyRect.midX) * 2.0).rounded() / 2.0
            let y = ((size.height * 0.5 - bodyRect.midY) * 2.0).rounded() / 2.0
            symbol.draw(in: CGRect(x: x, y: y, width: symbol.size.width, height: symbol.size.height))
            UIGraphicsPopContext()
        })
    }

    func openBubblesFilterMenu(sourceView: UIView, gesture: ContextGesture?) {
        // Whether a passcode is set decides the Lock Now item (read once, it is local).
        let _ = (self.context.sharedContext.accountManager.accessChallengeData()
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self, weak sourceView] view in
            guard let self, let sourceView else {
                return
            }
            self.openBubblesFilterMenu(sourceView: sourceView, gesture: gesture, hasPasscode: view.data.isLockable)
        })
    }

    private func openBubblesFilterMenu(sourceView: UIView, gesture: ContextGesture?, hasPasscode: Bool) {
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        let strings = presentationData.strings
        let isRussian = strings.baseLanguageCode.hasPrefix("ru") || strings.baseLanguageCode.hasPrefix("uk")

        var items: [ContextMenuItem] = []
        items.append(.action(ContextMenuActionItem(text: isRussian ? "Новое сообщение" : "New Message", icon: { theme in
            return ChatListV2Screen.bubblesMenuIcon("square.and.pencil", theme: theme)
        }, action: { [weak self] _, f in
            f(.default)
            self?.composePressed()
        })))
        if self.bubblesStoryPostingAvailable {
            items.append(.action(ContextMenuActionItem(text: isRussian ? "Новая история" : "New Story", icon: { theme in
                return ChatListV2Screen.bubblesMenuIcon("plus.circle.dashed", theme: theme)
            }, action: { [weak self] _, f in
                f(.default)
                guard let self else {
                    return
                }
                if let componentView = self.chatListHeaderView(), let storyPeerListView = componentView.storyPeerListView(), storyPeerListView.isLiveStreaming {
                    self.displayContinueLiveStream()
                } else {
                    self.openStoryCamera(fromList: false, sourceView: nil)
                }
            })))
        }

        if hasPasscode {
            items.append(.action(ContextMenuActionItem(text: strings.baseLanguageCode.hasPrefix("uk") ? "Заблокувати зараз" : (isRussian ? "Заблокировать сейчас" : "Lock Now"), icon: { theme in
                return ChatListV2Screen.bubblesMenuIcon("lock", theme: theme)
            }, action: { [weak self] _, f in
                f(.default)
                self?.context.sharedContext.appLockContext.lock()
            })))
        }
        let folderItems = self.bubblesFolderMenuItems(strings: strings)
        if !folderItems.isEmpty {
            items.append(.separator)
            items.append(contentsOf: folderItems)
        }

        // The account context lets the menu load a folder title's premium emoji (without it they were left as blank space).
        let contextController = makeContextController(context: self.context, presentationData: presentationData, source: .reference(ChatListV2HeaderContextReferenceContentSource(controller: self, sourceView: self.headerMenuSourceView(sourceView))), items: .single(ContextController.Items(content: .list(items))), gesture: gesture)
        self.presentInGlobalOverlay(contextController)
    }

    /// The folders for the held search field, each title with its premium emoji; none with fewer than two.
    func bubblesSearchFolders() -> [TabBarSearchFolder] {
        guard let folders = self.shared.folders, folders.tabEntries.count > 1 else {
            return []
        }
        let strings = self.context.sharedContext.currentPresentationData.with { $0 }.strings
        let selected = self.shared.selectedFolder
        let context = self.context
        return folders.tabEntries.map { entry in
            let title: String
            var titleEntities: [MessageTextEntity] = []
            var enableAnimations = true
            switch entry {
            case .all:
                title = strings.ChatList_Tabs_All
            case let .filter(_, text, _):
                title = text.text
                titleEntities = text.entities
                enableAnimations = text.enableAnimations
            }
            let entryId = entry.id
            return TabBarSearchFolder(title: title, isSelected: ChatListV2FolderId(entryId) == selected, makeTitleView: { color in
                let view = BubblesSearchFolderTitleView()
                let size = view.update(context: context, title: title, entities: titleEntities, enableAnimations: enableAnimations, color: color)
                return (view, size)
            }, select: { [weak self] in
                self?.selectTab(id: entryId, switchToChatsIfNeeded: false)
            })
        }
    }

    /// Every folder, the open one checked; none when there are no folders.
    private func bubblesFolderMenuItems(strings: PresentationStrings) -> [ContextMenuItem] {
        var items: [ContextMenuItem] = []
        if let folders = self.shared.folders, folders.tabEntries.count > 1 {
            let selected = self.shared.selectedFolder
            for entry in folders.tabEntries {
                let title: String
                var titleEntities: [MessageTextEntity] = []
                var enableAnimations = true
                switch entry {
                case .all:
                    title = strings.ChatList_Tabs_All
                case let .filter(_, text, _):
                    // Bubbles: a folder's premium emoji are drawn in the menu, as in Telegram's folder tabs.
                    title = text.text
                    titleEntities = text.entities
                    enableAnimations = text.enableAnimations
                }
                let entryId = entry.id
                let isSelected = ChatListV2FolderId(entryId) == selected
                items.append(.action(ContextMenuActionItem(text: title, entities: titleEntities, enableEntityAnimations: enableAnimations, icon: { theme in
                    // An unselected folder keeps a clear icon of the checkmark's size, so the titles line up.
                    let checkmark = ChatListV2Screen.bubblesMenuIcon("checkmark", theme: theme)
                    if isSelected {
                        return checkmark
                    }
                    return checkmark.flatMap { generateImage($0.size, opaque: false, rotatedContext: { size, context in
                        context.clear(CGRect(origin: CGPoint(), size: size))
                    }) }
                }, action: { [weak self] _, f in
                    f(.default)
                    self?.selectTab(id: entryId, switchToChatsIfNeeded: false)
                })))
            }
        }
        return items
    }
}

/// One folder's title in the held search field.
private final class BubblesSearchFolderTitleView: UIView {
    private let text = ComponentView<Empty>()

    func update(context: AccountContext, title: String, entities: [MessageTextEntity], enableAnimations: Bool, color: UIColor) -> CGSize {
        let font = Font.medium(16.0)
        let string = stringWithAppliedEntities(title, entities: entities, baseColor: color, linkColor: color, baseFont: font, linkFont: font, boldFont: font, italicFont: font, boldItalicFont: font, fixedFont: font, blockQuoteFont: font, message: nil)
        let size = self.text.update(
            transition: .immediate,
            component: AnyComponent(MultilineTextWithEntitiesComponent(
                context: context,
                animationCache: context.animationCache,
                animationRenderer: context.animationRenderer,
                placeholderColor: color.withMultipliedAlpha(0.2),
                text: .plain(string),
                maximumNumberOfLines: 1,
                enableLooping: enableAnimations
            )),
            environment: {},
            containerSize: CGSize(width: 220.0, height: 30.0)
        )
        if let textView = self.text.view {
            if textView.superview == nil {
                self.addSubview(textView)
            }
            textView.frame = CGRect(origin: CGPoint(), size: size)
        }
        return size
    }
}
