// Credentials stay in memory only (storage.session): they come back from Confluence each session.
const RETRY_MS = 20000; // one automatic submit per login page and per 20 s, so a wrong password never loops
const WIKI = "https://axepartner.atlassian.net/wiki";
const URL_RE = /https?:\/\/[^\s<>"']+/gi;

function key(u) {
  try {
    const x = new URL(u);
    return { origin: x.origin, path: x.pathname.replace(/\/+$/, "").toLowerCase() };
  } catch { return null; }
}

const load = () => chrome.storage.session.get({ creds: {}, tries: {} });

async function find(href) {
  const k = key(href);
  if (!k) return null;
  const { creds } = await load();
  const list = creds[k.origin] || [];
  // Longest path prefix wins: /administrateur and /secretaire share an origin but not their accounts.
  const hits = list.filter((c) => k.path === c.path || k.path.startsWith(c.path + "/") || c.path === "")
    .sort((a, b) => b.path.length - a.path.length);
  if (hits.length) return hits[0];
  // Login pages sometimes live outside the listed path (e.g. /login); only guess when the origin has one account.
  const accounts = new Set(list.map((c) => c.user + "\n" + c.pass));
  return accounts.size === 1 ? list[0] : null;
}

async function learn(entries) {
  if (!entries.length) return;
  const { creds } = await load();
  for (const e of entries) {
    const k = key(e.url);
    if (!k) continue;
    const list = (creds[k.origin] ||= []).filter((c) => c.path !== k.path);
    list.push({ path: k.path, user: e.user, pass: e.pass, label: e.label });
    creds[k.origin] = list;
  }
  await chrome.storage.session.set({ creds });
}

// --- Confluence tables ("label | local URL | external URL | login | password") ---
const decode = (s) => s.replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (m, e) => {
  if (e[0] === "#") return String.fromCodePoint(e[1].toLowerCase() === "x" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10));
  return { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " " }[e.toLowerCase()] ?? m;
});
const text = (h) => decode(h.replace(/<br\s*\/?>|<\/p>|<\/li>/gi, "\n").replace(/<[^>]*>/g, "")).replace(/\u00a0/g, " ").trim();

function parseRows(html) {
  const entries = [];
  for (const tr of html.match(/<tr[\s\S]*?<\/tr>/gi) || []) {
    const cells = tr.match(/<t[dh][\s\S]*?<\/t[dh]>/gi) || [];
    let last = -1;
    const urls = [];
    cells.forEach((c, i) => {
      const found = new Set((text(c).match(URL_RE) || []).map((u) => u.replace(/[).,;]+$/, "")));
      for (const m of c.matchAll(/href="(https?:[^"]+)"/gi)) found.add(decode(m[1]));
      if (found.size) { urls.push(...found); last = i; }
    });
    if (last < 0) continue;
    // Credentials come after the last URL cell; a row with a URL last (tickets, Trello links) has none.
    const [user, pass] = cells.slice(last + 1).map(text);
    if (!user || !pass || /\s/.test(user) || pass.length > 128) continue;
    const label = text(cells[0]).slice(0, 80);
    for (const url of urls) entries.push({ url, user, pass, label });
  }
  return entries;
}

async function api(path) {
  const r = await fetch(WIKI + path, { credentials: "include" });
  if (!r.ok) throw new Error("Confluence " + r.status);
  return r.json();
}

const pageEntries = async (id) => parseRows((await api(`/rest/api/content/${id}?expand=body.view`)).body.view.value);

// --- Address bar: "d <client>" opens that client's DFA admin, already logged in ---
// Confluence title search is accent-sensitive, so index every DFA page once and filter locally.
let index;
async function pages() {
  if (index) return index;
  index = (await chrome.storage.session.get({ index: null })).index;
  if (index) return index;
  const out = [];
  let next = `/rest/api/content/search?limit=200&cql=${encodeURIComponent('type=page and space="SFDS" and title ~ "DFA"')}`;
  while (next) {
    const j = await api(next);
    out.push(...j.results.map((r) => ({ id: r.id, title: r.title })));
    next = j._links.next ? j._links.next.replace(/^\/wiki/, "") : null;
  }
  // Only the client's main DFA page holds the access table (not TOPOLOGIE, DOCUMENTS, HABILLAGE).
  index = out.filter((r) => /^DFA\s*-/i.test(r.title) && !/topolog|document|habillage/i.test(r.title));
  await chrome.storage.session.set({ index });
  return index;
}
const fold = (s) => s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();

async function search(input) {
  const words = fold(input).split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  return (await pages()).filter((r) => words.every((w) => fold(r.title).includes(w)));
}

// Page lookups start while the user types, so Enter only has to sign in.
const prepared = new Map();
function prepare(id) {
  if (!prepared.has(id)) {
    prepared.set(id, (async () => {
      const entries = await pageEntries(id);
      await learn(entries);
      const dfa = entries.filter((e) => /^DFA/i.test(e.label));
      const label = (dfa.find((e) => /admin/i.test(e.label)) || dfa[0])?.label;
      // The table lists the local URL first, then the external one.
      return [...new Set(dfa.filter((e) => e.label === label).map((e) => e.url))]
        // Some rows list only the site root, which is the patient queue screen, not the admin.
        .map((u) => (new URL(u).pathname === "/" ? new URL("administrateur", u).href : u));
    })().catch((e) => { prepared.delete(id); throw e; }));
  }
  return prepared.get(id);
}

function formOf(html) {
  const form = (html.match(/<form\b[\s\S]*?<\/form>/gi) || []).find((f) => /type=["']password["']/i.test(f));
  if (!form) return null;
  const attr = (tag, n) => decode((tag.match(new RegExp(`\\b${n}=["']([^"']*)["']`, "i")) || [])[1] ?? "");
  const fields = new URLSearchParams();
  let user, pass;
  for (const tag of form.match(/<input\b[^>]*>/gi) || []) {
    const name = attr(tag, "name"), type = (attr(tag, "type") || "text").toLowerCase();
    if (!name) continue;
    if (type === "password") pass = name;
    else if (type === "hidden") fields.set(name, attr(tag, "value"));
    else if (type === "text" || type === "email") user ??= name;
  }
  for (const sel of form.match(/<select\b[\s\S]*?<\/select>/gi) || []) {
    const name = attr(sel, "name");
    const opts = sel.match(/<option\b[^>]*>/gi) || [];
    if (name && opts.length) fields.set(name, attr(opts.find((o) => /\bselected\b/i.test(o)) || opts[0], "value"));
  }
  for (const tag of form.match(/<button\b[^>]*>/gi) || []) {
    if (attr(tag, "name") && !/type=["'](button|reset)["']/i.test(tag)) fields.set(attr(tag, "name"), attr(tag, "value"));
  }
  return user && pass ? { action: attr(form.match(/<form\b[^>]*>/i)[0], "action"), fields, user, pass } : null;
}

// Signs in with the same POST the login form would send. Throws when the site does not answer,
// so the caller can try the external URL. Never reads the response page: the tab loads it anyway.
const FRESH_MS = 10 * 60 * 1000; // sessions idle out server-side; if one did, the page-level fill takes over

async function post(form, c, signal) {
  const body = new URLSearchParams(form.fields);
  body.set(form.user, c.user);
  body.set(form.pass, c.pass);
  await fetch(form.action, { method: "POST", body, credentials: "include", redirect: "manual", signal });
}

async function signIn(url) {
  const origin = new URL(url).origin;
  const { signed, forms } = await chrome.storage.session.get({ signed: {}, forms: {} });
  if (Date.now() - (signed[origin] || 0) < FRESH_MS) return url;
  const c = await find(url);
  if (!c) return url;
  let form = forms[origin];
  if (!form) {
    const get = await fetch(url, { credentials: "include", signal: AbortSignal.timeout(2500) });
    const f = formOf(await get.text());
    if (!f) return get.url; // already signed in, or a login page this code cannot read
    form = { action: new URL(f.action, get.url).href, fields: [...f.fields], user: f.user, pass: f.pass };
    // Forms carrying a per-visit token cannot be replayed from cache.
    if (!form.fields.some(([k]) => /token|csrf|nonce/i.test(k))) { forms[origin] = form; await chrome.storage.session.set({ forms }); }
  }
  await post(form, c, AbortSignal.timeout(4000));
  signed[origin] = Date.now();
  await chrome.storage.session.set({ signed });
  return url;
}

const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const pretty = (t) => t.replace(/^DFA\s*-\s*/i, "").replace(/\s*-\s*Systeme.*$/i, "");

let warmTimer;
// The first row is the best match, so no static help line is shown above the results.
chrome.omnibox.onInputChanged.addListener(async (input, suggest) => {
  try {
    const found = await search(input);
    chrome.omnibox.setDefaultSuggestion({ description: found.length ? esc(pretty(found[0].title)) : "Aucun client trouvé" });
    if (found.length) { clearTimeout(warmTimer); warmTimer = setTimeout(() => prepare(found[0].id).catch(() => {}), 250); }
    suggest(found.slice(1, 8).map((r) => ({ content: r.id, description: esc(pretty(r.title)) })));
  } catch {
    chrome.omnibox.setDefaultSuggestion({ description: "Confluence injoignable : ouvre-le et connecte-toi" });
    suggest([]);
  }
});
async function openClient(id, disposition) {
  let url = `${WIKI}/pages/viewpage.action?pageId=${id}`;
  try {
    const urls = await prepare(id);
    url = urls[0] || url;
    for (const u of urls.slice(0, 2)) {
      try { url = await signIn(u); break; } catch { url = urls[urls.length > 1 ? 1 : 0]; }
    }
  } catch {}
  if (disposition === "currentTab") chrome.tabs.update({ url });
  else chrome.tabs.create({ url, active: disposition === "newForegroundTab" });
}

chrome.omnibox.onInputEntered.addListener(async (input, disposition) => {
  const id = /^\d+$/.test(input) ? input : (await search(input))[0]?.id;
  if (id) await openClient(id, disposition);
});

chrome.runtime.onMessage.addListener((msg, sender, reply) => {
  (async () => {
    if (msg.type === "search") { // shortcut popup
      try {
        const found = await search(msg.q);
        if (found.length) { clearTimeout(warmTimer); warmTimer = setTimeout(() => prepare(found[0].id).catch(() => {}), 250); }
        reply({ items: found.slice(0, 8).map((r) => ({ id: r.id, title: pretty(r.title) })) });
      } catch { reply({ error: true }); }
    } else if (msg.type === "open") {
      reply({});
      await openClient(msg.id, msg.disposition);
    } else if (msg.type === "page") {
      await learn(await pageEntries(msg.id));
      reply({ ok: true });
    } else if (msg.type === "lookup") {
      // Every Diffmed secretary interface uses the same account; Confluence often lists none,
      // and a root-URL admin row would otherwise match /secretaire too.
      const c = msg.secretary || /^\/secretaire(\/|$)/i.test(new URL(msg.href).pathname)
        ? { path: "/secretaire", user: "ssafran", pass: "ssafran01" }
        : await find(msg.href);
      if (!c) return reply(null);
      const { tries } = await load();
      const id = new URL(msg.href).origin + c.path;
      const submit = !(tries[id] && Date.now() - tries[id] < RETRY_MS);
      if (submit) { tries[id] = Date.now(); await chrome.storage.session.set({ tries }); }
      reply({ user: c.user, pass: c.pass, submit });
    }
  })().catch(() => reply(null));
  return true;
});

// HTTP Basic/Digest prompts: answer once per request with the matching row, then let the browser ask.
const answered = new Set();
chrome.webRequest.onAuthRequired.addListener(
  (details, callback) => {
    if (details.isProxy || answered.has(details.requestId)) return callback({});
    answered.add(details.requestId);
    find(details.url).then((c) => callback(c ? { authCredentials: { username: c.user, password: c.pass } } : {}));
  },
  { urls: ["http://*/*", "https://*/*"] },
  ["asyncBlocking"],
);

pages().catch(() => {}); // warm the index at worker start
