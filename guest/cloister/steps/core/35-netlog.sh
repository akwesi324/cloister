#!/bin/bash
# `cl netlog`: remember, in memory only, where compartments on the direct network connect.
source /opt/cloister/lib.sh

install -d -m 0755 /etc/cloister
install -m 0644 "$CL_DIR/netlog/seen.nft" /etc/cloister/seen.nft
install -m 0755 "$CL_DIR/netlog/cloister-netlog" /usr/local/sbin/cloister-netlog
[ -e /etc/cloister/rules ] || install -m 0644 "$CL_DIR/rules.default" /etc/cloister/rules
echo 'analyst ALL=(root) NOPASSWD: /usr/local/sbin/cloister-netlog' > /etc/sudoers.d/cloister-netlog
chmod 0440 /etc/sudoers.d/cloister-netlog

cat > /etc/systemd/system/cloister-netlog.service <<'EOF'
[Unit]
Description=Cloister network list (memory only)
After=nftables.service incus.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f /etc/cloister/seen.nft
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable cloister-netlog.service
systemctl restart cloister-netlog.service
