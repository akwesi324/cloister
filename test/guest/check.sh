#!/bin/bash
# What the guide promises, checked on the running compartments.
set -uo pipefail
out=/tmp/out; fails=0
ok() { echo "ok    $1"; }; bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { local m=$1; shift; if "$@"; then ok "$m"; else bad "$m"; fi; }
newest() { incus list -c n -f csv | grep '^dispo-' | grep -v template | head -1; }
up() { for _ in $(seq 1 30); do [ -n "$(newest)" ] && break; sleep 1; done; D=$(newest); }
gone() { for _ in $(seq 1 40); do incus info "$1" >/dev/null 2>&1 || return 0; sleep 1; done; return 1; }

shoot() { incus exec "$1" --user 1000 --env DISPLAY=:100 -- bash -c 'best=; area=0; for w in $(xdotool search --onlyvisible --name ".+"); do eval "$(xdotool getwindowgeometry --shell $w)"; if [ $((WIDTH*HEIGHT)) -gt $area ]; then area=$((WIDTH*HEIGHT)); best=$w; fi; done; import -window $best /tmp/s.png'; }
# GitHub's files cannot always be downloaded, so the log carries small copies of the pictures.
picture() { [ -s "$out/$1.png" ] || { echo "no picture $1"; return; }; convert "$out/$1.png" -resize 1000x -quality 45 "$out/$1.jpg"; echo "PICTURE $1"; base64 -w 4000 "$out/$1.jpg"; echo "END $1"; }

echo "Waiting for Tor"
for _ in $(seq 1 60); do cl tor status | grep -q 'Bootstrapped 100' && break; sleep 5; done
cl tor status | tee "$out/tor.txt"; check "Tor is connected" grep -q 'Bootstrapped 100' "$out/tor.txt"
check "Tor Browser is in the template" test -n "$(incus config get dispo-template user.tor-browser)"
incus config get dispo-template user.tor-browser

echo; echo "== Tor Browser in a throwaway"
cl dispose --net tor xfce4-terminal; up
incus exec "$D" -- timeout 5 bash -c ': < /dev/tcp/10.152.152.1/9150' && echo "port 9150 answers" || { echo "port 9150 does not answer"; incus exec sys-tor -- ss -ltn; incus exec sys-tor -- journalctl -u tor@default -n 15 --no-pager -o cat; }
echo "-- Tor Browser's own words"
incus exec "$D" --user 1000 --group 1000 --cwd /home/analyst --env HOME=/home/analyst --env DISPLAY=:100 --env XDG_RUNTIME_DIR=/tmp/xpra-run -- timeout 25 bash -x /usr/local/bin/tor-browser --verbose https://check.torproject.org/ 2>&1 | head -60; echo "-- end"
incus stop "$D" --force; gone "$D"
cl netlog clear
cl dispose --net tor tor-browser https://check.torproject.org/ ; up; echo "$D"
incus exec "$D" -- sh -c 'systemctl status cloister-display.service --no-pager; journalctl -b --no-pager -u cloister-display -n 40; systemctl list-jobs --no-pager; systemd-analyze blame --no-pager | head; cat /etc/hosts' > "$out/display.txt" 2>&1; head -12 "$out/display.txt"
sleep 75
incus exec "$D" -- sh -c 'DISPLAY=:100 xwininfo -root -tree' > "$out/windows.txt" 2>&1
shoot "$D"; incus file pull "$D/tmp/s.png" "$out/tor-browser.png"; picture tor-browser
cat "$out/windows.txt" | grep -i "tor browser\|congrat\|sorry" | head
check "check.torproject.org says Tor Browser is set up correctly" grep -qi 'Congratulations' "$out/windows.txt"
incus exec "$D" -- ps -eo user,args > "$out/ps.txt"
check "no second Tor was started" bash -c "! grep -E '(^| |/)tor( |$)' '$out/ps.txt' | grep -v tor-browser | grep -q ."
cl netlog "$D" | tee "$out/netlog-tor.txt"
check "its traffic uses Tor Browser's own port" grep -q 'tcp 9150' "$out/netlog-tor.txt"
# Everything else fails closed.
check "nothing but Tor: a ping to the internet fails" bash -c "! incus exec '$D' -- timeout 5 ping -c1 -W3 1.1.1.1 >/dev/null 2>&1"
check "nothing but Tor: UDP gets no answer" bash -c "! incus exec '$D' -- timeout 8 bash -c 'exec 3<>/dev/udp/1.1.1.1/123; printf \"\\x1b%.0s\" {1..48} >&3; head -c1 <&3' | grep -q ."
incus exec sys-tor -- systemctl stop tor@default
check "with Tor stopped, nothing gets out" bash -c "! incus exec '$D' -- curl -s -m 15 https://example.com >/dev/null"
incus exec "$D" -- pkill -f start-tor-browser; incus exec "$D" -- pkill -f firefox
check "closing it deletes the compartment" gone "$D"
check "Tor Browser does not start without the gateway" bash -c "! incus exec soc -- true || true; cl start soc; incus file push --mode 0755 /opt/cloister/tools/tor-browser soc/tmp/tb; incus exec soc -- /tmp/tb 2>&1 | grep -q 'was not started'"
incus exec sys-tor -- systemctl start tor@default
for _ in $(seq 1 40); do cl tor status | grep -q running && break; sleep 3; done; sleep 40

echo; echo "== Quiet Firefox, left alone on a blank page"
tcpdump -i clnet -n -l udp port 53 > "$out/dns-raw.txt" 2>/dev/null & td=$!
sleep 2; : > "$out/dns-raw.txt"
ip=$(incus exec soc -- hostname -I | cut -d' ' -f1)
cl run soc firefox-esr; sleep 120
shoot soc; incus file pull soc/tmp/s.png "$out/firefox.png"; picture firefox
kill $td; grep "IP $ip\." "$out/dns-raw.txt" | grep -oE '(A|AAAA|HTTPS)\? [^ ]+' | sort | uniq -c | sort -rn | tee "$out/firefox-contacts.txt"
check "no telemetry, adverts or studies" bash -c "! grep -qE 'telemetry|incoming|normandy|classify-client|push.services|pocket|contile|merino|ads' '$out/firefox-contacts.txt'"
incus exec soc -- curl -s -o /dev/null https://example.com; cl netlog soc | tee "$out/netlog-soc.txt"; cloister-netlog show | head -c 1500; echo
check "the network list shows web connections" grep -q "tcp 443" "$out/netlog-soc.txt"
incus exec soc -- pkill -f firefox

echo; echo "== Helium"
printf '#!/bin/bash\nexit 0\n' > /usr/local/bin/zenity; chmod 0755 /usr/local/bin/zenity
cl helium soc < /dev/null > "$out/helium.log" 2>&1; tail -3 "$out/helium.log"
check "Helium installs from its signed repository" incus exec soc -- sh -c 'command -v helium && helium --version'
cl net soc tor; check "Helium refuses to run on Tor" bash -c "cl run soc helium 2>&1 | grep -q 'not made for Tor'"
cl net soc direct

echo; echo "== Rules, updates, list"
incus exec soc --user 1000 -- sh -c 'echo hello > /home/analyst/note.txt'
cl copy soc:/home/analyst/note.txt vault < /dev/null; check "a copy that is allowed arrives" incus exec vault -- test -s /home/analyst/Incoming/soc/note.txt
check "the vault has no network card" bash -c "! incus exec vault -- ip -br link | grep -v '^lo' | grep -q ."
cl update soc > "$out/update-soc.txt" 2>&1; check "a compartment updates" grep -q 'Up to date' "$out/update-soc.txt"
cl update throwaway > "$out/update.txt" 2>&1; tail -3 "$out/update.txt"; check "the throwaway updates over Tor" grep -q 'Up to date' "$out/update.txt"
check "the template is off the network again" test "$(cl net dispo-template)" = none
cl dispose --net none xfce4-terminal; up; check "a throwaway still starts after an update" test -n "$D"
cl netlog clear; cl netlog soc | tee "$out/netlog-clear.txt"; check "the network list empties" bash -c "! grep -q '^soc' '$out/netlog-clear.txt'"
cl list
echo; echo "$fails failed"; [ "$fails" = 0 ]
