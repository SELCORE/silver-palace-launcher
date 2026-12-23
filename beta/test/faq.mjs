// node beta/test/faq.mjs: the faq post and its menus against a fake discord + kv
import fs from "node:fs"; import assert from "node:assert/strict"; import { generateKeyPairSync, sign } from "node:crypto";
const FAQ = JSON.parse(fs.readFileSync(new URL("../faq.json", import.meta.url), "utf8"));
const src = fs.readFileSync(new URL("../worker.js", import.meta.url), "utf8")
  .replace(/import RULES from .*/, "const RULES = {};").replace(/import FAQ from .*/, `const FAQ = ${JSON.stringify(FAQ)};`);
const w = (await import("data:text/javascript;base64," + Buffer.from(src).toString("base64"))).default;
const CH = "1582001758786420797", { publicKey, privateKey } = generateKeyPairSync("ed25519");
const pub = publicKey.export({ format: "der", type: "spki" }).subarray(-32).toString("hex");
let kv, calls, type, deny;
const env = { DISCORD_TOKEN: "x", DISCORD_PUBLIC_KEY: pub, BETA: { get: async () => null },
  CODES: { get: async (k, j) => { const v = kv.get(k); return v == null ? null : j ? JSON.parse(v) : v; }, put: async (k, v) => void kv.set(k, v), list: async () => ({ keys: [], list_complete: true }) } };
const okMessage = (m) => {   // discord's own limits
  assert.ok(m.components.length <= 5);
  for (const e of m.embeds) { assert.ok(e.title.length <= 256); assert.ok(e.description.length <= 4096); }
  for (const r of m.components) { const s = r.components[0]; assert.ok(s.custom_id.length <= 100 && s.placeholder.length <= 150);
    assert.ok(s.options.length >= 1 && s.options.length <= 25); assert.equal(new Set(s.options.map((o) => o.value)).size, s.options.length);
    for (const o of s.options) assert.ok(o.label.length >= 1 && o.label.length <= 100); }
};
globalThis.fetch = async (u, i = {}) => { const me = i.method || "GET", p = u.replace("https://discord.com/api/v10", ""); calls.push(me + " " + p);
  if (deny?.[me]) return new Response("{}", { status: deny[me] });
  if (me === "GET") return Response.json({ id: CH, type });
  const b = JSON.parse(i.body), m = b.message || b; okMessage(m); assert.deepEqual(m.allowed_mentions, { parse: [] }); return Response.json({ id: "77" }); };
const run = async () => { calls = []; const p = []; await w.scheduled({ cron: "*/5 * * * *" }, env, { waitUntil: (x) => p.push(x) }); await Promise.all(p); return calls; };
const click = async (custom_id, value) => { const body = JSON.stringify({ type: 3, data: { custom_id, values: [value] } }), ts = "1";
  const r = await w.fetch(new Request("https://x/discord", { method: "POST", body, headers: { "X-Signature-Timestamp": ts, "X-Signature-Ed25519": sign(null, Buffer.from(ts + body), privateKey).toString("hex") } }), env); return r.json(); };
const reset = (t = 0) => { kv = new Map(); type = t; deny = null; };
reset(); assert.deepEqual(await run(), [`GET /channels/${CH}`, `POST /channels/${CH}/messages`]); assert.deepEqual(await run(), []); console.log("ok text channel: one post, then silence");
kv.set("cfg:faq", `old|${CH}|77`); assert.deepEqual(await run(), [`PATCH /channels/${CH}/messages/77`]); assert.deepEqual(await run(), []); console.log("ok changed text edits the same post");
reset(15); assert.deepEqual(await run(), [`GET /channels/${CH}`, `POST /channels/${CH}/threads`]); assert.equal(kv.get("cfg:faq").split("|")[1], "77"); console.log("ok forum channel: a thread");
reset(); deny = { GET: 403 }; await run(); assert.equal(kv.get("cfg:faq_err"), "channel 403"); deny = { POST: 403 }; await run(); assert.match(kv.get("cfg:faq_err"), /^post 403/); assert.ok(!kv.get("cfg:faq")); deny = null; await run(); assert.ok(kv.get("cfg:faq")); console.log("ok no permission: reason kept, tried again");
let n = 0;
for (const [l, secs] of Object.entries(FAQ)) {
  let r = await click("faq:l", l); assert.equal(r.type, 4); assert.equal(r.data.flags, 64); okMessage(r.data);
  for (const [s, [, items]] of secs.entries()) { r = await click("faq:s:" + l, String(s)); assert.equal(r.type, 7); okMessage(r.data); assert.equal(r.data.components[1].components[0].options.length, items.length);
    for (const [q, [, a]] of items.entries()) { r = await click(`faq:q:${l}:${s}`, String(q)); assert.equal(r.type, 7); okMessage(r.data); assert.equal(r.data.embeds[0].description, a); assert.doesNotMatch(a, /\[\[|\]\((?!https:)/); n++; } } }
console.log("ok every answer opens in full:", n);
for (const [id, v] of [["faq:l", "xx"], ["faq:l", "constructor"], ["faq:s:xx", "0"], ["faq:s:ko", "99"], ["faq:q:ko:99", "0"], ["faq:q:ko:0", "99"]]) { const r = await click(id, v); assert.ok(r.data); if (r.data.embeds) okMessage(r.data); } console.log("ok junk picks don't crash");
