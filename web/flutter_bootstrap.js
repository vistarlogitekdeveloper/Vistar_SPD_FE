// Custom Flutter bootstrap.
//
// The main reason this file exists is `fontFallbackBaseUrl`. Beyond the three
// typefaces the console bundles itself, the Flutter engine fetches two more on
// its own account — Roboto, as the default family for any text that names no
// font, and a Noto symbols face it loads eagerly as a fallback. Both go to
// fonts.gstatic.com, which a table device on a closed shop-floor LAN cannot
// reach (SRS 2.6). Pointing the engine at a local mirror means the whole
// application — engine, CanvasKit, and every glyph it can draw — is served from
// the same host as the app itself.
//
// The mirrored files live in web/fallback-fonts/ and their paths carry the
// engine's own version stamps (roboto/v32/…). A Flutter upgrade can change
// those, at which point the engine asks for a file that is not there and falls
// back to the bundled faces — the console still renders, it just loses the
// symbol coverage. If you upgrade Flutter, reload the app with the network
// panel open and re-mirror anything that 404s.
{{flutter_js}}
{{flutter_build_config}}

// Until January 2027 the server told browsers to keep everything under assets/
// and canvaskit/ for a year without asking again. Those names stay the same
// from release to release, so such a browser would show the old icons, or run
// the new code on an old drawing engine, until its cache is cleared by hand.
// Asking again here makes it replace those copies on its next visit; an
// unchanged file costs a reply of a few hundred bytes. web/_headers now gives
// the same rule, so this can go once a year has passed.
const keptTooLong = (address) => {
  const url = new URL(address, document.baseURI);
  return url.origin === location.origin && /\/(assets|canvaskit)\//.test(url.pathname);
};
const plainFetch = window.fetch.bind(window);
window.fetch = (what, options) =>
  typeof what === 'string' && keptTooLong(what)
    ? plainFetch(what, { ...options, cache: 'no-cache' })
    : plainFetch(what, options);

// The engine is two files that must match, and its script is loaded with
// import(), which does not go through the function above. So each browser asks
// for that script again once, before Flutter starts. If that fails (offline, or
// storage is blocked) the app starts as it always did and tries again next time.
const refreshEngineScript = async () => {
  const done = 'spd.engineScriptRefreshed';
  try {
    if (localStorage.getItem(done)) return;
    for (const file of ['canvaskit/canvaskit.js', 'canvaskit/chromium/canvaskit.js']) {
      const reply = await window.fetch(file);
      if (!reply.ok) return;
      await reply.arrayBuffer();
    }
    localStorage.setItem(done, 'yes');
  } catch (_) {}
};

refreshEngineScript().then(() =>
  _flutter.loader.load({
    config: {
      fontFallbackBaseUrl: "fallback-fonts/",
    },
  }),
);
