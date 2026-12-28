#!/bin/bash
# Builds the Cloister ISO. Run as root on Kali or in a kalilinux/kali-rolling container:
#   apt install git live-build cdebootstrap curl nodejs zip && iso/build.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
# Kali's official build scripts, pinned to one reviewed commit.
repo=https://gitlab.com/kalilinux/build-scripts/kali-live.git
commit=adb2e38941662f105b57134e0155ec468da294ad
work=${CLOISTER_WORK:-$here/dist/kali-live}
out=${OUT_DIR:-$here/dist}

node "$here/check-packages.mjs"
[ -f "$here/dist/cloister-toolkit.zip" ] || node "$here/toolkit/bundle.mjs"

[ -d "$work/.git" ] || git clone "$repo" "$work"
git -C "$work" fetch origin "$commit"
git -C "$work" checkout --force --detach "$commit"

variant="$work/kali-config/variant-cloister"
rm -rf "$variant"
cp -r "$here/overlay" "$variant"
mkdir -p "$variant/includes.chroot/opt"
cp "$here/dist/cloister-toolkit.zip" "$variant/includes.chroot/opt/"
chmod 0755 "$variant"/hooks/live/*.chroot "$variant"/includes.chroot/usr/local/bin/*

mkdir -p "$out"
cd "$work"
./build.sh --variant cloister --hostname cloister --version "$(date -u +%Y.%m.%d)" --output "$out"
cd "$out"
for f in kali-linux-*-live-cloister-amd64.iso; do sha256sum "$f" | tee "$f.sha256"; done
