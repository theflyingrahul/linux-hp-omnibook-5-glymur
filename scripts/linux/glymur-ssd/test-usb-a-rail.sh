#!/bin/bash
# Does the USB-A port need LDO7_B? One boot of -39 with a device tree that lets Linux switch it off.
#   sudo bash test-usb-a-rail.sh install   from glymur-tools/usb-a-rail/ on the stick, then boot "Ubuntu on SSD"
#   sudo bash ~/test-usb-a-rail.sh run     needs the mouse with the USB receiver; 5 minutes
#   sudo bash ~/test-usb-a-rail.sh remove  only if you change your mind before "run"
# docs/linux-runbook-usb-a-rail-2026-12-27.md
set -u
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
K=7.4.0-glymur-39
N=mahua-hp-omnibook-5-bf1xxx.dtb
B=/boot/dtbs/$K/qcom
T=$B/mahua-hp-omnibook-5-bf1xxx-usb.dtb # GRUB prefers this one; the normal file stays as it is
NORMAL=d3edfe2511282736e88e9e5535ab78b1462e9b94cc022f3b1256a8dc8c8c82ce
TEST=1356ed7fdbaef9c948d267c8ae24bde1bc223e2c47273da05eefc7d9fbfabc0f
RAIL=vreg_l7b_e0_3p07
PORTS='/sys/bus/platform/devices/a600000.usb /sys/bus/platform/devices/a800000.usb'
fail() { echo "RESULT: FAIL: $*"; exit 1; }
sum() { sha256sum < "$1" | cut -d' ' -f1; }
case "${1:-}" in
install)
    [ -f "$HERE/$N" ] && [ "$(sum "$HERE/$N")" = "$TEST" ] || fail "$HERE/$N is missing or damaged"
    [ "$(readlink /boot/glymur-dtb)" = "dtbs/$K/qcom" ] || fail "install kernel $K first (install-from-usb.sh)"
    [ "$(sum "$B/$N")" = "$NORMAL" ] || fail "$K has another device tree than this test was made for"
    cp "$HERE/$N" "$T.new" && sync && cmp "$HERE/$N" "$T.new" && mv "$T.new" "$T" && sync || fail copying
    home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
    [ "$HERE" = "$home" ] || install -o "$SUDO_USER" -m 755 "${BASH_SOURCE[0]}" "$home/test-usb-a-rail.sh"
    echo 'RESULT: OK. Restart into "Ubuntu on SSD", then: sudo bash ~/test-usb-a-rail.sh run'
    exit 0 ;;
remove) rm -f -- "$T"; sync; echo 'RESULT: OK, the next start is the normal one'; exit 0 ;;
run) ;;
*) sed -n 2,6p "${BASH_SOURCE[0]}"; exit 1 ;;
esac

rm -f -- "$T"; sync # this boot has read it already; the next one is normal again
[ "$(uname -r)" = "$K" ] || fail "this is $(uname -r), not $K"
ldo7=$(grep -lsz "^$RAIL\$" /proc/device-tree/soc@0/rsc@*/regulators-*/ldo7/regulator-name)
[ -n "$ldo7" ] && [ ! -e "$(dirname "$ldo7")/regulator-always-on" ] || fail 'not started with the test device tree; run install again and restart'
mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug
mkdir -p /var/log/glymur; L=/var/log/glymur/usb-a-rail-$(date +%Y%m%dT%H%M%S).txt
since=$(date '+%F %T')
say() { echo "$*" | tee -a "$L"; }
users() { awk -v r="$RAIL" '$1 == r { print $2; exit }' /sys/kernel/debug/regulator/regulator_summary; }
ports() { cat /sys/bus/platform/devices/a[68]00000.usb/power/runtime_status | xargs; }
control() { for u in $PORTS; do echo "$1" > "$u/power/control"; done; }
finish() { control on; echo '== kernel' >> "$L"; journalctl -k -b --no-pager -o short-precise --since "$since" >> "$L"; chmod 644 "$L"; }
receiver() { # the device with an input device in the USB-A port
    for d in /sys/bus/usb/devices/*-*; do
        case "${d##*/}" in *:*) continue ;; esac
        p=$(readlink -f "$d"); case "$p" in */a000000.usb/*) ;; *) continue ;; esac
        find "$p" -path '*/input/input*/event*' -name 'event*' 2>/dev/null | grep -q . && { echo "$p"; return; }
    done
}
wait_receiver() { for _ in $(seq "$1"); do r=$(receiver); [ -n "$r" ] && { sleep 2; return 0; }; sleep 1; done; return 1; }
move() { # bytes the mouse sends in 8 s
    r=$(receiver); [ -n "$r" ] || { echo 0; return; }
    for e in $(find "$r" -path '*/input/input*/event*' -name 'event*' -printf '%f\n' | sort -u); do
        timeout 8 cat "/dev/input/$e" 2>/dev/null | wc -c &
    done | awk '{ n += $1 } END { print n + 0 }'
}
step() { # name
    echo ">>> Move the mouse in circles for 8 seconds, now"
    n=$(move); r=$(receiver)
    say "$1: receiver $([ -n "$r" ] && echo "at $(cat "$r/speed")M" || echo missing), mouse sent $n bytes; USB-C $(ports), rail users $(users)"
    [ "$n" -gt 0 ]
}
replug() {
    read -r -p 'Pull the receiver out, wait 3 seconds, put it back into the USB-A port. [Enter] when it is in ' _
    wait_receiver 20
}

read -r -p 'Take the stick out of the USB-A port, put the receiver in. Both USB-C ports empty. [Enter] ' _
ls -d /sys/class/typec/port*-partner >/dev/null 2>&1 && fail 'unplug both USB-C ports first'
trap finish EXIT
control on; sleep 2
wait_receiver 15 || fail 'no receiver found in the USB-A port, with everything on'
step '1 rail on' || fail 'the mouse sent nothing with everything on; check the mouse, then: run install again and restart'

control auto
for _ in $(seq 60); do [ "$(ports)" = 'suspended suspended' ] && [ "$(users)" = 0 ] && break; sleep 1; done
[ "$(users)" = 0 ] || fail "the rail stayed on ($(users) users, USB-C $(ports)); nothing was tested"
sleep 5
step '2 rail off' && off=works || off=dead
replug || true
step '3 rail off, plugged in again' && again=works || again=dead
still=$(users)

control on
for _ in $(seq 20); do [ "$(users)" -gt 0 ] && break; sleep 1; done
sleep 3; echo 'The rail is on again.'
if ! step '4 rail on again'; then replug || true; step '5 rail on again, plugged in again' && back=works || back=dead; else back=works; fi

if [ "$still" != 0 ]; then v='UNCLEAR: the rail came on during the test'
elif [ $off = works ] && [ $again = works ]; then v='NOT NEEDED: the mouse works with no Linux user on the rail'
elif [ $back = works ]; then v="NEEDED: with the rail off the mouse was $off, after plugging in again $again; with it on it works"
else v='UNCLEAR: the mouse did not come back with the rail on'; fi
say "RESULT: $v"
echo "Log: $L. Restart when you like; the normal device tree is back."
