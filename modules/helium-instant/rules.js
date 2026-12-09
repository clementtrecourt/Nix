// Links whose GET has side effects (logout, delete...) must never be speculated: prerender runs the target page.
const unsafe = "[rel~=nofollow], [download], a[href*='logout' i], a[href*='log-out' i], a[href*='signout' i], a[href*='sign-out' i], a[href*='deconnexion' i], a[href*='disconnect' i], a[href*='delete' i], a[href*='remove' i], a[href*='unsubscribe' i], a[href*='cart' i], a[href*='panier' i]";
const s = document.createElement("script");
s.type = "speculationrules";
s.textContent = JSON.stringify({
  prerender: [{ where: { and: [{ href_matches: "/*" }, { not: { selector_matches: unsafe } }] }, eagerness: "moderate" }],
  prefetch: [{ where: { and: [{ href_matches: "*://*/*" }, { not: { href_matches: "/*" } }, { not: { selector_matches: unsafe } }] }, eagerness: "moderate" }],
});
(document.head || document.documentElement).append(s);
