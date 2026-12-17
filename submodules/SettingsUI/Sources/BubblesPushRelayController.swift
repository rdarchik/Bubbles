import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext

/// Bubbles: Settings ▸ Bubbles ▸ Notifications: the relay address and the Bark keys (`BubblesPushRelay`).
private final class BubblesPushRelayArguments {
    let updateRelay: (String) -> Void
    let updateBarkKey: (String) -> Void
    let updateEncryptionKey: (String) -> Void
    let save: () -> Void
    let test: () -> Void
    let turnOff: () -> Void
    let openBark: () -> Void
    let dismissInput: () -> Void

    init(updateRelay: @escaping (String) -> Void, updateBarkKey: @escaping (String) -> Void, updateEncryptionKey: @escaping (String) -> Void, save: @escaping () -> Void, test: @escaping () -> Void, turnOff: @escaping () -> Void, openBark: @escaping () -> Void, dismissInput: @escaping () -> Void) {
        self.updateRelay = updateRelay
        self.updateBarkKey = updateBarkKey
        self.updateEncryptionKey = updateEncryptionKey
        self.save = save
        self.test = test
        self.turnOff = turnOff
        self.openBark = openBark
        self.dismissInput = dismissInput
    }
}

private enum BubblesPushRelaySection: Int32 {
    case status
    case keys
    case actions
}

private enum BubblesPushRelayEntryKind: Equatable {
    case header(String)
    case footer(String)
    case input(field: Int, title: String, text: String, placeholder: String, secret: Bool)
    case action(id: Int, title: String, destructive: Bool, enabled: Bool)
}

private struct BubblesPushRelayEntry: ItemListNodeEntry {
    let id: Int32
    let sectionValue: BubblesPushRelaySection
    let kind: BubblesPushRelayEntryKind

    var section: ItemListSectionId {
        return self.sectionValue.rawValue
    }

    var stableId: Int32 {
        return self.id
    }

    static func <(lhs: BubblesPushRelayEntry, rhs: BubblesPushRelayEntry) -> Bool {
        return lhs.id < rhs.id
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! BubblesPushRelayArguments
        switch self.kind {
        case let .header(text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .footer(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .input(field, title, text, placeholder, secret):
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: title), text: text, placeholder: placeholder, type: secret ? .password : .regular(capitalization: false, autocorrection: false), spacing: 12.0, clearType: .onFocus, sectionId: self.section, textUpdated: { value in
                switch field {
                case 0:
                    arguments.updateRelay(value)
                case 1:
                    arguments.updateBarkKey(value)
                default:
                    arguments.updateEncryptionKey(value)
                }
            }, action: {
                arguments.dismissInput()
            })
        case let .action(id, title, destructive, enabled):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: title, kind: destructive ? .destructive : (enabled ? .generic : .disabled), alignment: .natural, sectionId: self.section, style: .blocks, action: {
                switch id {
                case 0:
                    arguments.save()
                case 1:
                    arguments.test()
                case 2:
                    arguments.turnOff()
                default:
                    arguments.openBark()
                }
            })
        }
    }
}

private struct BubblesPushRelayState: Equatable {
    var relayURL: String
    var barkKey: String
    var encryptionKey: String
    var status: String?
    var isBusy: Bool
}

private func bubblesPushL(_ languageCode: String, _ ru: String, _ uk: String, _ en: String) -> String {
    if languageCode.hasPrefix("ru") {
        return ru
    } else if languageCode.hasPrefix("uk") {
        return uk
    } else {
        return en
    }
}

func bubblesPushRelayController(context: AccountContext) -> ViewController {
    let saved = BubblesPushRelay.configuration
    let initialState = BubblesPushRelayState(relayURL: saved?.relayURL ?? "", barkKey: saved?.barkKey ?? "", encryptionKey: saved?.encryptionKey ?? "", status: nil, isBusy: false)
    let statePromise = ValuePromise(initialState, ignoreRepeated: true)
    let stateValue = Atomic(value: initialState)
    let updateState: ((inout BubblesPushRelayState) -> Void) -> Void = { f in
        statePromise.set(stateValue.modify { state in
            var state = state
            f(&state)
            return state
        })
    }
    func lang() -> String {
        return context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    }
    func configuration() -> BubblesPushRelay.Configuration {
        let state = stateValue.with { $0 }
        return BubblesPushRelay.Configuration(relayURL: BubblesPushRelay.normalizedRelayURL(state.relayURL) ?? state.relayURL, barkKey: BubblesPushRelay.parseBarkKey(state.barkKey), encryptionKey: state.encryptionKey.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    var dismissInputImpl: (() -> Void)?

    let arguments = BubblesPushRelayArguments(updateRelay: { value in
        updateState { $0.relayURL = value; $0.status = nil }
    }, updateBarkKey: { value in
        updateState { $0.barkKey = value; $0.status = nil }
    }, updateEncryptionKey: { value in
        updateState { $0.encryptionKey = value; $0.status = nil }
    }, save: {
        dismissInputImpl?()
        let configuration = configuration()
        guard configuration.isComplete else {
            updateState { $0.status = bubblesPushL(lang(),
                "Проверьте поля: адрес реле (https://…workers.dev), ключ Bark и, если есть, ключ шифрования ровно из 32 символов.",
                "Перевірте поля: адресу реле (https://…workers.dev), ключ Bark і, якщо є, ключ шифрування рівно з 32 символів.",
                "Check the fields: the relay address (https://…workers.dev), the Bark key and, if set, an encryption key of exactly 32 characters.") }
            return
        }
        updateState { $0.isBusy = true; $0.relayURL = configuration.relayURL; $0.barkKey = configuration.barkKey }
        BubblesPushRelay.apply(context: context, configuration: configuration, completion: { error in
            updateState {
                $0.isBusy = false
                if let error {
                    $0.status = bubblesPushL(lang(), "Telegram не принял подписку: ", "Telegram не прийняв підписку: ", "Telegram refused the subscription: ") + error
                } else {
                    $0.status = bubblesPushL(lang(), "Готово: уведомления включены для всех аккаунтов на этом устройстве.", "Готово: сповіщення увімкнено для всіх акаунтів на цьому пристрої.", "Done: notifications are on for every account on this device.")
                }
            }
        })
    }, test: {
        dismissInputImpl?()
        let configuration = configuration()
        guard BubblesPushRelay.isBarkKey(configuration.barkKey) else {
            updateState { $0.status = bubblesPushL(lang(), "Сначала вставьте ключ Bark.", "Спочатку вставте ключ Bark.", "Paste the Bark key first.") }
            return
        }
        BubblesPushRelay.sendTest(configuration: configuration, title: "Bubbles", body: bubblesPushL(lang(), "Уведомления работают 🎉", "Сповіщення працюють 🎉", "Notifications work 🎉"), completion: { ok in
            updateState { $0.status = ok ? bubblesPushL(lang(), "Тест отправлен в Bark. Не пришёл — проверьте ключ и разрешите Bark уведомления.", "Тест надіслано в Bark. Не прийшов — перевірте ключ і дозвольте Bark сповіщення.", "Test sent to Bark. Nothing came? Check the key and allow Bark's notifications.") : bubblesPushL(lang(), "Bark не принял тест: проверьте ключ.", "Bark не прийняв тест: перевірте ключ.", "Bark refused the test: check the key.") }
        })
    }, turnOff: {
        dismissInputImpl?()
        updateState { $0.isBusy = true }
        BubblesPushRelay.apply(context: context, configuration: nil, completion: { _ in
            updateState {
                $0.isBusy = false
                $0.status = bubblesPushL(lang(), "Уведомления выключены.", "Сповіщення вимкнено.", "Notifications are off.")
            }
        })
    }, openBark: {
        context.sharedContext.applicationBindings.openUrl(BubblesPushRelay.barkAppStoreURL.absoluteString)
    }, dismissInput: {
        dismissInputImpl?()
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, statePromise.get())
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let lang = presentationData.strings.baseLanguageCode
        let isOn = BubblesPushRelay.configuration?.isComplete == true
        var entries: [BubblesPushRelayEntry] = []
        // Fixed ids: the Turn Off row comes and goes, and a row must never take over another kind's id.
        var nextId: Int32 = 0
        func add(_ section: BubblesPushRelaySection, _ kind: BubblesPushRelayEntryKind) {
            nextId += 1
            entries.append(BubblesPushRelayEntry(id: nextId, sectionValue: section, kind: kind))
        }
        add(.status, .header(bubblesPushL(lang, "КАК ЭТО РАБОТАЕТ", "ЯК ЦЕ ПРАЦЮЄ", "HOW IT WORKS")))
        add(.status, .action(id: 3, title: bubblesPushL(lang, "Установить Bark", "Встановити Bark", "Get Bark"), destructive: false, enabled: true))
        add(.status, .footer(bubblesPushL(lang,
            "Telegram не отправляет Apple-пуши приложениям не из App Store, поэтому Bubbles получает их через ваше реле: Telegram ▸ ваш Cloudflare Worker ▸ приложение Bark. Реле работает на вашем бесплатном аккаунте Cloudflare, ничего не хранит и не пишет логи. С ключом шифрования сервер Bark тоже не видит текст. Нажатие на уведомление открывает чат в Bubbles.",
            "Telegram не надсилає Apple-пуші застосункам не з App Store, тому Bubbles отримує їх через ваше реле: Telegram ▸ ваш Cloudflare Worker ▸ застосунок Bark. Реле працює на вашому безкоштовному акаунті Cloudflare, нічого не зберігає і не пише логів. З ключем шифрування сервер Bark теж не бачить тексту. Натискання на сповіщення відкриває чат у Bubbles.",
            "Telegram sends Apple pushes only to App Store apps, so Bubbles gets them through your relay: Telegram ▸ your Cloudflare Worker ▸ the Bark app. The relay runs on your free Cloudflare account, keeps nothing and writes no logs. With an encryption key Bark's server cannot read the text either. Tapping a notification opens the chat in Bubbles.")))

        add(.keys, .header(bubblesPushL(lang, "НАСТРОЙКА", "НАЛАШТУВАННЯ", "SETUP")))
        add(.keys, .input(field: 0, title: bubblesPushL(lang, "Реле", "Реле", "Relay"), text: state.relayURL, placeholder: "https://bubbles-push.….workers.dev", secret: false))
        add(.keys, .input(field: 1, title: bubblesPushL(lang, "Ключ Bark", "Ключ Bark", "Bark Key"), text: state.barkKey, placeholder: bubblesPushL(lang, "ключ или ссылка из Bark", "ключ або посилання з Bark", "key or link from Bark"), secret: false))
        add(.keys, .input(field: 2, title: bubblesPushL(lang, "Шифрование", "Шифрування", "Encryption"), text: state.encryptionKey, placeholder: bubblesPushL(lang, "32 символа, по желанию", "32 символи, за бажанням", "32 characters, optional"), secret: true))
        add(.keys, .footer(bubblesPushL(lang,
            "Ключ Bark — на главном экране Bark (адрес вида https://api.day.app/КЛЮЧ/…, можно вставить целиком). Шифрование: Bark ▸ Настройки ▸ Шифрование ▸ AES256, режим GCM, тот же ключ из 32 символов.",
            "Ключ Bark — на головному екрані Bark (адреса виду https://api.day.app/КЛЮЧ/…, можна вставити повністю). Шифрування: Bark ▸ Налаштування ▸ Шифрування ▸ AES256, режим GCM, той самий ключ із 32 символів.",
            "The Bark key is on Bark's main screen (an address like https://api.day.app/KEY/…; paste it whole). Encryption: Bark ▸ Settings ▸ Encryption ▸ AES256, GCM mode, the same 32-character key.")))

        add(.actions, .action(id: 0, title: isOn ? bubblesPushL(lang, "Сохранить", "Зберегти", "Save") : bubblesPushL(lang, "Включить уведомления", "Увімкнути сповіщення", "Turn On Notifications"), destructive: false, enabled: !state.isBusy))
        add(.actions, .action(id: 1, title: bubblesPushL(lang, "Отправить тест в Bark", "Надіслати тест у Bark", "Send Test to Bark"), destructive: false, enabled: !state.isBusy))
        if isOn {
            add(.actions, .action(id: 2, title: bubblesPushL(lang, "Выключить уведомления", "Вимкнути сповіщення", "Turn Off Notifications"), destructive: true, enabled: !state.isBusy))
        } else {
            nextId += 1
        }
        add(.actions, .footer(state.status ?? (isOn ? bubblesPushL(lang, "Уведомления включены.", "Сповіщення увімкнено.", "Notifications are on.") : bubblesPushL(lang, "Уведомления выключены.", "Сповіщення вимкнено.", "Notifications are off."))))

        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(bubblesPushL(lang, "Уведомления", "Сповіщення", "Notifications")), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    dismissInputImpl = { [weak controller] in
        controller?.view.endEditing(true)
    }
    return controller
}
