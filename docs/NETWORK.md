# What Cloister contacts, and when

Nothing in Cloister reports to Masked Group. There is no telemetry, no account and no update check of our own.

This page lists every address Cloister uses without you typing it. `cl netlog` shows what your own compartments tried to reach.

## While building or updating

| Address | Why |
|---|---|
| cloud.debian.org | The Debian image, checked against Debian's SHA-512 list |
| deb.debian.org, http.kali.org and their mirrors | Packages, signed by Debian and Kali |
| images.linuxcontainers.org | The base of each compartment |
| xpra.org | The window software, where Debian does not carry it |
| pypi.org, files.pythonhosted.org | The tools marked `pipx:` in the tool lists |
| aus1.torproject.org, dist.torproject.org | Tor Browser, checked against the Tor Project's signature |
| openpgpkey.torproject.org, or keys.openpgp.org | The Tor Project's signing key, checked against a fingerprint in the code |
| raw.githubusercontent.com, pkg.helium.computer | Helium, only if you run `cl helium` |

`cl update throwaway` does all of this over Tor. `cl update` runs only when you ask.

## While running

| What | Address | When |
|---|---|---|
| sys-tor | Tor relays | Always: it keeps a connection ready |
| sys-vpn | Your VPN provider | Only after `cl vpn up` |
| Each compartment | The time and name servers of its network | At start, if it has a network |
| vault | Nothing | Never: it has no network card |

## Firefox in soc, pentest and throwaways

These stay on because they protect you. They were measured with Firefox left alone on a blank page for two minutes.

| Address | Why |
|---|---|
| firefox.settings.services.mozilla.com, firefox-settings-attachments.cdn.mozilla.net, content-signature-2.cdn.mozilla.net | Lists of revoked certificates and blocked add-ons |
| safebrowsing.googleapis.com | Google's list of dangerous sites. It receives no addresses you visit, only a part of a scrambled one when there is a match. To switch it off: Settings, Privacy & Security, "Block dangerous and deceptive content" |
| publicsuffix.org, pgl.yoyo.org, curbengh.github.io, malware-filter.gitlab.io, ublockorigin.github.io, ublockorigin.pages.dev, cdn.jsdelivr.net, cdn.statically.io | uBlock Origin's filter lists (soc and throwaways) |

Switched off: usage data, studies and experiments, suggestions, sponsored shortcuts, the connection test, website notifications and plug-in downloads.

## Helium

Helium is an extra, and is still young. Its makers choose its settings, and we have not measured what it contacts. It is never used with Tor.
