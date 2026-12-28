#!/bin/bash
# A rehearsal of the parts of the ISO build most likely to fail, in a kalilinux/kali-rolling container.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
here=$(cd "$(dirname "$0")" && pwd)
echo "== every package exists"
node "$here/check-packages.mjs"
echo "== all packages can be installed together"
mapfile -t names < <(grep -hvE '^(#|$)' "$here"/overlay/package-lists/*.list.chroot)
fail=0
if ! apt-get install -s "${names[@]}" > /tmp/plan.txt 2>&1; then
  fail=1
  good=()
  for n in "${names[@]}"; do
    if apt-get install -s "$n" > /tmp/one.txt 2>&1; then good+=("$n"); else echo "BROKEN package $n"; grep -m3 'Depends' /tmp/one.txt || true; fi
  done
  apt-get install -s "${good[@]}" > /tmp/plan.txt 2>&1 || { echo "the remaining packages clash with each other:"; grep -v '^Inst\|^Conf' /tmp/plan.txt | head -60; }
fi
echo "$(grep -c '^Inst' /tmp/plan.txt) packages would be installed"
echo "== the toolkit downloads, matches its checksums and installs"
[ -f "$here/dist/cloister-toolkit.zip" ] || node "$here/toolkit/bundle.mjs"
apt-get install -y --no-install-recommends unzip bzip2 jq python3-pip python3-pefile python3-yaml bsdextrautils file >/dev/null
bash "$here/overlay/includes.chroot/usr/local/bin/cl-toolkit" install "$here/dist/cloister-toolkit.zip"
bash "$here/overlay/includes.chroot/usr/local/bin/cl-toolkit" list
[ -z "$(find /tmp -maxdepth 1 -name 'tmp.*')" ] || { echo "temporary files were left behind"; exit 1; }
grep -q '/sqlcmd"' /usr/local/bin/sqlcmd
try() { # try <words expected in the output> <command...>
  local want=$1 out; shift
  out=$(timeout 90 "$@" 2>&1 </dev/null || true)
  if grep -qiE "$want" <<<"$out"; then echo "runs   $1"; else echo "BROKEN $1"; head -8 <<<"$out"; fail=1; fi
}
try 'usage|volatility' vol -h
try 'hayabusa' hayabusa help
try 'velociraptor|usage' velociraptor --help
try 'sqlcmd|usage' sqlcmd --help
try 'avml|usage' avml --help
try 'lnk|usage' python3 -c 'import LnkParse3, sys; print("usage lnk")'
try 'hindsight|usage' hindsight --help
exit $fail
