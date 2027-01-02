#!/bin/bash
# Runs as root inside one compartment: add Helium's own package repository and install the browser.
# `cl update <compartment>` then keeps it current with everything else.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
FPR=BE677C1989D35EAB2C5F26C9351601AD01D6378E   # github.com/imputnet/helium-linux
apt-get update
apt-get install -y --no-install-recommends ca-certificates curl gnupg
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GNUPGHOME="$tmp/gnupg"; mkdir -m 0700 "$GNUPGHOME"
curl -fsSL --proto '=https' --retry 5 -o "$tmp/key" https://raw.githubusercontent.com/imputnet/helium-linux/main/pubkey.asc
gpg --batch --quiet --import "$tmp/key"
gpg --batch --list-keys "$FPR" >/dev/null 2>&1 || { echo "helium: the signing key is not the expected one; nothing was installed"; exit 1; }
gpg --batch --export "$FPR" > /usr/share/keyrings/helium.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/helium.gpg] https://pkg.helium.computer/deb stable main" > /etc/apt/sources.list.d/helium.list
apt-get update
apt-get install -y --no-install-recommends helium-bin
