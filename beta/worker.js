// beta file server for the Beta Silver Palace Launcher (Cloudflare Worker + R2 + KV).
// files live in the R2 bucket bound as BETA, codes in the KV namespace bound as CODES:
//   key = sha256(code) in hex, value = JSON {"name": "<who>", "off": false}
// GET /v1/manifest      manifest.json from the bucket
// GET /v1/file/<name>   one file from the bucket (Range works, so curl can resume)
// every request needs "Authorization: Bearer <code>". wrong or switched-off code -> 401.
// codes are only ever stored hashed. beta/codes.sh makes and switches them off.
//
// discord (optional, beta/discord.sh sets it up): POST /discord is the bot's interactions endpoint.
//   /betacode in the server -> if the member has the beta tester role, a new code for them (only they see it);
//   their old code is dropped. KV: "uid:<discord id>" = hash of their current code, value of the hash has "uid".
//   every 5 min (cron) members who got the role get a code by DM by themselves, members who left or lost it are switched off.
//   GET /get/<code> downloads the newest beta app zip in a browser (link the bot hands out).
//   secrets: DISCORD_PUBLIC_KEY, DISCORD_TOKEN, DISCORD_GUILD_ID, DISCORD_ROLE_ID
//   optional: DISCORD_RULES_CHANNEL: the community rules (rules.json) with a language menu, kept in sync
//   the faq post (FAQ_CHANNEL below, faq.json): pick language -> topic -> question, answers only the picker sees
//   optional: DISCORD_ANNOUNCE_CHANNEL (+ DISCORD_ANNOUNCE_PING=1): a post there when a new beta app is uploaded
//   once a day: "read the rules, ask in the questions channel" in the general channels (REMIND below), skipped where nobody talked
//   optional: DISCORD_REPORT_CHANNEL: problem reports from the beta app (POST /v1/report, only when the tester presses
//   the button). the zip goes to R2 reports/<id>.zip and gets posted there (attached if it fits, else a GET /r/<id> link).
//   nothing else about the sender is kept. set an R2 lifecycle rule on reports/ if old ones should go away by themselves.

import RULES from "./rules.json";
import FAQ from "./faq.json";   // made by the faq generator: {lang: [[section, [[question, answer], …]], …]}

const NAME = /^[A-Za-z0-9._-]{1,200}$/;

async function sha256hex(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function codeOk(code, env) {
  if (!/^[A-Za-z0-9_-]{8,128}$/.test(code || "")) return null;
  const v = await env.CODES.get(await sha256hex(code), "json");
  return v && !v.off ? v : null;
}

async function allowed(request, env) {
  const m = /^Bearer (\S+)$/.exec(request.headers.get("Authorization") || "");
  return m ? codeOk(m[1], env) : null;
}

function newCode() {
  const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";
  const out = []; const buf = new Uint8Array(64);
  while (out.length < 24) {
    crypto.getRandomValues(buf);
    for (const b of buf) if (b < 248 && out.length < 24) out.push(abc[b % 62]);   // 248 = 4*62, no bias
  }
  return out.join("");
}

function hexBytes(h) { return new Uint8Array((h.match(/../g) || []).map((x) => parseInt(x, 16))); }

async function discordSigOk(request, body, env) {
  const sig = request.headers.get("X-Signature-Ed25519") || "", ts = request.headers.get("X-Signature-Timestamp") || "";
  if (!/^[0-9a-f]{128}$/.test(sig) || !ts || !/^[0-9a-f]{64}$/.test(env.DISCORD_PUBLIC_KEY || "")) return false;
  try {
    const key = await crypto.subtle.importKey("raw", hexBytes(env.DISCORD_PUBLIC_KEY), { name: "Ed25519" }, false, ["verify"]);
    return await crypto.subtle.verify({ name: "Ed25519" }, key, hexBytes(sig), new TextEncoder().encode(ts + body));
  } catch { return false; }
}

const json = (o) => new Response(JSON.stringify(o), { headers: { "Content-Type": "application/json" } });
const say = (text) => json({ type: 4, data: { content: text, flags: 64 } });   // 64 = only the caller sees it

async function discord(request, env, origin) {
  const body = await request.text();
  if (!(await discordSigOk(request, body, env))) return new Response("bad signature\n", { status: 401 });
  const i = JSON.parse(body);
  if (i.type === 1) return json({ type: 1 });   // ping from the developer portal
  if (i.type === 3 && String(i.data?.custom_id || "").startsWith("lang:")) return annLang(i, env);
  if (i.type === 3 && i.data?.custom_id === "rules") {
    const l = i.data?.values?.[0];
    return json({ type: 4, data: { flags: 64, embeds: rulesEmbeds(RULES[l] ? l : "en") } });
  }
  if (i.type === 3 && String(i.data?.custom_id || "").startsWith("faq:")) return faqPick(i);
  if (i.type !== 2 || i.data?.name !== "betacode") return say("?");
  const ko = (i.locale || "").startsWith("ko");
  const m = i.member;
  if (i.guild_id !== env.DISCORD_GUILD_ID || !m) return say(ko ? "서버 안에서 써 주세요." : "Use this inside the server.");
  if (!(m.roles || []).includes(env.DISCORD_ROLE_ID)) return say(ko ? "베타테스터 역할이 있어야 받을 수 있어요." : "You need the beta tester role for a code.");
  if (origin && (await env.CODES.get("cfg:origin")) !== origin) await env.CODES.put("cfg:origin", origin);
  const { code } = await issue(env, m.user.id, m.user.username);
  return say(codeText(code, origin, ko ? "ko" : "en"));
}

// new code for a discord member; their old one is dropped
async function issue(env, uid, username) {
  const code = newCode(), h = await sha256hex(code);
  const old = await env.CODES.get("uid:" + uid);
  await env.CODES.put(h, JSON.stringify({ name: "discord:" + (username || uid), uid, off: false }));
  await env.CODES.put("uid:" + uid, h);
  if (old && old !== h) await env.CODES.delete(old);
  return { code, h };
}

function codeText(code, origin, lang) {
  const link = `${origin}/get/${code}`;
  const ko = `베타 코드: \`${code}\`\n\n1. Beta 앱 받기: ${link}\n2. 압축을 풀고 응용 프로그램 폴더에 넣기. 처음 열 때 맥이 막으면 시스템 설정 > 개인정보 보호 및 보안 > 그래도 열기\n3. 처음 켜기 전에 게임과 정식 런처를 끄기 (지금 데이터 폴더를 복제해요)\n4. Beta Silver Palace Launcher > 설정 > 일반 > 베타 코드에 붙여 넣기\n\n남에게 보여 주지 마세요. 서버에서 /betacode를 치면 새 코드로 바뀌고 이 코드는 꺼져요.`;
  const en = `Beta code: \`${code}\`\n\n1. Get the beta app: ${link}\n2. Unzip it into Applications. If macOS blocks the first launch: System Settings > Privacy & Security > Open Anyway\n3. Quit the game and the normal launcher before the first start (it copies your current data folder)\n4. Paste the code in Beta Silver Palace Launcher > Settings > General > Beta code\n\nKeep it to yourself. Running /betacode in the server gives you a new code and turns this one off.`;
  return lang === "ko" ? ko : lang === "en" ? en : `${ko}\n\n---\n\n${en}`;
}

const api = (env, path, init = {}) => fetch("https://discord.com/api/v10" + path,
  { ...init, headers: { Authorization: `Bot ${env.DISCORD_TOKEN}`, "Content-Type": "application/json", ...(init.headers || {}) } });

async function dm(env, uid, text) {
  const c = await api(env, "/users/@me/channels", { method: "POST", body: JSON.stringify({ recipient_id: uid }) });
  if (!c.ok) return false;
  const r = await api(env, `/channels/${(await c.json()).id}/messages`, { method: "POST", body: JSON.stringify({ content: text }) });
  return r.ok;
}

// every few minutes (cron): members with the beta role get a code by DM without asking; members who left or lost
// the role get their code switched off. needs "Server Members Intent" on in the developer portal (bot tab).
async function sweep(env) {
  if (!env.DISCORD_TOKEN || !env.DISCORD_GUILD_ID || !env.DISCORD_ROLE_ID) return;
  const origin = env.PUBLIC_URL || (await env.CODES.get("cfg:origin"));
  const has = new Map();   // uid -> username, members with the role
  let after = "0";
  for (;;) {
    const r = await api(env, `/guilds/${env.DISCORD_GUILD_ID}/members?limit=1000&after=${after}`);
    if (!r.ok) return;   // no intent / rate limit / discord trouble: change nothing, try next run
    const page = await r.json();
    for (const m of page) if ((m.roles || []).includes(env.DISCORD_ROLE_ID) && !m.user?.bot) has.set(m.user.id, m.user.username);
    if (page.length < 1000) break;
    after = page[page.length - 1].user.id;
  }
  // codes of people without the role -> off
  let cursor;
  do {
    const list = await env.CODES.list({ prefix: "uid:", cursor });
    for (const k of list.keys) {
      const uid = k.name.slice(4);
      if (has.has(uid)) continue;
      const h = await env.CODES.get(k.name);
      const v = h && (await env.CODES.get(h, "json"));
      if (v && !v.off) await env.CODES.put(h, JSON.stringify({ ...v, off: true, offBy: "role" }));
    }
    cursor = list.list_complete ? undefined : list.cursor;
  } while (cursor);
  // people with the role and no working code -> new code by DM (once; if their DMs are closed, try again in a day).
  // not before the beta app is on the server (the DM link would be dead), and at most 15 per run
  // (workers free plan: 50 outside requests per run, the member list and 2 per DM)
  if (!origin) return;
  const mo = await env.BETA.get("manifest.json");
  if (!mo || !(await mo.json()).app?.version) return;
  let sent = 0;
  for (const [uid, name] of has) {
    if (sent >= 15) break;
    const h = await env.CODES.get("uid:" + uid);
    const v = h && (await env.CODES.get(h, "json"));
    if (v && !v.off) continue;
    if (await env.CODES.get("nodm:" + uid)) continue;
    sent++;
    const { code, h: nh } = await issue(env, uid, name);
    let ok = false;
    try { ok = await dm(env, uid, codeText(code, origin, "both")); } catch {}
    if (!ok) {
      await env.CODES.delete(nh); await env.CODES.delete("uid:" + uid);
      await env.CODES.put("nodm:" + uid, "1", { expirationTtl: 86400 });
    }
  }
}

// new beta app on the server -> one post in the announce channel (optional: DISCORD_ANNOUNCE_CHANNEL, and
// DISCORD_ANNOUNCE_PING=1 to mention the beta tester role). the post is an embed in english with a language menu
// under it; picking a language shows that version only to the one who picked it. per-language notes come from
// manifest app.l10n.<lang> (beta/upload.sh notes <dir>), english falls back to app.notes.
// KV "cfg:announced" = "<version>|<format>", so each version is posted once; a post in an older format is deleted
// and posted again. "cfg:announced_msg" = id of the last post. bot needs View Channel, Send Messages, Embed Links,
// Read Message History there (+ Mention Everyone for the ping).
const FMT = "2";
const LANGS = [
  ["en", "English", "🇺🇸"], ["ko", "한국어", "🇰🇷"], ["ja", "日本語", "🇯🇵"], ["zh-Hans", "简体中文", "🇨🇳"],
  ["zh-Hant", "繁體中文", "🇹🇼"], ["de", "Deutsch", "🇩🇪"], ["fr", "Français", "🇫🇷"], ["es", "Español", "🇪🇸"],
  ["pt-BR", "Português", "🇧🇷"], ["ru", "Русский", "🇷🇺"], ["th", "ไทย", "🇹🇭"], ["id", "Bahasa Indonesia", "🇮🇩"],
];
const T = {   // what's new / how to get it / body / menu placeholder
  "en": ["What's new", "How to get it", "It updates by itself inside the beta app. New here? Run /betacode in the server and the bot sends you a code and the download.", "Read this in another language"],
  "ko": ["바뀐 점", "받는 법", "Beta 앱 안에서 알아서 업데이트돼요. 처음이면 서버에서 /betacode를 치세요. 봇이 코드와 받는 곳을 보내 줘요.", "다른 언어로 보기"],
  "ja": ["変更点", "入手方法", "ベータ版アプリの中で自動でアップデートされます。初めての方はサーバーで /betacode を送ってください。ボットがコードとダウンロード先を送ります。", "ほかの言語で読む"],
  "zh-Hans": ["更新内容", "获取方式", "测试版应用会自动更新。第一次用？在服务器里输入 /betacode，机器人会发给你代码和下载地址。", "用其他语言查看"],
  "zh-Hant": ["更新內容", "取得方式", "測試版 App 會自動更新。第一次用？在伺服器輸入 /betacode，機器人會傳給你代碼和下載位置。", "用其他語言查看"],
  "de": ["Neu", "So bekommst du es", "Die Beta-App aktualisiert sich selbst. Neu hier? Schick /betacode im Server, dann bekommst du vom Bot einen Code und den Download.", "In einer anderen Sprache lesen"],
  "fr": ["Nouveautés", "Comment l'obtenir", "L'app bêta se met à jour toute seule. Nouveau ? Tape /betacode sur le serveur et le bot t'envoie un code et le lien de téléchargement.", "Lire dans une autre langue"],
  "es": ["Novedades", "Cómo conseguirlo", "La app beta se actualiza sola. ¿Eres nuevo? Escribe /betacode en el servidor y el bot te manda un código y la descarga.", "Leer en otro idioma"],
  "pt-BR": ["Novidades", "Como conseguir", "O app beta se atualiza sozinho. Primeira vez? Mande /betacode no servidor e o bot te envia um código e o download.", "Ler em outro idioma"],
  "ru": ["Что нового", "Как получить", "Бета-приложение обновляется само. Впервые здесь? Напишите /betacode на сервере, и бот пришлёт код и ссылку на загрузку.", "Читать на другом языке"],
  "th": ["มีอะไรใหม่", "วิธีรับ", "แอปเบต้าอัปเดตเองในแอป มาครั้งแรก? พิมพ์ /betacode ในเซิร์ฟเวอร์ แล้วบอทจะส่งรหัสและลิงก์ดาวน์โหลดให้", "อ่านเป็นภาษาอื่น"],
  "id": ["Yang baru", "Cara dapat", "Aplikasi beta update sendiri. Baru di sini? Ketik /betacode di server, bot akan kirim kode dan link unduhan.", "Baca dalam bahasa lain"],
};
function notesFor(app, lang) {
  const l = app.l10n || {};
  return String(l[lang] || l.en || app.notes || "").trim().slice(0, 3500);
}
function annEmbed(app, lang) {
  const t = T[lang] || T.en;
  return { title: `Beta Silver Palace Launcher ${app.version}`, color: 0x8b7cf6,
    description: notesFor(app, lang) ? `**${t[0]}**\n${notesFor(app, lang)}` : undefined,
    fields: [{ name: t[1], value: t[2] }], footer: { text: "SPML BOT · beta" }, timestamp: new Date().toISOString() };
}
function annMenu(v) {
  return [{ type: 1, components: [{ type: 3, custom_id: "lang:" + v, placeholder: "🌐 " + T.en[3],
    options: LANGS.map(([value, label, e]) => ({ value, label, emoji: { name: e } })) }] }];
}
async function announce(env) {
  const ch = env.DISCORD_ANNOUNCE_CHANNEL;
  if (!env.DISCORD_TOKEN || !/^[0-9]{15,22}$/.test(ch || "")) return;
  const mo = await env.BETA.get("manifest.json");
  const app = mo && (await mo.json()).app;
  const v = app?.version;
  if (!v || !/^[0-9.]{3,20}$/.test(v)) return;
  const was = (await env.CODES.get("cfg:announced")) || "";
  if (was === `${v}|${FMT}`) return;
  if (was === v) {   // this version went out in the old plain-text format: take that post down first
    let id = await env.CODES.get("cfg:announced_msg");
    if (!id) {
      const r = await api(env, `/channels/${ch}/messages?limit=50`);
      const mine = r.ok ? (await r.json()).find((m) => m.author?.bot && (m.content || "").includes(`Beta Silver Palace Launcher ${v}`)) : null;
      id = mine?.id;
    }
    if (id) await api(env, `/channels/${ch}/messages/${id}`, { method: "DELETE" });
  }
  const ping = env.DISCORD_ANNOUNCE_PING === "1" && env.DISCORD_ROLE_ID;
  const r = await api(env, `/channels/${ch}/messages`, { method: "POST", body: JSON.stringify({
    content: ping ? `<@&${env.DISCORD_ROLE_ID}>` : undefined, embeds: [annEmbed(app, "en")], components: annMenu(v),
    allowed_mentions: { parse: [], roles: ping ? [env.DISCORD_ROLE_ID] : [] } }) });
  if (!r.ok) return;   // no access, rate limit: try again next run
  await env.CODES.put("cfg:announced", `${v}|${FMT}`);
  await env.CODES.put("cfg:announced_msg", (await r.json()).id || "");
}
// the community rules in the rules channel (optional: DISCORD_RULES_CHANNEL): english as embeds with a language
// menu under it; picking one shows that language only to the picker. text = beta/rules/<lang>.md -> rules.json
// (beta/rules/build.py). KV "cfg:rules" = "<hash>|<message id>": a changed text edits the same post.
const RULES_TITLE = { "en": "SPML Community Rules", "ko": "SPML 커뮤니티 규칙", "ja": "SPML コミュニティルール",
  "zh-Hans": "SPML 社区规则", "zh-Hant": "SPML 社群規則", "de": "SPML Community-Regeln", "fr": "Règles de la communauté SPML",
  "es": "Reglas de la comunidad SPML", "pt-BR": "Regras da comunidade SPML", "ru": "Правила сообщества SPML",
  "th": "กฎของคอมมูนิตี้ SPML", "id": "Aturan Komunitas SPML" };
function rulesEmbeds(lang) {
  const parts = RULES[lang] || RULES.en;
  return parts.map((d, n) => ({ color: 0x8b7cf6, description: d, ...(n === 0 ? { title: "📜 " + (RULES_TITLE[lang] || RULES_TITLE.en) } : {}),
    ...(n === parts.length - 1 ? { footer: { text: "SPML · Silver Palace Mac Launcher" } } : {}) }));
}
function rulesMenu() {
  return [{ type: 1, components: [{ type: 3, custom_id: "rules", placeholder: "🌐 Read the rules in your language",
    options: LANGS.map(([value, label, e]) => ({ value, label, emoji: { name: e } })) }] }];
}
async function rulesPost(env) {
  const ch = env.DISCORD_RULES_CHANNEL;
  if (!env.DISCORD_TOKEN || !/^[0-9]{15,22}$/.test(ch || "")) return;
  const h = (await sha256hex(JSON.stringify(RULES) + FMT)).slice(0, 16);
  const [was, id] = ((await env.CODES.get("cfg:rules")) || "").split("|");
  if (was === h && id) return;
  const body = JSON.stringify({ embeds: rulesEmbeds("en"), components: rulesMenu(), allowed_mentions: { parse: [] } });
  let r = id ? await api(env, `/channels/${ch}/messages/${id}`, { method: "PATCH", body }) : null;
  if (!r || r.status === 404) r = await api(env, `/channels/${ch}/messages`, { method: "POST", body });
  if (r.ok) await env.CODES.put("cfg:rules", `${h}|${(await r.json()).id || id}`);
}

// once a day (second cron line in wrangler.toml, 12:00-12:50 UTC = 21:00 KST, every 10 min so a failed post gets retried):
// one line per general channel, "please read the rules, questions go there". a channel where no person wrote anything
// since the last reminder is skipped, so the bot never talks to itself. joins, pins and other bots don't count as chat.
// KV "cfg:remind:<channel>" = {"id": last reminder, "st": what the last run did}.
// bot needs View Channel, Send Messages, Read Message History in each channel.
const REMIND_CRON = "*/10 12 * * *";   // same text as in wrangler.toml
const ASK_CHANNEL = "1584450274196459572", RULES_CHANNEL = "1581999633373077664";
const REMIND = {   // general channel -> text. {rules} = the rules channel, {ask} = the questions channel
  "1582002077478035578": "📜 Please read the rules in {rules} first\n❓ Got a question? Ask it in {ask}, not here",
  "1582002140681863258": "📜 {rules} 규칙 꼭 읽어 주세요\n❓ 질문은 여기 말고 {ask} 채널에 올려 주세요",
  "1582002157236785153": "📜 まず {rules} のルールを読んでください\n❓ 質問はここではなく {ask} にお願いします",
  "1582002173875589212": "📜 请先阅读 {rules} 里的规则\n❓ 有问题请到 {ask} 提问，不要发在这里",
  "1582002190732623872": "📜 Por favor, lee primero las reglas en {rules}\n❓ ¿Tienes una pregunta? Hazla en {ask}, no aquí",
  "1582002208965402634": "📜 Por favor, leia primeiro as regras em {rules}\n❓ Tem alguma dúvida? Pergunte em {ask}, não aqui",
  "1582002227651027024": "📜 Пожалуйста, сначала прочитайте правила в {rules}\n❓ Вопросы задавайте в {ask}, а не здесь",
};
const snowflakeMs = (id) => Number(BigInt(id) >> 22n) + 1420070400000;
async function remindOne(env, ch, text, now) {
  const key = "cfg:remind:" + ch;
  const was = (await env.CODES.get(key, "json")) || {};
  const recent = (id) => id && now - snowflakeMs(id) < 20 * 3600e3;
  const done = (id, st) => env.CODES.put(key, JSON.stringify({ id, st, at: new Date(now).toISOString() }));
  if (recent(was.id)) return;
  const r = await api(env, `/channels/${ch}/messages?limit=100`);
  if (!r.ok) return done(was.id, "read " + r.status);
  const msgs = await r.json();   // newest first
  // our own post counts even if the KV write after it got lost
  const mine = msgs.find((m) => m.author?.bot && (m.content || "").startsWith("📜") && m.content.includes(`<#${ASK_CHANNEL}>`))?.id;
  const last = [was.id, mine].filter(Boolean).sort((a, b) => (BigInt(a) < BigInt(b) ? 1 : -1))[0];
  if (recent(last)) return done(last, "sent");
  const chat = msgs.some((m) => (m.type === 0 || m.type === 19) && !m.author?.bot && !m.webhook_id && (!last || BigInt(m.id) > BigInt(last)));
  if (!chat) return done(last, "quiet");
  const p = await api(env, `/channels/${ch}/messages`, { method: "POST", body: JSON.stringify({ content: text, allowed_mentions: { parse: [] } }) });
  if (!p.ok) return done(last, "post " + p.status);
  await done((await p.json()).id, "sent");
}
async function remind(env, now = Date.now()) {
  if (!env.DISCORD_TOKEN) return;
  for (const [ch, t] of Object.entries(REMIND)) {   // one after the other: easy on the rate limit, one bad channel doesn't stop the rest
    try { await remindOne(env, ch, t.replace("{rules}", `<#${RULES_CHANNEL}>`).replace("{ask}", `<#${ASK_CHANNEL}>`), now); } catch {}
  }
}

// the faq in its channel: one english post with a language menu. everything after that is only visible to the one who
// picked: language -> topic menu -> question menu -> answer, all in the same message. text = beta/faq.json.
// KV "cfg:faq" = "<hash>|<channel or thread>|<message id>": a changed text edits the same post. "cfg:faq_err" = why the
// last try failed. a forum channel gets a thread instead. bot needs View Channel, Send Messages, Embed Links there.
const FAQ_CHANNEL = "1582001758786420797";
const FAQ_URL = (l) => `https://github.com/SELCORE/silver-palace-launcher/blob/main/docs/FAQ.${l}.md`;
const FAQ_T = {   // title / pick a topic / pick a question / whole list as a page
  "en": ["Frequently asked questions", "Pick a topic", "Pick a question", "Read it all on one page"],
  "ko": ["자주 묻는 질문", "주제를 고르세요", "질문을 고르세요", "한 페이지로 모두 보기"],
  "ja": ["よくある質問", "トピックを選ぶ", "質問を選ぶ", "1ページで全部読む"],
  "zh-Hans": ["常见问题", "选择主题", "选择问题", "在一页中查看全部"],
  "zh-Hant": ["常見問題", "選擇主題", "選擇問題", "在一頁中查看全部"],
  "de": ["Häufige Fragen", "Thema wählen", "Frage wählen", "Alles auf einer Seite lesen"],
  "fr": ["Questions fréquentes", "Choisis un sujet", "Choisis une question", "Tout lire sur une page"],
  "es": ["Preguntas frecuentes", "Elige un tema", "Elige una pregunta", "Leer todo en una página"],
  "pt-BR": ["Perguntas frequentes", "Escolha um tema", "Escolha uma pergunta", "Ler tudo em uma página"],
  "ru": ["Частые вопросы", "Выберите тему", "Выберите вопрос", "Читать всё на одной странице"],
  "th": ["คำถามที่พบบ่อย", "เลือกหัวข้อ", "เลือกคำถาม", "อ่านทั้งหมดในหน้าเดียว"],
  "id": ["Pertanyaan umum", "Pilih topik", "Pilih pertanyaan", "Baca semua di satu halaman"],
};
const clip = (t, n) => (t = String(t).replace(/`/g, ""), t.length > n ? t.slice(0, n - 1) + "…" : t);
const select = (custom_id, placeholder, options) => ({ type: 1, components: [{ type: 3, custom_id, placeholder: clip(placeholder, 150), options }] });
function faqMessage(lang, s, q) {   // s = topic number, q = question number (either may be missing)
  const secs = FAQ[lang], t = FAQ_T[lang], sec = secs[s], item = sec?.[1][q];
  const embed = { color: 0x8b7cf6, footer: { text: "SPML · Silver Palace Mac Launcher" } };
  if (item) { embed.title = clip(item[0], 256); embed.description = item[1].slice(0, 4096); }
  else { embed.title = "📖 " + (sec ? clip(sec[0], 250) : t[0]); embed.description = (sec ? sec[1].map((x) => "• " + x[0]).join("\n").slice(0, 3800) : t[1]) + `\n\n[${t[3]}](${FAQ_URL(lang)})`; }
  const rows = [select("faq:s:" + lang, t[1], secs.slice(0, 25).map((x, n) => ({ label: clip(x[0], 100), value: String(n), default: n === s })))];
  if (sec) rows.push(select(`faq:q:${lang}:${s}`, t[2], sec[1].slice(0, 25).map((x, n) => ({ label: clip(x[0], 100), value: String(n), default: n === q }))));
  return { embeds: [embed], components: rows };
}
function faqPick(i) {
  const [, kind, l, s] = i.data.custom_id.split(":"), v = i.data?.values?.[0];
  const lang = kind === "l" ? v : l;
  if (!Object.hasOwn(FAQ, lang) || !FAQ_T[lang]) return say("?");
  if (kind === "l") return json({ type: 4, data: { flags: 64, ...faqMessage(lang) } });
  return json({ type: 7, data: kind === "s" ? faqMessage(lang, Number(v)) : faqMessage(lang, Number(s), Number(v)) });   // 7 = change the message the menu is on
}
function faqBody() {
  const n = FAQ.en.reduce((a, x) => a + x[1].length, 0);
  return { embeds: [{ color: 0x8b7cf6, title: "📖 Silver Palace Launcher FAQ",
    description: `${n} answers about installing, starting, login, graphics, controllers, heat and more\n\n**Pick your language below**, then a topic and a question. Only you see the answers\n\n`
      + FAQ.en.map((x) => `• ${x[0]}`).join("\n"),
    footer: { text: "SPML · Silver Palace Mac Launcher" } }],
    components: [select("faq:l", "🌐 Pick your language / 언어를 고르세요", LANGS.filter(([l]) => FAQ[l] && FAQ_T[l]).map(([value, label, e]) => ({ value, label, emoji: { name: e } })))],
    allowed_mentions: { parse: [] } };
}
async function faqPost(env) {
  if (!env.DISCORD_TOKEN) return;
  const msg = faqBody(), h = (await sha256hex(JSON.stringify(msg))).slice(0, 16);
  const [was, ch, id] = ((await env.CODES.get("cfg:faq")) || "").split("|");
  if (was === h && id) return;
  const post = (path, method, body) => api(env, path, { method, body: JSON.stringify(body) });
  let r = id ? await post(`/channels/${ch}/messages/${id}`, "PATCH", msg) : null, at = ch;
  if (!r || r.status === 404) {
    const c = await api(env, `/channels/${FAQ_CHANNEL}`);
    if (!c.ok) return env.CODES.put("cfg:faq_err", "channel " + c.status);
    const forum = [15, 16].includes((await c.json()).type);
    r = forum ? await post(`/channels/${FAQ_CHANNEL}/threads`, "POST", { name: "📖 FAQ", message: msg }) : await post(`/channels/${FAQ_CHANNEL}/messages`, "POST", msg);
    if (r.ok) { const d = await r.json(); at = forum ? d.id : FAQ_CHANNEL; return env.CODES.put("cfg:faq", `${h}|${at}|${d.id}`); }
  }
  if (r.ok) return env.CODES.put("cfg:faq", `${h}|${at}|${id}`);
  await env.CODES.put("cfg:faq_err", `post ${r.status} ${(await r.text()).slice(0, 300)}`);
}

// someone picked a language under a post: that version, only for them
async function annLang(i, env) {
  const lang = i.data?.values?.[0];
  const v = String(i.data?.custom_id || "").slice(5);
  const mo = await env.BETA.get("manifest.json");
  const app = mo && (await mo.json()).app;
  if (!app || !T[lang]) return say("?");
  if (app.version !== v) return json({ type: 4, data: { flags: 64, content: `${v} → ${app.version}`, embeds: [annEmbed(app, lang)] } });
  return json({ type: 4, data: { flags: 64, embeds: [annEmbed(app, lang)] } });
}

// a problem report zip from the beta app (report-upload in silverctl). who = the code's KV value (name only goes in the post)
const REPORT_ID = /^[0-9]{8}-[A-Za-z0-9]{24}$/;
async function report(request, env, origin, who) {
  const ch = env.DISCORD_REPORT_CHANNEL;
  if (!env.DISCORD_TOKEN || !/^[0-9]{15,22}$/.test(ch || "")) return new Response("reports are off\n", { status: 501 });
  let fd;
  try { fd = await request.formData(); } catch { return new Response("bad form\n", { status: 400 }); }
  const f = fd.get("file");
  if (!f || typeof f === "string" || f.size < 22 || f.size > 25000000) return new Response("bad file\n", { status: 400 });
  const buf = await f.arrayBuffer();
  const head = new Uint8Array(buf, 0, 4);
  if (head[0] !== 0x50 || head[1] !== 0x4b || head[2] !== 0x03 || head[3] !== 0x04) return new Response("not a zip\n", { status: 400 });
  const id = new Date().toISOString().slice(0, 10).replace(/-/g, "") + "-" + newCode();
  await env.BETA.put(`reports/${id}.zip`, buf, { httpMetadata: { contentType: "application/zip" } });
  const clean = (v, n) => String(v || "").replace(/[\u0000-\u0009\u000b-\u001f]/g, "").replace(/@/g, "@\u200b").slice(0, n);
  const note = clean(fd.get("note"), 1500).trim(), app = String(fd.get("app") || "").replace(/[^0-9.]/g, "").slice(0, 20);
  const name = clean(who?.name || "?", 80).replace(/[`*_~|>]/g, "");
  const base = env.PUBLIC_URL || origin;
  let content = `**Problem report** from ${name}${app ? ` · v${app}` : ""} · \`${id}\``;
  if (note) content += "\n> " + note.replace(/\n/g, "\n> ");
  content = content.slice(0, 1800) + `\n${base}/r/${id}`;
  const payload = { content, allowed_mentions: { parse: [] } };
  let r;
  if (buf.byteLength <= 9500000) {   // bots can attach up to 10 MB without a boosted server
    const form = new FormData();
    form.append("payload_json", JSON.stringify({ ...payload, attachments: [{ id: 0, filename: `report-${id}.zip` }] }));
    form.append("files[0]", new Blob([buf], { type: "application/zip" }), `report-${id}.zip`);
    r = await fetch(`https://discord.com/api/v10/channels/${ch}/messages`, { method: "POST", headers: { Authorization: `Bot ${env.DISCORD_TOKEN}` }, body: form });
  }
  if (!r || !r.ok) r = await api(env, `/channels/${ch}/messages`, { method: "POST", body: JSON.stringify(payload) });
  if (!r.ok) return new Response("discord refused the post\n", { status: 502 });
  return new Response(id, { headers: { "Content-Type": "text/plain" } });
}
async function getReport(id, env) {
  if (!REPORT_ID.test(id)) return new Response("not found\n", { status: 404 });
  const obj = await env.BETA.get(`reports/${id}.zip`);
  if (!obj) return new Response("not found\n", { status: 404 });
  return new Response(obj.body, { headers: { "Content-Type": "application/zip", "Content-Length": String(obj.size),
    "Cache-Control": "private, no-store", "Content-Disposition": `attachment; filename="report-${id}.zip"`, "Referrer-Policy": "no-referrer" } });
}

// browser download of the newest beta app for the link the bot hands out
async function getApp(code, env) {
  if (!(await codeOk(code, env))) return new Response("beta code missing or not valid\n", { status: 401 });
  const mo = await env.BETA.get("manifest.json");
  const v = mo && (await mo.json()).app?.version;
  if (!v || !/^[0-9.]{3,20}$/.test(v)) return new Response("no beta app yet\n", { status: 404 });
  const obj = await env.BETA.get(`files/BetaSilverPalaceLauncher-${v}.zip`);
  if (!obj) return new Response("no beta app yet\n", { status: 404 });
  return new Response(obj.body, { headers: {
    "Content-Type": "application/zip", "Content-Length": String(obj.size), "Cache-Control": "private, no-store",
    "Content-Disposition": `attachment; filename="BetaSilverPalaceLauncher-${v}.zip"`, "Referrer-Policy": "no-referrer" } });
}

function parseRange(h, size) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(h || "");
  if (!m || (m[1] === "" && m[2] === "")) return null;
  let start, end;
  if (m[1] === "") { start = Math.max(0, size - Number(m[2])); end = size - 1; }
  else { start = Number(m[1]); end = m[2] === "" ? size - 1 : Math.min(Number(m[2]), size - 1); }
  return start <= end && start < size ? { offset: start, length: end - start + 1 } : "bad";
}

export default {
  async scheduled(event, env, ctx) {
    if (event.cron === REMIND_CRON) return ctx.waitUntil(remind(env));
    ctx.waitUntil(Promise.all([announce(env).catch(() => {}), rulesPost(env).catch(() => {}), faqPost(env).catch(() => {}), sweep(env)]));
  },

  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/discord" && request.method === "POST") return discord(request, env, url.origin);
    if (url.pathname === "/v1/report" && request.method === "POST") {
      const who = await allowed(request, env);
      return who ? report(request, env, url.origin, who) : new Response("beta code missing or not valid\n", { status: 401 });
    }
    if (url.pathname.startsWith("/r/") && request.method === "GET") return getReport(url.pathname.slice(3), env);
    if (request.method !== "GET" && request.method !== "HEAD") return new Response("method not allowed\n", { status: 405 });
    if (url.pathname.startsWith("/get/") && request.method === "GET") return getApp(url.pathname.slice(5), env);
    let key;
    if (url.pathname === "/v1/manifest") key = "manifest.json";
    else if (url.pathname.startsWith("/v1/file/")) key = "files/" + decodeURIComponent(url.pathname.slice(9));
    else return new Response("not found\n", { status: 404 });
    if (key.startsWith("files/") && !NAME.test(key.slice(6))) return new Response("not found\n", { status: 404 });
    if (!(await allowed(request, env))) return new Response("beta code missing or not valid\n", { status: 401 });

    const head = await env.BETA.head(key);
    if (!head) return new Response("not found\n", { status: 404 });
    const range = parseRange(request.headers.get("Range"), head.size);
    if (range === "bad") return new Response("bad range\n", { status: 416, headers: { "Content-Range": `bytes */${head.size}` } });
    const obj = request.method === "HEAD" ? head : await env.BETA.get(key, range ? { range } : undefined);
    const h = new Headers({
      "Content-Type": key.endsWith(".json") ? "application/json" : "application/octet-stream",
      "Accept-Ranges": "bytes",
      "Cache-Control": "private, no-store",
      "ETag": head.httpEtag,
    });
    if (range) {
      h.set("Content-Range", `bytes ${range.offset}-${range.offset + range.length - 1}/${head.size}`);
      h.set("Content-Length", String(range.length));
      return new Response(request.method === "HEAD" ? null : obj.body, { status: 206, headers: h });
    }
    h.set("Content-Length", String(head.size));
    return new Response(request.method === "HEAD" ? null : obj.body, { status: 200, headers: h });
  },
};
