// Confluence is a single-page app: report each page id once; the service worker reads its credential table.
let sent;
function tick() {
  const m = location.pathname.match(/\/pages\/(\d+)/);
  if (m && m[1] !== sent) { sent = m[1]; chrome.runtime.sendMessage({ type: "page", id: m[1] }); }
}
setInterval(tick, 1000);
tick();
