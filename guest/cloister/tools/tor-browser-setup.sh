#!/bin/bash
# Runs as root inside the throwaway template: install Tor Browser, or bring it up to date.
# Nothing is unpacked unless the Tor Project's signature is good and was made by the key below.
set -euo pipefail

FPR=EF6E286DDA85EA2A4BA7DE684E2C6E8793298290   # support.torproject.org/tbb/how-to-verify-signature
KEY_URLS=(
  "https://openpgpkey.torproject.org/.well-known/openpgpkey/torproject.org/hu/kounek7zrdx745qydx6p59t9mqjpuhdf?l=torbrowser"
  "https://keys.openpgp.org/vks/v1/by-fingerprint/$FPR"
)
HOME_DIR=/home/analyst DIR=/home/analyst/tor-browser STAMP=/var/lib/cloister/tor-browser

for t in curl jq gpg gpgv xz; do command -v "$t" >/dev/null || { echo "tor-browser: $t is missing in this compartment; nothing was installed"; exit 4; }; done

say() { echo "tor-browser: $*"; }
get() { curl -fsSL --proto '=https' --proto-redir '=https' --retry 5 --retry-all-errors -m "${3:-60}" -o "$2" "$1"; }

case "$(uname -m)" in
  x86_64) plat=linux-x86_64 ;;
  aarch64) plat=linux-aarch64 ;;
  *) say "there is no Tor Browser for $(uname -m)"; exit 3 ;;
esac

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GNUPGHOME="$tmp/gnupg"; mkdir -m 0700 "$GNUPGHOME"

get "https://aus1.torproject.org/torbrowser/update_3/release/download-$plat.json" "$tmp/info.json"
version=$(jq -er .version "$tmp/info.json"); binary=$(jq -er .binary "$tmp/info.json"); sig=$(jq -er .sig "$tmp/info.json")
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { say "unexpected version '$version'"; exit 1; }
for u in "$binary" "$sig"; do
  [[ "$u" == https://dist.torproject.org/torbrowser/* ]] || { say "unexpected download address: $u"; exit 1; }
done

have=$(cut -d' ' -f1 "$STAMP" 2>/dev/null || true)
if [ -n "$have" ] && [ -d "$DIR" ]; then
  if [ "$have" = "$version" ]; then
    echo "$version $(date +%s)" > "$STAMP"; say "$version is already the newest"; exit 0
  fi
  # Someone who can tamper with the download page must not be able to hand out an old, weaker version.
  [ "$(printf '%s\n%s\n' "$have" "$version" | sort -V | tail -1)" = "$version" ] || { say "refusing to go back from $have to $version"; exit 1; }
fi

for u in "${KEY_URLS[@]}"; do
  get "$u" "$tmp/key" && gpg --batch --quiet --import "$tmp/key" 2>/dev/null || continue
  gpg --batch --list-keys "$FPR" >/dev/null 2>&1 && break
done
gpg --batch --list-keys "$FPR" >/dev/null 2>&1 || { say "could not get the Tor Project's signing key"; exit 1; }
gpg --batch --export "$FPR" > "$tmp/tor.keyring"   # only this key counts

say "downloading $version"
get "$sig" "$tmp/tb.asc"
get "$binary" "$tmp/tb.tar.xz" 3600
gpgv --keyring "$tmp/tor.keyring" --status-fd 1 "$tmp/tb.asc" "$tmp/tb.tar.xz" > "$tmp/status" 2>"$tmp/gpgv.log" \
  || { cat "$tmp/gpgv.log"; say "BAD SIGNATURE: nothing was installed"; exit 1; }
grep -q "^\[GNUPG:\] VALIDSIG .* $FPR\$" "$tmp/status" || { say "signed by an unexpected key: nothing was installed"; exit 1; }
say "signature is good"

mkdir "$tmp/out"
tar -xJf "$tmp/tb.tar.xz" -C "$tmp/out" --no-same-owner
[ -x "$tmp/out/tor-browser/Browser/start-tor-browser" ] || { say "the download does not look like Tor Browser"; exit 1; }
rm -rf "$DIR.new"; mv "$tmp/out/tor-browser" "$DIR.new"
chown -R analyst:analyst "$DIR.new"
rm -rf "$DIR"; mv "$DIR.new" "$DIR"
mkdir -p "$(dirname "$STAMP")"
echo "$version $(date +%s)" > "$STAMP"
say "$version installed"
