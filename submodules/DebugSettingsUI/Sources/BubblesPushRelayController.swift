import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext

/// Bubbles: the debug menu ▸ Notifications via Bark: the relay address and the Bark keys (`BubblesPushRelay`).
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
    case advanced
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
            return ItemListSingleLineInputItem(presentationData: presentationData, systemStyle: .glass, title: NSAttributedString(string: title, textColor: presentationData.theme.list.itemPrimaryTextColor), text: text, placeholder: placeholder, type: secret ? .password : .regular(capitalization: false, autocorrection: false), spacing: 12.0, clearType: .onFocus, sectionId: self.section, textUpdated: { value in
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
        let relay = state.relayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return BubblesPushRelay.Configuration(relayURL: relay.isEmpty ? "" : (BubblesPushRelay.normalizedRelayURL(relay) ?? relay), barkKey: BubblesPushRelay.parseBarkKey(state.barkKey), encryptionKey: state.encryptionKey.trimmingCharacters(in: .whitespacesAndNewlines))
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
                "Вставьте ключ или ссылку из Bark. В «Дополнительно» ключ шифрования должен быть ровно из 32 символов, а своё реле — адресом https://….",
                "Вставте ключ або посилання з Bark. У «Додатково» ключ шифрування має бути рівно з 32 символів, а своє реле — адресою https://….",
                "Paste the key or link from Bark. Under Advanced, an encryption key must be exactly 32 characters and a relay of your own an https://… address.") }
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
        add(.status, .header(bubblesPushL(lang, "КАК ВКЛЮЧИТЬ", "ЯК УВІМКНУТИ", "HOW TO TURN ON")))
        add(.status, .action(id: 3, title: bubblesPushL(lang, "1. Установить Bark", "1. Встановити Bark", "1. Get Bark"), destructive: false, enabled: true))
        add(.status, .footer(bubblesPushL(lang,
            "Bubbles установлен не из App Store, поэтому Telegram не может прислать ему пуш напрямую. Уведомления приходят через бесплатное приложение Bark: откройте его, разрешите уведомления и скопируйте ссылку с главного экрана. Нажатие на уведомление открывает чат в Bubbles. Пока Bubbles открыт, Bark молчит.",
            "Bubbles встановлено не з App Store, тому Telegram не може надіслати йому пуш напряму. Сповіщення приходять через безкоштовний застосунок Bark: відкрийте його, дозвольте сповіщення і скопіюйте посилання з головного екрана. Натискання на сповіщення відкриває чат у Bubbles. Поки Bubbles відкрито, Bark мовчить.",
            "Bubbles is not installed from the App Store, so Telegram cannot push to it directly. Notifications come through the free Bark app: open it, allow notifications and copy the link on its main screen. Tapping a notification opens the chat in Bubbles. While Bubbles is open, Bark stays quiet.")))

        add(.keys, .header(bubblesPushL(lang, "2. КЛЮЧ BARK", "2. КЛЮЧ BARK", "2. BARK KEY")))
        add(.keys, .input(field: 1, title: bubblesPushL(lang, "Ключ", "Ключ", "Key"), text: state.barkKey, placeholder: bubblesPushL(lang, "вставьте ссылку из Bark", "вставте посилання з Bark", "paste the link from Bark"), secret: false))

        add(.actions, .action(id: 0, title: isOn ? bubblesPushL(lang, "Сохранить", "Зберегти", "Save") : bubblesPushL(lang, "3. Включить уведомления", "3. Увімкнути сповіщення", "3. Turn On Notifications"), destructive: false, enabled: !state.isBusy))
        add(.actions, .action(id: 1, title: bubblesPushL(lang, "Отправить тест в Bark", "Надіслати тест у Bark", "Send Test to Bark"), destructive: false, enabled: !state.isBusy))
        if isOn {
            add(.actions, .action(id: 2, title: bubblesPushL(lang, "Выключить уведомления", "Вимкнути сповіщення", "Turn Off Notifications"), destructive: true, enabled: !state.isBusy))
        } else {
            nextId += 1
        }
        add(.actions, .footer(state.status ?? (isOn ? bubblesPushL(lang, "Уведомления включены.", "Сповіщення увімкнено.", "Notifications are on.") : bubblesPushL(lang, "Уведомления выключены.", "Сповіщення вимкнено.", "Notifications are off."))))

        add(.advanced, .header(bubblesPushL(lang, "ДОПОЛНИТЕЛЬНО", "ДОДАТКОВО", "ADVANCED")))
        add(.advanced, .input(field: 2, title: bubblesPushL(lang, "Шифрование", "Шифрування", "Encryption"), text: state.encryptionKey, placeholder: bubblesPushL(lang, "32 символа, по желанию", "32 символи, за бажанням", "32 characters, optional"), secret: true))
        add(.advanced, .input(field: 0, title: bubblesPushL(lang, "Реле", "Реле", "Relay"), text: state.relayURL, placeholder: bubblesPushL(lang, "реле Bubbles", "реле Bubbles", "Bubbles relay"), secret: false))
        add(.advanced, .footer(bubblesPushL(lang,
            "Пуши проходят через реле Bubbles: оно расшифровывает каждый в памяти, сразу передаёт в Bark и не хранит и не записывает; помнит только, открыт ли Bubbles, и не дольше пары минут. Шифрование: включите в Bark ▸ Настройки ▸ Шифрование AES256, режим GCM, и впишите сюда тот же ключ из 32 символов — тогда сервер Bark видит только шифр. Своё реле: разверните папку push-relay из исходников Bubbles на своём бесплатном аккаунте Cloudflare и вставьте сюда его адрес; пустое поле — реле Bubbles.",
            "Пуші проходять через реле Bubbles: воно розшифровує кожен у пам'яті, одразу передає в Bark і не зберігає й не записує; пам'ятає лише, чи відкрито Bubbles, і не довше кількох хвилин. Шифрування: увімкніть у Bark ▸ Налаштування ▸ Шифрування AES256, режим GCM, і впишіть сюди той самий ключ із 32 символів — тоді сервер Bark бачить лише шифр. Своє реле: розгорніть папку push-relay з вихідного коду Bubbles на своєму безкоштовному акаунті Cloudflare і вставте сюди його адресу; порожнє поле — реле Bubbles.",
            "Pushes pass through the Bubbles relay: it decrypts each one in memory, hands it to Bark at once, and neither keeps nor logs it; it only remembers whether Bubbles is open, for a couple of minutes at most. Encryption: turn on Bark ▸ Settings ▸ Encryption, AES256, GCM mode, and enter the same 32-character key here; Bark's server then sees only ciphertext. A relay of your own: deploy the push-relay folder of Bubbles' source on your free Cloudflare account and paste its address here; empty means the Bubbles relay.")))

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
