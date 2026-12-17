import Foundation
import SwiftSignalKit
internal import TelegramApi

/// Bubbles: a Telegram Web Push subscription (token type 10). Telegram holds no APNs key for a build that is not its
/// own, so the app subscribes to Web Push instead, with the user's own relay as the endpoint (`push-relay/`).
/// `subscription` is the Web Push JSON: `{"endpoint": …, "keys": {"p256dh": …, "auth": …}}`.
/// Completes with Telegram's error text, or nil.
func _internal_bubblesRegisterWebPush(account: Account, subscription: String) -> Signal<String?, NoError> {
    return account.network.request(Api.functions.account.registerDevice(flags: 0, tokenType: 10, token: subscription, appSandbox: .boolFalse, secret: Buffer(data: Data()), otherUids: []))
    |> map { _ -> String? in
        return nil
    }
    |> `catch` { error -> Signal<String?, NoError> in
        return .single(error.errorDescription)
    }
}

/// Emits once the server has answered, whatever the answer.
func _internal_bubblesUnregisterWebPush(account: Account, subscription: String) -> Signal<Void, NoError> {
    return account.network.request(Api.functions.account.unregisterDevice(tokenType: 10, token: subscription, otherUids: []))
    |> `catch` { _ -> Signal<Api.Bool, NoError> in
        return .single(.boolFalse)
    }
    |> map { _ -> Void in
        return Void()
    }
}
