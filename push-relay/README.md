# Bubbles push relay

Notifications for a Bubbles build that is not from the App Store. Telegram sends Apple pushes only to its own apps and
App Store apps with their own key, so Bubbles subscribes to **Telegram Web Push** with this relay as the endpoint:

```
Telegram ──Web Push (encrypted)──▶ your Cloudflare Worker ──▶ Bark server ──APNs──▶ Bark app ──tap──▶ bubbles://chat?…
```

- Bubbles uses its own relay by default (`https://bubbles-push.rdarchik.workers.dev`, `BubblesPushRelay.defaultRelayURL`),
  so a user only installs Bark and pastes its key. Settings ▸ Advanced ▸ Relay takes a relay of one's own, deployed
  from this folder to one's own free Cloudflare account (the steps below), for anyone who wants no one else's server
  in the path.
- While Bubbles is open it shows messages itself, so Bark stays quiet: the app tells the relay every 45 seconds that it
  is open, and at once when it goes to the background. If it dies while open, notifications come back within 75 seconds.
- It keeps nothing about messages and writes no logs (`[observability] enabled = false`). The one thing it stores is the
  time until which Bubbles counts as open, under a hash of the address, erased within 75 seconds of the last change. Everything it needs (this device's
  subscription keys and the Bark key) is in the address Telegram calls, which only Telegram and your phone know.
- With Bark's **encryption key** set, Bark's server also sees only ciphertext: only the phone can read the text.

## Deploying a relay (the Bubbles one, or your own: once, about 10 minutes, free)

1. Install **Bark** from the App Store on the iPhone and allow its notifications. Its main screen shows an address
   like `https://api.day.app/KEY/…`: that is the Bark key.
2. Optional but recommended: Bark ▸ Settings ▸ Encryption ▸ **AES256**, mode **GCM**, and a key of exactly
   32 characters. Copy the key; the IV field can stay empty (the relay sends one with every push).
3. On a Mac with Node.js: create a free account at cloudflare.com, then in this folder:

   ```sh
   npx wrangler login
   npx wrangler deploy
   ```

   `wrangler deploy` prints the relay address, `https://bubbles-push.<your-subdomain>.workers.dev`.
4. In Bubbles: tap the Settings tab ten times ▸ Notifications via Bark. Paste the Bark key (or the whole Bark link); under
   Advanced, your relay's address and the encryption key. Then **Turn On Notifications**. **Send Test to Bark** checks
   Bark alone.

Cloudflare's free plan allows 100,000 requests a day; one message is one request to the worker and one to its
Durable Object, and an open Bubbles makes 80 an hour.

## Check locally

`node test.mjs` encrypts pushes the way Telegram does, runs them through the worker and checks the Bark requests
(nothing leaves the machine).

## Limits of this stub

- Notifications come from the Bark app (its icon), not from Bubbles; a tap opens the chat in Bubbles.
- Bubbles does not need to be running. When it is opened it registers the subscription again (at most twice a day),
  in case Telegram dropped it.
- The App Store build will use Bubbles' own APNs key and a Notification Service Extension instead.
