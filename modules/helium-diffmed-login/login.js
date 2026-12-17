(() => {
  const visible = (el) => el && el.offsetParent !== null && !el.disabled && !el.readOnly;
  const passwordField = () => [...document.querySelectorAll("input[type=password]")].find(visible);

  // Native setter + events so React/Angular forms (Grafana...) see the value.
  function set(el, value) {
    const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set;
    el.focus();
    setter.call(el, value);
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  }

  function userField(pass) {
    const scope = pass.form || document;
    const inputs = [...scope.querySelectorAll("input")].filter((i) => visible(i) && /^(text|email|tel|)$/.test(i.type));
    const before = inputs.filter((i) => i.compareDocumentPosition(pass) & Node.DOCUMENT_POSITION_FOLLOWING);
    return before.at(-1) || inputs[0];
  }

  function submit(pass) {
    const scope = pass.form || pass.closest("div, section, main") || document;
    const buttons = [...scope.querySelectorAll("button, input[type=submit], input[type=image]")].filter(visible);
    const btn = buttons.find((b) => b.type === "submit" || b.type === "image")
      || buttons.find((b) => /connex|login|log in|valider|sign in|entrer|ok/i.test(b.innerText || b.value));
    if (btn) return btn.click();
    if (pass.form) return pass.form.requestSubmit();
    pass.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", code: "Enter", keyCode: 13, bubbles: true }));
  }

  let done = false;
  async function tryLogin() {
    const pass = passwordField();
    if (done || !pass) return;
    done = true;
    const c = await chrome.runtime.sendMessage({ type: "lookup", href: location.href, secretary: /interface secr[eé]taire/i.test(document.title) });
    if (!c) return;
    const user = userField(pass);
    if (user) set(user, c.user);
    set(pass, c.pass);
    if (c.submit) setTimeout(() => submit(pass), 50);
  }

  // Login forms of single-page apps appear after document_idle.
  tryLogin();
  const obs = new MutationObserver(tryLogin);
  obs.observe(document.documentElement, { childList: true, subtree: true });
  setTimeout(() => obs.disconnect(), 10000);
})();
