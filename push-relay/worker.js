// Bubbles push relay: a Cloudflare Worker that runs on the user's own Cloudflare account.
//
// Telegram holds no Apple push key for Bubbles, so Bubbles subscribes to Telegram Web Push with this worker as the
// endpoint. The endpoint's path carries everything the worker needs, so it stores nothing about a push:
//   private key d (32) | public key (65) | auth secret (16) | Bark key length (1) | Bark key | Bark AES key (32, optional)
// For each push the worker decrypts Telegram's payload (RFC 8291), builds the title and text and hands them to the
// Bark app. With a Bark AES key the notification is encrypted for Bark's servers too: only the phone can read it.
// Nothing is logged or counted; no third-party service but Bark is called.
//
// While Bubbles is open it shows messages itself, so it says so here (POST /s/<the same path>, {"open": bool, "at": ms})
// and its pushes are dropped. That is the one thing kept: a time under a hash of the path, erased soon after it passes.

const BARK_PUSH = 'https://api.day.app/push';
const encoder = new TextEncoder();
// Bubbles repeats "open" every 45 seconds; if it dies without saying "closed", pushes come back after this.
const OPEN_MS = 75 * 1000;

// Sync pushes (reads, deletions, revoked sessions) are not notifications.
const SILENT = /^(READ_|MESSAGE_DELETED|MESSAGE_MUTED|SESSION_REVOKE|GEO_LIVE_PENDING|AUTH_)/;

const MEDIA = {
  ru: {
    PHOTO: '📷 Фото', PHOTOS: '📷 Фото', VIDEO: '📹 Видео', VIDEOS: '📹 Видео', ROUND: '📹 Видеосообщение',
    AUDIO: '🎤 Голосовое сообщение', DOC: '📎 Файл', DOCS: '📎 Файлы', PLAYLIST: '🎵 Музыка', GIF: 'GIF',
    STICKER: 'Стикер', CONTACT: '👤 Контакт', GEO: '📍 Геопозиция', GEOLIVE: '📍 Трансляция геопозиции',
    POLL: '📊 Опрос', QUIZ: '📊 Викторина', GAME: '🎮 Игра', INVOICE: 'Счёт', FWDS: 'Пересланные сообщения',
    MESSAGES: 'Альбом', NOTEXT: 'Сообщение', CALL: '📞 Входящий звонок', NEW: 'Новое сообщение',
  },
  uk: {
    PHOTO: '📷 Фото', PHOTOS: '📷 Фото', VIDEO: '📹 Відео', VIDEOS: '📹 Відео', ROUND: '📹 Відеоповідомлення',
    AUDIO: '🎤 Голосове повідомлення', DOC: '📎 Файл', DOCS: '📎 Файли', PLAYLIST: '🎵 Музика', GIF: 'GIF',
    STICKER: 'Стікер', CONTACT: '👤 Контакт', GEO: '📍 Геопозиція', GEOLIVE: '📍 Трансляція геопозиції',
    POLL: '📊 Опитування', QUIZ: '📊 Вікторина', GAME: '🎮 Гра', INVOICE: 'Рахунок', FWDS: 'Переслані повідомлення',
    MESSAGES: 'Альбом', NOTEXT: 'Повідомлення', CALL: '📞 Вхідний дзвінок', NEW: 'Нове повідомлення',
  },
  en: {
    PHOTO: '📷 Photo', PHOTOS: '📷 Photos', VIDEO: '📹 Video', VIDEOS: '📹 Videos', ROUND: '📹 Video message',
    AUDIO: '🎤 Voice message', DOC: '📎 File', DOCS: '📎 Files', PLAYLIST: '🎵 Music', GIF: 'GIF',
    STICKER: 'Sticker', CONTACT: '👤 Contact', GEO: '📍 Location', GEOLIVE: '📍 Live location',
    POLL: '📊 Poll', QUIZ: '📊 Quiz', GAME: '🎮 Game', INVOICE: 'Invoice', FWDS: 'Forwarded messages',
    MESSAGES: 'Album', NOTEXT: 'Message', CALL: '📞 Incoming call', NEW: 'New message',
  },
};

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === 'POST' && url.pathname.startsWith('/s/')) {
      return setPresence(request, env, url.pathname.slice(3));
    }
    if (request.method !== 'POST' || !url.pathname.startsWith('/p/')) {
      return new Response('Bubbles push relay\n');
    }
    try {
      const token = url.pathname.slice(3);
      const route = parseRoute(token);
      const language = MEDIA[url.searchParams.get('l')] ? url.searchParams.get('l') : 'en';
      const body = new Uint8Array(await request.arrayBuffer());
      const encoding = (request.headers.get('content-encoding') || 'aes128gcm').toLowerCase();
      const plain = encoding === 'aesgcm' ? await decryptAesgcm(body, request.headers, route) : await decryptAes128gcm(body, route);
      const notification = describe(JSON.parse(new TextDecoder().decode(plain)), MEDIA[language]);
      if (notification && !(await isOpen(env, token))) {
        await sendToBark(route, notification);
      }
    } catch {
      // Nothing is logged: the push is dropped.
    }
    // Always accepted: an error status could make Telegram drop the subscription.
    return new Response(null, { status: 201 });
  },
};

// Whether one device has Bubbles open: a Durable Object per subscription, so that Telegram's push, which arrives in
// another data centre than the phone's requests, sees the change at once.
export class Presence {
  constructor(state) {
    this.storage = state.storage;
  }

  async fetch(request) {
    const saved = await this.storage.get('presence');
    if (request.method !== 'POST') {
      return Response.json({ open: saved !== undefined && saved.until > Date.now() });
    }
    const { open, at } = await request.json();
    // Requests can overtake each other: an "open" sent before "closed" must not win over it.
    if (saved === undefined || at >= saved.at) {
      await this.storage.put('presence', { until: open ? Date.now() + OPEN_MS : 0, at });
      await this.storage.setAlarm(Date.now() + OPEN_MS);
    }
    return Response.json({});
  }

  async alarm() {
    await this.storage.deleteAll();
  }
}

async function presence(env, token) {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(token)));
  return env.PRESENCE.get(env.PRESENCE.idFromName(base64urlEncode(digest)));
}

async function setPresence(request, env, token) {
  try {
    parseRoute(token);
    const { open, at } = await request.json();
    if (typeof open !== 'boolean' || !Number.isFinite(at)) {
      return new Response(null, { status: 400 });
    }
    await (await presence(env, token)).fetch('https://presence/', { method: 'POST', body: JSON.stringify({ open, at }) });
    return new Response(null, { status: 204 });
  } catch {
    return new Response(null, { status: 400 });
  }
}

// When in doubt the notification is sent: an extra one is better than a lost one.
async function isOpen(env, token) {
  try {
    return (await (await (await presence(env, token)).fetch('https://presence/')).json()).open === true;
  } catch {
    return false;
  }
}

// Title, text and the chat link of a push, or null for one that shows nothing.
export function describe(data, media) {
  const key = typeof data.loc_key === 'string' ? data.loc_key : null;
  if (key === null || key === '' || SILENT.test(key)) {
    return null;
  }
  const custom = data.custom && typeof data.custom === 'object' ? data.custom : {};
  if (String(custom.schedule) === '1') {
    return null;
  }
  const args = Array.isArray(data.loc_args) ? data.loc_args.map(String) : [];
  let title = args[0];
  let author = null;
  let rest = args.slice(1);
  if (key.startsWith('CHAT_')) {
    author = args[0];
    title = args[1];
    rest = args.slice(2);
  }
  const kind = key.replace(/^(CHAT_|CHANNEL_)?(PINNED_)?MESSAGES?_/, '').replace(/^(CHAT_|CHANNEL_)?MESSAGES$/, 'MESSAGES');
  let text;
  if (kind === 'TEXT') {
    text = rest.join(' ');
  } else if (kind === 'STICKER') {
    text = [rest[0], media.STICKER].filter(Boolean).join(' ');
  } else if (kind === 'POLL' || kind === 'QUIZ') {
    text = [media[kind], rest[0]].filter(Boolean).join(': ');
  } else if (media[kind]) {
    text = media[kind];
  } else {
    text = rest.join(' ');
  }
  text = text || media.NEW;
  if (key.startsWith('PHONE_CALL_REQUEST')) {
    text = media.CALL;
  }
  if (key.startsWith('PINNED_') || key.includes('_PINNED_')) {
    text = '📌 ' + text;
  }
  const name = (title || 'Bubbles').trim() || 'Bubbles';
  const result = { title: name, body: author ? author + ': ' + text : text, group: name, url: 'bubbles://' };
  for (const [field, value] of [['channel', custom.channel_id], ['chat', custom.chat_id], ['user', custom.from_id]]) {
    if (value !== undefined && /^\d+$/.test(String(value))) {
      result.url = 'bubbles://chat?' + field + '=' + value;
      result.group = field + value;
      if (/^\d+$/.test(String(custom.msg_id))) {
        result.url += '&msg=' + custom.msg_id;
        result.id = field + value + 'm' + custom.msg_id;
      }
      break;
    }
  }
  return result;
}

async function sendToBark(route, notification) {
  const payload = { ...notification, sound: 'default', level: 'active' };
  let request;
  if (route.barkAesKey) {
    // Bark ▸ Settings ▸ Encryption: AES256, GCM, the same key; the IV comes with each push.
    const iv = randomAscii(12);
    const aesKey = await crypto.subtle.importKey('raw', route.barkAesKey, { name: 'AES-GCM' }, false, ['encrypt']);
    const sealed = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv: encoder.encode(iv) }, aesKey, encoder.encode(JSON.stringify(payload))));
    request = { device_key: route.barkKey, ciphertext: base64Encode(sealed), iv };
  } else {
    request = { device_key: route.barkKey, ...payload };
  }
  await fetch(BARK_PUSH, {
    method: 'POST',
    headers: { 'content-type': 'application/json; charset=utf-8' },
    body: JSON.stringify(request),
  });
}

export function parseRoute(token) {
  const blob = base64urlDecode(token);
  if (blob.length < 32 + 65 + 16 + 1) {
    throw new Error('short route');
  }
  const d = blob.slice(0, 32);
  const publicKey = blob.slice(32, 97);
  const auth = blob.slice(97, 113);
  const barkKeyLength = blob[113];
  const barkKey = new TextDecoder().decode(blob.slice(114, 114 + barkKeyLength));
  const rest = blob.slice(114 + barkKeyLength);
  if (!/^[A-Za-z0-9]{8,64}$/.test(barkKey) || (rest.length !== 0 && rest.length !== 32)) {
    throw new Error('bad route');
  }
  return { d, publicKey, auth, barkKey, barkAesKey: rest.length === 32 ? rest : null };
}

async function decryptAes128gcm(body, route) {
  const salt = body.slice(0, 16);
  const recordSize = new DataView(body.buffer, body.byteOffset + 16, 4).getUint32(0);
  const idLength = body[20];
  const senderKey = body.slice(21, 21 + idLength);
  const ciphertext = body.slice(21 + idLength);
  const ecdh = await sharedSecret(route, senderKey);
  const ikm = await hkdfExpand(await hmac(route.auth, ecdh), concat(encoder.encode('WebPush: info\0'), route.publicKey, senderKey), 32);
  const prk = await hmac(salt, ikm);
  const key = await hkdfExpand(prk, encoder.encode('Content-Encoding: aes128gcm\0'), 16);
  const nonce = await hkdfExpand(prk, encoder.encode('Content-Encoding: nonce\0'), 12);
  const chunks = [];
  for (let offset = 0, sequence = 0; offset < ciphertext.length; offset += recordSize, sequence++) {
    const record = await aesGcmDecrypt(key, recordNonce(nonce, sequence), ciphertext.slice(offset, offset + recordSize));
    // A record ends with a delimiter (2, or 1 in the last one) and optional zero padding.
    let end = record.length - 1;
    while (end >= 0 && record[end] === 0) {
      end--;
    }
    chunks.push(record.slice(0, Math.max(end, 0)));
  }
  return concat(...chunks);
}

async function decryptAesgcm(body, headers, route) {
  const salt = base64urlDecode(headerParameter(headers.get('encryption'), 'salt'));
  const senderKey = base64urlDecode(headerParameter(headers.get('crypto-key'), 'dh'));
  const ecdh = await sharedSecret(route, senderKey);
  const prk = await hkdfExpand(await hmac(route.auth, ecdh), encoder.encode('Content-Encoding: auth\0'), 32);
  const context = concat(encoder.encode('P-256\0'), uint16(route.publicKey.length), route.publicKey, uint16(senderKey.length), senderKey);
  const saltedPrk = await hmac(salt, prk);
  const key = await hkdfExpand(saltedPrk, concat(encoder.encode('Content-Encoding: aesgcm\0'), context), 16);
  const nonce = await hkdfExpand(saltedPrk, concat(encoder.encode('Content-Encoding: nonce\0'), context), 12);
  const record = await aesGcmDecrypt(key, nonce, body);
  const padding = (record[0] << 8) | record[1];
  return record.slice(2 + padding);
}

async function sharedSecret(route, senderKey) {
  const jwk = {
    kty: 'EC', crv: 'P-256', ext: true,
    d: base64urlEncode(route.d),
    x: base64urlEncode(route.publicKey.slice(1, 33)),
    y: base64urlEncode(route.publicKey.slice(33, 65)),
  };
  const privateKey = await crypto.subtle.importKey('jwk', jwk, { name: 'ECDH', namedCurve: 'P-256' }, false, ['deriveBits']);
  const publicKey = await crypto.subtle.importKey('raw', senderKey, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: publicKey }, privateKey, 256));
}

async function hmac(key, data) {
  const hmacKey = await crypto.subtle.importKey('raw', key, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return new Uint8Array(await crypto.subtle.sign('HMAC', hmacKey, data));
}

async function hkdfExpand(prk, info, length) {
  return (await hmac(prk, concat(info, new Uint8Array([1])))).slice(0, length);
}

async function aesGcmDecrypt(key, nonce, data) {
  const aesKey = await crypto.subtle.importKey('raw', key, { name: 'AES-GCM' }, false, ['decrypt']);
  return new Uint8Array(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: nonce }, aesKey, data));
}

function recordNonce(nonce, sequence) {
  const result = nonce.slice();
  for (let i = 0; i < 6; i++) {
    result[11 - i] ^= Math.floor(sequence / 2 ** (8 * i)) & 0xff;
  }
  return result;
}

function headerParameter(header, name) {
  for (const part of (header || '').split(/[;,]/)) {
    const [key, value] = part.trim().split('=');
    if (key === name && value) {
      return value.replace(/"/g, '');
    }
  }
  throw new Error('missing ' + name);
}

function randomAscii(length) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const bytes = crypto.getRandomValues(new Uint8Array(length));
  return Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join('');
}

function uint16(value) {
  return new Uint8Array([value >> 8, value & 0xff]);
}

function concat(...parts) {
  const result = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let offset = 0;
  for (const part of parts) {
    result.set(part, offset);
    offset += part.length;
  }
  return result;
}

function base64Encode(bytes) {
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary);
}

export function base64urlDecode(text) {
  const base64 = text.replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(text.length / 4) * 4, '=');
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}

export function base64urlEncode(bytes) {
  return base64Encode(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
