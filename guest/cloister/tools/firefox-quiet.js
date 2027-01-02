// Cloister: what the policies file cannot switch off. Debian's Firefox reads every .js file in /etc/firefox-esr.
// What is left on purpose, because it protects you, is listed in docs/NETWORK.md.
pref("app.normandy.enabled", false);                  // remote experiments
pref("app.normandy.api_url", "");
pref("dom.push.connection.enabled", false);           // the always-open line for website notifications
pref("media.gmp-manager.updateEnabled", false);       // fetching the DRM and video-call plug-ins
pref("media.gmp-provider.enabled", false);
pref("toolkit.coverage.opt-out", true);
pref("toolkit.coverage.endpoint.base", "");
pref("toolkit.telemetry.reportingpolicy.firstRun", false);
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
pref("browser.search.update", false);
