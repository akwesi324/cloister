#!/bin/bash
# Turns a throwaway GitHub runner into a small core VM. Never run this on a computer you use.
set -euxo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only for GitHub's machines"; exit 1; }
mkdir -p /tmp/out
apt-get update -q; apt-get install -yq incus nftables jq zenity tcpdump imagemagick >/dev/null
# Docker's firewall would block the compartments' bridge.
iptables -P FORWARD ACCEPT
id analyst >/dev/null 2>&1 || useradd -m analyst
cp -r guest/cloister /opt/cloister; find /opt/cloister -name '*.sh' -exec chmod 0755 {} +; chmod 0755 /opt/cloister/bin/*
# Only what the checks need: the real tool lists take hours.
sed -i 's/^CL_COMPARTMENTS=.*/CL_COMPARTMENTS=(vault soc)/' /opt/cloister/lib.sh
printf 'firefox-esr\nwebext-ublock-origin-firefox\n' > /opt/cloister/tools/soc.list
printf 'xdotool\nimagemagick\nx11-utils\n' | tee -a /opt/cloister/tools/soc.list >> /opt/cloister/tools/dispo.list
echo nano > /opt/cloister/tools/vault.list
sed -i 's/driver: btrfs/driver: dir/; /source: \/dev\/mapper/d; s/^    config:$/&/' /opt/cloister/steps/core/30-incus.sh
python3 - <<'P'
p='/opt/cloister/steps/core/30-incus.sh'; s=open(p).read(); s=s.replace("    driver: dir\n    config:\nnetworks:","    driver: dir\nnetworks:"); open(p,'w').write(s)
P
# The core's window viewer is not under test.
printf '#!/bin/bash\nexec sleep infinity\n' > /usr/local/bin/xpra; chmod 0755 /usr/local/bin/xpra
for s in 30-incus 35-netlog 40-gateways 50-compartments; do bash "/opt/cloister/steps/core/$s.sh"; done
incus list
