const q = document.getElementById("q");
const list = document.getElementById("list");
let items = [], sel = 0, seq = 0;

function render(msg) {
  list.replaceChildren(...(msg ? [Object.assign(document.createElement("li"), { textContent: msg, className: "msg" })]
    : items.slice(0, 8).map((r, i) => {
      const li = document.createElement("li");
      li.textContent = r.title;
      if (i === sel) li.className = "sel";
      li.onclick = () => go(i, false);
      return li;
    })));
}

async function refresh() {
  const mine = ++seq;
  if (!q.value.trim()) { items = []; return render(); }
  const r = await chrome.runtime.sendMessage({ type: "search", q: q.value });
  if (mine !== seq) return;
  items = r?.items || [];
  sel = 0;
  render(r?.error ? "Confluence injoignable : ouvre-le et connecte-toi" : items.length ? "" : "Aucun client trouvé");
}

function go(i, newTab) {
  const it = items[i];
  if (!it) return;
  chrome.runtime.sendMessage({ type: "open", id: it.id, disposition: newTab ? "newForegroundTab" : "currentTab" });
  window.close();
}

q.addEventListener("input", refresh);
q.addEventListener("keydown", (e) => {
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault();
    sel = (sel + (e.key === "ArrowDown" ? 1 : -1) + Math.min(items.length, 8)) % Math.max(Math.min(items.length, 8), 1);
    render();
  } else if (e.key === "Enter") go(sel, e.altKey); // Alt+Enter: new tab
  else if (e.key === "Escape") window.close();
});
