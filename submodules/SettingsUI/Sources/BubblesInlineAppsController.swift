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
import PromptUI

/// Bubbles: Settings ▸ Bubbles ▸ Apps in the "+" menu (`BubblesInlineApps`): inline bots, dragged into order by their
/// grips, removed with a tap, added by username.
private func bubblesAppsL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    return BubblesChatLock.localized(languageCode, ru, uk, en)
}

private final class BubblesInlineAppsArguments {
    let remove: (String) -> Void
    let add: () -> Void
    let reset: () -> Void

    init(remove: @escaping (String) -> Void, add: @escaping () -> Void, reset: @escaping () -> Void) {
        self.remove = remove
        self.add = add
        self.reset = reset
    }
}

private enum BubblesInlineAppsStableId: Hashable {
    case header
    case app(String)
    case footer
    case add
    case reset
}

private enum BubblesInlineAppsEntry: ItemListNodeEntry {
    case header(String)
    case app(Int, String, String)
    case footer(String)
    case add(String)
    case reset(String)

    var section: ItemListSectionId {
        switch self {
        case .header, .app, .footer:
            return 0
        case .add:
            return 1
        case .reset:
            return 2
        }
    }

    var stableId: BubblesInlineAppsStableId {
        switch self {
        case .header:
            return .header
        case let .app(_, value, _):
            return .app(value)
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
        case let .app(index, _, _):
            return 1 + index
        case .footer:
            return 1000
        case .add:
            return 1001
        case .reset:
            return 1002
        }
    }

    static func <(lhs: BubblesInlineAppsEntry, rhs: BubblesInlineAppsEntry) -> Bool {
        return lhs.order < rhs.order
    }

    var appUsername: String? {
        if case let .app(_, value, _) = self {
            return value
        }
        return nil
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesInlineAppsArguments
        switch self {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .app(_, value, title):
            return BubblesReorderableListItem(presentationData: presentationData, systemStyle: .glass, title: title, label: "@" + value, sectionId: self.section, action: {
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

private func bubblesInlineAppsChanges() -> Signal<Void, NoError> {
    return Signal { subscriber in
        subscriber.putNext(Void())
        let observer = NotificationCenter.default.addObserver(forName: BubblesInlineApps.didChangeNotification, object: nil, queue: .main, using: { _ in
            subscriber.putNext(Void())
        })
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

private enum BubblesInlineAppLookup {
    case found(BubblesInlineApp)
    case notInline
    case notFound
}

/// Only a bot with inline mode can be called from the field.
private func bubblesLookUpInlineApp(context: AccountContext, username: String) -> Signal<BubblesInlineAppLookup, NoError> {
    return context.engine.peers.resolvePeerByName(name: username, referrer: nil)
    |> mapToSignal { result -> Signal<BubblesInlineAppLookup, NoError> in
        guard case let .result(peer) = result else {
            return .complete()
        }
        guard let peer else {
            return .single(.notFound)
        }
        guard case let .user(user) = peer, user.botInfo?.inlinePlaceholder != nil else {
            return .single(.notInline)
        }
        return .single(.found(BubblesInlineApp(username: username, title: peer.compactDisplayTitle)))
    }
    |> take(1)
}

func bubblesInlineAppsController(context: AccountContext) -> ViewController {
    // The order a drag in progress gives the rows, shown until the finger lifts; then stored once.
    var draggedOrder: [String]?
    let dragRevision = ValuePromise<Int>(0, ignoreRepeated: false)
    var dragCounter = 0
    var removeImpl: ((String) -> Void)?
    var addImpl: (() -> Void)?
    let lookupDisposable = MetaDisposable()

    let arguments = BubblesInlineAppsArguments(remove: { value in
        removeImpl?(value)
    }, add: {
        addImpl?()
    }, reset: {
        BubblesInlineApps.reset()
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, bubblesInlineAppsChanges(), dragRevision.get())
    |> map { presentationData, _, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        var list = BubblesInlineApps.list
        if let draggedOrder {
            let dragged = draggedOrder.compactMap { username in list.first(where: { $0.username == username }) }
            if dragged.count == list.count {
                list = dragged
            }
        }
        var entries: [BubblesInlineAppsEntry] = []
        entries.append(.header(bubblesAppsL(lang, "ПРИЛОЖЕНИЯ", "ЗАСТОСУНКИ", "APPS")))
        for (index, app) in list.enumerated() {
            entries.append(.app(index, app.username, app.displayTitle(languageCode: lang)))
        }
        entries.append(.footer(list.isEmpty ? bubblesAppsL(lang,
            "Приложений нет: в меню «+» останутся только его собственные пункты.",
            "Застосунків немає: у меню «+» залишаться лише його власні пункти.",
            "No apps: the + menu shows only its own items.") : bubblesAppsL(lang,
            "Это боты, которые работают прямо в поле ввода. Выберите приложение в меню «+» и напишите, что искать. Запрос получает сам бот. Перетащите за ≡, чтобы поменять порядок; нажмите, чтобы убрать.",
            "Це боти, які працюють просто в полі введення. Виберіть застосунок у меню «+» і напишіть, що шукати. Запит отримує сам бот. Перетягніть за ≡, щоб змінити порядок; натисніть, щоб прибрати.",
            "These are bots that work right in the message field. Pick an app in the + menu and type what to look for. The bot itself receives what you type. Drag by ≡ to reorder; tap to remove.")))
        if list.count < BubblesInlineApps.maxCount {
            entries.append(.add(bubblesAppsL(lang, "Добавить по @имени", "Додати за @іменем", "Add by @username")))
        }
        if !BubblesInlineApps.isDefault {
            entries.append(.reset(bubblesAppsL(lang, "Сбросить", "Скинути", "Reset")))
        }
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesAppsL(lang, "Приложения в «+»", "Застосунки в «+»", "Apps in + Menu")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }
    |> afterDisposed {
        lookupDisposable.dispose()
    }

    let controller = ItemListController(context: context, state: signal)
    controller.setReorderEntry({ (fromIndex: Int, toIndex: Int, entries: [BubblesInlineAppsEntry]) -> Signal<Bool, NoError> in
        guard fromIndex >= 0, fromIndex < entries.count, toIndex >= 0, toIndex < entries.count, entries[fromIndex].appUsername != nil else {
            return .single(false)
        }
        let current = entries.compactMap { $0.appUsername }
        var moved = entries
        let entry = moved.remove(at: fromIndex)
        moved.insert(entry, at: toIndex)
        let updated = moved.compactMap { $0.appUsername }
        if updated == current {
            return .single(false)
        }
        draggedOrder = updated
        dragCounter += 1
        dragRevision.set(dragCounter)
        return .single(true)
    })
    controller.setReorderCompleted({ (_: [BubblesInlineAppsEntry]) -> Void in
        guard let order = draggedOrder else {
            return
        }
        draggedOrder = nil
        let list = BubblesInlineApps.list
        BubblesInlineApps.list = order.compactMap { username in list.first(where: { $0.username == username }) }
    })

    let showMessage: (String) -> Void = { [weak controller] text in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        controller?.present(textAlertController(context: context, title: nil, text: text, actions: [
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
        ]), in: .window(.root))
    }

    removeImpl = { [weak controller] value in
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        controller?.present(textAlertController(context: context, title: nil, text: bubblesAppsL(lang, "Убрать @\(value) из меню «+»?", "Прибрати @\(value) з меню «+»?", "Remove @\(value) from the + menu?"), actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Common_Cancel, action: {}),
            TextAlertAction(type: .destructiveAction, title: bubblesAppsL(lang, "Убрать", "Прибрати", "Remove"), action: {
                BubblesInlineApps.list = BubblesInlineApps.list.filter { $0.username != value }
            })
        ]), in: .window(.root))
    }
    addImpl = { [weak controller] in
        let lang = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        controller?.present(promptController(context: context, text: bubblesAppsL(lang, "Новое приложение", "Новий застосунок", "New App"), titleFont: .bold, subtitle: bubblesAppsL(lang, "Имя бота, который вызывают через @ в поле ввода.", "Ім'я бота, якого викликають через @ у полі введення.", "The username of a bot that is called with @ in the message field."), value: nil, placeholder: "@pic", characterLimit: 64, apply: { value in
            guard let value, !value.isEmpty else {
                return
            }
            guard let username = BubblesInlineApps.username(from: value) else {
                showMessage(bubblesAppsL(lang, "Это не похоже на имя бота.", "Це не схоже на ім'я бота.", "This does not look like a bot's username."))
                return
            }
            if BubblesInlineApps.list.contains(where: { $0.username == username }) {
                showMessage(bubblesAppsL(lang, "@\(username) уже в меню.", "@\(username) уже в меню.", "@\(username) is already in the menu."))
                return
            }
            if let preset = BubblesInlineApps.defaults.first(where: { $0.username == username }) {
                BubblesInlineApps.list.append(preset)
                return
            }
            lookupDisposable.set((bubblesLookUpInlineApp(context: context, username: username)
            |> deliverOnMainQueue).start(next: { result in
                switch result {
                case let .found(app):
                    if !BubblesInlineApps.list.contains(where: { $0.username == app.username }) {
                        BubblesInlineApps.list.append(app)
                    }
                case .notInline:
                    showMessage(bubblesAppsL(lang, "@\(username) не работает в поле ввода: у него нет режима вызова через @.", "@\(username) не працює в полі введення: у нього немає режиму виклику через @.", "@\(username) does not work in the message field: it has no inline mode."))
                case .notFound:
                    showMessage(bubblesAppsL(lang, "@\(username) не найден.", "@\(username) не знайдено.", "@\(username) was not found."))
                }
            }))
        }), in: .window(.root))
    }
    return controller
}
