// Local check of the relay: a push encrypted as Telegram does (RFC 8291, aes128gcm) goes in, the Bark request
// comes out (fetch is replaced, nothing leaves the machine). Run: node test.mjs
import worker, { Presence, base64urlEncode } from './worker.js';
import assert from 'node:assert';

const subtle = crypto.subtle;
const enc = new TextEncoder();
const concat = (...p) => { const r = new Uint8Array(p.reduce((s, x) => s + x.length, 0)); let o = 0; for (const x of p) { r.set(x, o); o += x.length; } return r; };
const hmac = async (k, d) => new Uint8Array(await subtle.sign('HMAC', await subtle.importKey('raw', k, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']), d));
const hkdf = async (prk, info, n) => (await hmac(prk, concat(info, new Uint8Array([1])))).slice(0, n);

// The device's subscription keys.
const device = await subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']);
const devicePublic = new Uint8Array(await subtle.exportKey('raw', device.publicKey));
const deviceD = Uint8Array.from(atob((await subtle.exportKey('jwk', device.privateKey)).d.replace(/-/g, '+').replace(/_/g, '/') + '='), c => c.charCodeAt(0));
const auth = crypto.getRandomValues(new Uint8Array(16));

async function encryptPush(plain) {
  const sender = await subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']);
  const senderPublic = new Uint8Array(await subtle.exportKey('raw', sender.publicKey));
  const ecdh = new Uint8Array(await subtle.deriveBits({ name: 'ECDH', public: device.publicKey }, sender.privateKey, 256));
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const ikm = await hkdf(await hmac(auth, ecdh), concat(enc.encode('WebPush: info\0'), devicePublic, senderPublic), 32);
  const prk = await hmac(salt, ikm);
  const key = await hkdf(prk, enc.encode('Content-Encoding: aes128gcm\0'), 16);
  const nonce = await hkdf(prk, enc.encode('Content-Encoding: nonce\0'), 12);
  const record = concat(enc.encode(plain), new Uint8Array([2]), new Uint8Array(5));
  const sealed = new Uint8Array(await subtle.encrypt({ name: 'AES-GCM', iv: nonce }, await subtle.importKey('raw', key, 'AES-GCM', false, ['encrypt']), record));
  const rs = new Uint8Array(4); new DataView(rs.buffer).setUint32(0, 4096);
  return concat(salt, rs, new Uint8Array([senderPublic.length]), senderPublic, sealed);
}

const sent = [];
globalThis.fetch = async (url, init) => { sent.push({ url, body: JSON.parse(init.body) }); return new Response('{}'); };

// Cloudflare's Durable Objects, in memory.
const objects = new Map();
const env = { PRESENCE: { idFromName: (name) => name, get(id) {
  if (!objects.has(id)) {
    const values = new Map();
    const storage = { get: async (k) => values.get(k), put: async (k, v) => void values.set(k, v), setAlarm: async () => {}, deleteAll: async () => values.clear() };
    objects.set(id, new Presence({ storage }));
  }
  return { fetch: (url, init) => objects.get(id).fetch(new Request(url, init)) };
} } };

async function push(payload, aesKey, pushEnv = env) {
  const bark = enc.encode('TestBarkKey123');
  const route = concat(deviceD, devicePublic, auth, new Uint8Array([bark.length]), bark, aesKey || new Uint8Array());
  const request = new Request('https://relay.example/p/' + base64urlEncode(route) + '?l=ru', { method: 'POST', body: await encryptPush(JSON.stringify(payload)) });
  const response = await worker.fetch(request, pushEnv);
  assert.equal(response.status, 201);
}

// A private message, a group message, a photo, a read sync (silent).
await push({ loc_key: 'MESSAGE_TEXT', loc_args: ['Тимофей', 'привет'], custom: { from_id: '42', msg_id: '7' } });
await push({ loc_key: 'CHAT_MESSAGE_TEXT', loc_args: ['Аня', 'Bubbles Chat', 'кто тут'], custom: { chat_id: '99', msg_id: '8' } });
await push({ loc_key: 'MESSAGE_PHOTO', loc_args: ['Тимофей'], custom: { from_id: '42', msg_id: '9' } });
await push({ loc_key: 'READ_HISTORY', loc_args: [], custom: { from_id: '42', max_id: '9' } });
assert.equal(sent.length, 3);
assert.deepEqual([sent[0].body.title, sent[0].body.body, sent[0].body.url], ['Тимофей', 'привет', 'bubbles://chat?user=42&msg=7']);
assert.deepEqual([sent[1].body.title, sent[1].body.body, sent[1].body.url], ['Bubbles Chat', 'Аня: кто тут', 'bubbles://chat?chat=99&msg=8']);
assert.equal(sent[2].body.body, '📷 Фото');

// Encrypted for Bark: Bark's servers see only the ciphertext; the phone's key opens it.
const aesKey = enc.encode('abcdefghijklmnopqrstuvwxyz012345');
await push({ loc_key: 'MESSAGE_TEXT', loc_args: ['Тимофей', 'секрет'], custom: { from_id: '42', msg_id: '10' } }, aesKey);
const sealed = sent[3].body;
assert.equal(sealed.title, undefined);
assert.equal(sealed.body, undefined);
const opened = await subtle.decrypt({ name: 'AES-GCM', iv: enc.encode(sealed.iv) }, await subtle.importKey('raw', aesKey, 'AES-GCM', false, ['decrypt']), Uint8Array.from(atob(sealed.ciphertext), c => c.charCodeAt(0)));
assert.equal(JSON.parse(new TextDecoder().decode(opened)).body, 'секрет');

// While Bubbles is open nothing goes to Bark; closed, or silent for too long, it does again.
const testBark = enc.encode('TestBarkKey123');
const token = base64urlEncode(concat(deviceD, devicePublic, auth, new Uint8Array([testBark.length]), testBark));
const presence = async (body, path = token) => (await worker.fetch(new Request('https://relay.example/s/' + path, { method: 'POST', body: JSON.stringify(body) }), env)).status;
const arrives = async (pushEnv) => { const before = sent.length; await push({ loc_key: 'MESSAGE_TEXT', loc_args: ['Тимофей', 'ау'], custom: { from_id: '42', msg_id: '11' } }, undefined, pushEnv); return sent.length > before; };
const now = Date.now();
assert.equal(await presence({ open: true, at: now }), 204);
assert.equal(await arrives(), false);
assert.equal(await presence({ open: false, at: now + 2 }), 204);
assert.equal(await arrives(), true);
await presence({ open: true, at: now + 1 }); // overtaken by "closed"
assert.equal(await arrives(), true);
await presence({ open: true, at: now + 3 });
assert.equal(await arrives(), false);
const realNow = Date.now;
Date.now = () => realNow() + 76 * 1000;
assert.equal(await arrives(), true);
Date.now = realNow;
assert.equal(await arrives({}), true); // presence unavailable: better an extra notification
assert.equal(await presence({ open: 'yes', at: now }), 400);
assert.equal(await presence({ open: true, at: now }, 'abc'), 400);
console.log('relay ok:', sent.map(s => s.body.title || '(encrypted)').join(', '));
