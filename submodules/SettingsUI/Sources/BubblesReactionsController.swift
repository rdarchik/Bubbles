import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext

/// Bubbles: Settings ▸ Bubbles ▸ Reactions, the reactions a message's long-press row leads with
/// (`BubblesTapbackReactions`): dragged into order by their grips, removed with a tap, added from Telegram's reactions.
/// After Ghostgram's "custom recent reactions" editor.
private func bubblesReactionsL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    return BubblesChatLock.localized(languageCode, ru, uk, en)
}

private final class BubblesReactionsArguments {
    let remove: (String) -> Void
    let add: () -> Void
    let reset: () -> Void

    init(remove: @escaping (String) -> Void, add: @escaping () -> Void, reset: @escaping () -> Void) {
        self.remove = remove
        self.add = add
        self.reset = reset
    }
}

private enum BubblesReactionsStableId: Hashable {
    case header
    case reaction(String)
    case footer
    case add
    case reset
}

private enum BubblesReactionsEntry: ItemListNodeEntry {
    case header(String)
    case reaction(Int, String, String)
    case footer(String)
    case add(String)
    case reset(String)

    var section: ItemListSectionId {
        switch self {
        case .header, .reaction, .footer:
            return 0
        case .add:
            return 1
        case .reset:
            return 2
        }
    }

    var stableId: BubblesReactionsStableId {
        switch self {
        case .header:
            return .header
        case let .reaction(_, value, _):
            return .reaction(value)
        case .footer:
            return .footer
        case .add:
            return .add
        case .reset:
            return .reset
        }
    }

    private var order: Int {
        switch self {
        case .header:
            return 0
        case let .reaction(index, _, _):
            return 1 + index
        case .footer:
            return 1000
        case .add:
            return 1001
        case .reset:
            return 1002
        }
    }

    static func <(lhs: BubblesReactionsEntry, rhs: BubblesReactionsEntry) -> Bool {
        return lhs.order < rhs.order
    }

    var reactionValue: String? {
        if case let .reaction(_, value, _) = self {
            return value
        }
        return nil
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesReactionsArguments
        switch self {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .reaction(_, value, title):
            return BubblesReorderableListItem(presentationData: presentationData, systemStyle: .glass, title: "\(value)   \(title)", label: "", sectionId: self.section, action: {
                arguments.remove(value)
            })
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .add(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.add()
            })
        case let .reset(title):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: .destructive, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.reset()
            })
        }
    }
}

/// Telegram's builtin reactions with their names (enabled ones only).
private func bubblesAvailableReactionTitles(context: AccountContext) -> Signal<[(value: String, title: String)], NoError> {
    return context.engine.stickers.availableReactions()
    |> map { available -> [(value: String, title: String)] in
        guard let available else {
            return []
        }
        var result: [(value: String, title: String)] = []
        for reaction in available.reactions where reaction.isEnabled {
            if case let .builtin(value) = reaction.value {
                result.append((BubblesTapbackReactions.normalized(value), reaction.title))
            }
        }
        return result
    }
}

private func bubblesReactionChanges() -> Signal<Void, NoError> {
    return Signal { subscriber in
        subscriber.putNext(Void())
        let observer = NotificationCenter.default.addObserver(forName: BubblesTapbackReactions.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

func bubblesReactionsController(context: AccountContext) -> ViewController {
    // The order a drag in progress gives the rows, shown until the finger lifts; then stored once.
    var draggedOrder: [String]?
    let dragRevision = ValuePromise<Int>(0, ignoreRepeated: false)
    var dragCounter = 0
    var removeImpl: ((String) -> Void)?
    var addImpl: (() -> Void)?
    var resetImpl: (() -> Void)?

    let arguments = BubblesReactionsArguments(remove: { value in
        removeImpl?(value)
    }, add: {
        addImpl?()
    }, reset: {
        resetImpl?()
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, bubblesAvailableReactionTitles(context: context), bubblesReactionChanges(), dragRevision.get())
    |> map { presentationData, available, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        var list = BubblesTapbackReactions.list
        if let draggedOrder, Set(draggedOrder) == Set(list), draggedOrder.count == list.count {
            list = draggedOrder
        }
        var titles: [String: String] = [:]
        for item in available {
            titles[item.value] = item.title
        }
        var entries: [BubblesReactionsEntry] = []
        entries.append(.header(bubblesReactionsL(lang, "РЕАКЦИИ", "РЕАКЦІЇ", "REACTIONS")))
        for (index, value) in list.enumerated() {
            entries.append(.reaction(index, value, titles[value] ?? ""))
        }
        entries.append(.footer(list.isEmpty ? bubblesReactionsL(lang,
            "Реакций нет: строка покажет реакции Telegram.",
            "Реакцій немає: рядок покаже реакції Telegram.",
            "No reactions: the row shows Telegram's own.") : bubblesReactionsL(lang,
            "Эти реакции идут первыми, когда вы удерживаете сообщение, остальные — за стрелкой. Перетащите реакцию за ≡, чтобы поменять порядок; нажмите, чтобы убрать.",
            "Ці реакції йдуть першими, коли ви утримуєте повідомлення, решта — за стрілкою. Перетягніть реакцію за ≡, щоб змінити порядок; натисніть, щоб прибрати.",
            "These reactions come first when you hold a message; the rest are behind the arrow. Drag a reaction by ≡ to reorder it; tap it to remove it.")))
        if list.count < BubblesTapbackReactions.maxCount {
            entries.append(.add(bubblesReactionsL(lang, "Добавить реакцию", "Додати реакцію", "Add Reaction")))
        }
        if !BubblesTapbackReactions.isDefault {
            entries.append(.reset(bubblesReactionsL(lang, "Сбросить", "Скинути", "Reset")))
        }
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesReactionsL(lang, "Реакции", "Реакції", "Reactions")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.setReorderEntry({ (fromIndex: Int, toIndex: Int, entries: [BubblesReactionsEntry]) -> Signal<Bool, NoError> in
        guard fromIndex >= 0, fromIndex < entries.count, toIndex >= 0, toIndex < entries.count, entries[fromIndex].reactionValue != nil else {
            return .single(false)
        }
        let current = entries.compactMap { $0.reactionValue }
        var moved = entries
        let entry = moved.remove(at: fromIndex)
        moved.insert(entry, at: toIndex)
        let updated = moved.compactMap { $0.reactionValue }
        if updated == current {
            return .single(false)
        }
        draggedOrder = updated
        dragCounter += 1
        dragRevision.set(dragCounter)
        return .single(true)
    })
    controller.setReorderCompleted({ (_: [BubblesReactionsEntry]) -> Void in
        guard let order = draggedOrder else {
            return
        }
        draggedOrder = nil
        BubblesTapbackReactions.list = order
    })

    removeImpl = { [weak controller] value in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        controller?.present(textAlertController(context: context, title: nil, text: bubblesReactionsL(lang, "Убрать \(value) из реакций?", "Прибрати \(value) з реакцій?", "Remove \(value) from the reactions?"), actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .destructiveAction, title: bubblesReactionsL(lang, "Убрать", "Прибрати", "Remove"), action: {
                BubblesTapbackReactions.list = BubblesTapbackReactions.list.filter { $0 != value }
            })
        ]), in: .window(.root))
    }
    addImpl = { [weak controller] in
        controller?.push(bubblesReactionPickerController(context: context))
    }
    resetImpl = {
        BubblesTapbackReactions.reset()
    }
    return controller
}

private enum BubblesReactionPickerEntry: ItemListNodeEntry {
    case reaction(Int, String, String, Bool)
    case footer(String)

    var section: ItemListSectionId {
        return 0
    }

    var stableId: Int {
        switch self {
        case let .reaction(index, _, _, _):
            return index
        case .footer:
            return Int.max
        }
    }

    static func <(lhs: BubblesReactionPickerEntry, rhs: BubblesReactionPickerEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let toggle = arguments as! (String) -> Void
        switch self {
        case let .reaction(_, value, title, checked):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: "\(value)   \(title)", style: .right, checked: checked, zeroSeparatorInsets: false, sectionId: self.section, action: {
                toggle(value)
            })
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

/// Telegram's reactions with a check on the chosen ones; a tap adds the reaction at the end or takes it out.
private func bubblesReactionPickerController(context: AccountContext) -> ViewController {
    let toggle: (String) -> Void = { value in
        var list = BubblesTapbackReactions.list
        if let index = list.firstIndex(of: value) {
            list.remove(at: index)
        } else if list.count < BubblesTapbackReactions.maxCount {
            list.append(value)
        }
        BubblesTapbackReactions.list = list
    }
    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, bubblesAvailableReactionTitles(context: context), bubblesReactionChanges())
    |> map { presentationData, available, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let chosen = Set(BubblesTapbackReactions.list)
        var entries: [BubblesReactionPickerEntry] = []
        for (index, item) in available.enumerated() {
            entries.append(.reaction(index, item.value, item.title, chosen.contains(item.value)))
        }
        entries.append(.footer(bubblesReactionsL(lang,
            "Не больше \(BubblesTapbackReactions.maxCount). В чатах, где реакция запрещена, её не будет.",
            "Не більше \(BubblesTapbackReactions.maxCount). У чатах, де реакцію заборонено, її не буде.",
            "Up to \(BubblesTapbackReactions.maxCount). A reaction a chat does not allow is left out there.")))
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesReactionsL(lang, "Добавить реакцию", "Додати реакцію", "Add Reaction")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, toggle as Any))
    }
    return ItemListController(context: context, state: signal)
}
