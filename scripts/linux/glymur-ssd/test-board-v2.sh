#!/bin/bash
# Tests the device tree meant for Linux itself (second version) on the menu entry
# "Ubuntu on SSD: linux-next, upstream device tree (test)".
#   sudo bash test-board-v2.sh install   from glymur-tools/board-v2/ on the stick, then boot that entry
#   sudo bash ~/test-board-v2.sh check   save your work first
#   sudo bash ~/test-board-v2.sh idle    both USB-C ports empty, save your work first
#   sudo bash ~/test-board-v2.sh uefi    write one UEFI variable, read it back, delete it
#   sudo bash ~/test-board-v2.sh restore the old device tree back
# notes/docs/linux-runbook-2027-01-01.md, step 6; the older modes: notes/docs/linux-runbook-board-v2-2026-12-27.md
set -u
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
N=mahua-hp-omnibook-5-bf1xxx.dtb
T=/boot/glymur-dtb-next/$N
OLD=/var/lib/glymur-dtb-next-before-v2.dtb
SUM=538af25c6533becc6b71993b6a0e415eb552ccd9db682fdca0ce5ce2696d6da8
fail() { echo "RESULT: FAIL: $*"; exit 1; }
case "${1:-}" in
install)
    [ "$(sha256sum < "$HERE/$N" | cut -d' ' -f1)" = "$SUM" ] || fail "$HERE/$N is missing or damaged"
    [ -f "$T" ] || fail "no $T: the linux-next kernel is not installed"
    [ -f "$OLD" ] || cp -L "$T" "$OLD" || fail 'could not keep the old device tree'
    cp "$HERE/$N" "$T" && sync && cmp "$HERE/$N" "$T" || fail 'copying; run restore'
    home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
    [ "$HERE" = "$home" ] || install -o "$SUDO_USER" -m 755 "${BASH_SOURCE[0]}" "$HERE/check-efivars-write.sh" "$home/"
    echo 'RESULT: OK. Boot "linux-next, upstream device tree (test)", then: sudo bash ~/test-board-v2.sh uefi' ;;
restore)
    [ -f "$OLD" ] || fail 'nothing to restore'
    cp "$OLD" "$T" && sync && cmp "$OLD" "$T" || fail copying
    rm -f -- "$OLD"; echo 'RESULT: OK, the old device tree is back' ;;
check)
    r=$(od -An -v -tx1 /proc/device-tree/soc@0/pinctrl@f100000/gpio-reserved-ranges | tr -d ' \n')
    [ "$r" = 00000004000000020000000a000000020000002c000000040000004100000001 ] || fail "this boot does not use the new device tree ($r)"
    mkdir -p /var/log/glymur; L=/var/log/glymur/board-v2-$(date +%Y%m%dT%H%M%S).txt
    mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug
    bad=
    d=$(cat /sys/kernel/debug/devices_deferred 2>/dev/null); [ -z "$d" ] || bad="$bad deferred: $d;"
    ip route show default | grep -q . || bad="$bad no network;"
    grep -q '^connected$' /sys/class/drm/card*-eDP-1/status 2>/dev/null || bad="$bad no panel;"
    p=$(cat /sys/kernel/debug/qcom_socinfo/hardware_platform 2>/dev/null)
    {
        uname -r; echo "== platform type: ${p:-not readable} (40, or a name with CRD, is what HP's firmware sets)"
        grep -H . /sys/devices/soc0/{family,machine,revision,soc_id} 2>/dev/null
        echo "== deferred: ${d:-none}"
        echo '== rails'; cat /sys/kernel/debug/regulator/regulator_summary
        echo '== kernel errors'; journalctl -k -b --no-pager -p err -o cat | head -60
        echo '== pins, started'
    } > "$L" 2>&1
    sync
    echo "platform type: ${p:-not readable}"
    echo 'Reading the six pins that are no longer reserved. If the laptop restarts now, one of them is locked.'
    # The PMICs and the audio DSP have pins of the same names: read only the SoC's chip.
    pins=$(awk '/^gpiochip/ { soc = /f100000\.pinctrl/ } soc && /^ *gpio(6|7|27|90|91|139) /' /sys/kernel/debug/gpio)
    printf '%s\n== pins, finished\n' "$pins" >> "$L"; sync
    echo "$pins"
    n=$(printf '%s\n' "$pins" | grep -c gpio)
    [ "$n" = 6 ] || bad="$bad $n of 6 pins shown;"
    chmod 644 "$L"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}" | tee -a "$L"
    echo "Log: $L. Now the list by hand in the runbook." ;;
idle)
    # LDO3_F: HP also powers the SSD from it, Linux only the USB-C ports. Kept awake, they hide that.
    [ -n "$(find /proc/device-tree/ -path '*ldo7/regulator-always-on' 2>/dev/null)" ] || fail 'this boot does not use the newest device tree'
    ls -d /sys/class/typec/port*-partner >/dev/null 2>&1 && fail 'unplug both USB-C ports first'
    mkdir -p /var/log/glymur; L=/var/log/glymur/board-v2-idle-$(date +%Y%m%dT%H%M%S).txt
    mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug
    say() { echo "$*" | tee -a "$L"; }
    users() { awk -v r="$1" '$1 == r { print $2; exit }' /sys/kernel/debug/regulator/regulator_summary; }
    ssd() { dd if=/dev/nvme0n1 of=/dev/null bs=4M count=256 skip=$((RANDOM % 4096)) iflag=direct status=none; }
    ports='/sys/bus/platform/devices/a600000.usb /sys/bus/platform/devices/a800000.usb'
    awake() { for u in $ports; do echo on > "$u/power/control"; done; }
    trap awake EXIT
    since=$(date '+%F %T'); bad=
    say "$(uname -r), LDO3_F users before: $(users vreg_l3f0), LDO7_B: $(users vreg_l7b0)"; sync
    for u in $ports; do echo auto > "$u/power/control"; done
    for i in $(seq 60); do
        [ "$(cat /sys/bus/platform/devices/a[68]00000.usb/power/runtime_status | sort -u)" = suspended ] && break; sleep 1
    done
    say "USB-C ports after $i s: $(cat /sys/bus/platform/devices/a[68]00000.usb/power/runtime_status | xargs); LDO3_F users: $(users vreg_l3f0), LDO7_B: $(users vreg_l7b0)"
    [ "$(users vreg_l3f0)" = 0 ] || bad="$bad LDO3_F stayed on, so nothing was tested;"
    [ "$(users vreg_l7b0)" = 1 ] || bad="$bad LDO7_B not on;"
    sync
    echo 'The rail is off. If the laptop freezes now, that is the answer: hold the power key, then tell me.'
    for n in 1 2 3; do ssd && say "SSD read $n: ok" || bad="$bad SSD read $n;"; sleep 20; done
    read -r -p 'Is the picture normal, and does it stay so while you move the pointer? [y/n] ' a; say "picture: $a"
    [ "$a" = y ] || bad="$bad picture;"
    awake
    { echo '== kernel'; journalctl -k -b --no-pager -o short-precise --since "$since"; } >> "$L"
    chmod 644 "$L"; echo "RESULT: ${bad:+FAIL:}${bad:-PASS}" | tee -a "$L"; echo "Log: $L" ;;
uefi)
    # The secure firmware needs two clocks to store a variable. The *_ignore_unused options keep every clock on.
    grep -q ignore_unused /proc/cmdline && fail 'this boot keeps every clock on, so it would show nothing. Update the menu on the stick'
    case "$(uname -r)" in *next*) ;; *) fail "this is $(uname -r), not the linux-next entry" ;; esac
    c=$(od -An -v -tx1 "$(find /proc/device-tree/ -path '*clock-controller@100000/protected-clocks' 2>/dev/null)" 2>/dev/null | tr -d ' \n')
    [ "$c" = 000000b6000000bb ] && tree='with the two clocks' || tree='without the two clocks'
    mkdir -p /var/log/glymur; L=/var/log/glymur/board-v2-uefi-$(date +%Y%m%dT%H%M%S).txt
    { uname -r; cat /proc/cmdline; echo "device tree: $tree ($c)"; } > "$L"
    t=$(date +%s%N); bash "$HERE/check-efivars-write.sh" 2>&1 | tee -a "$L"; t=$(( ($(date +%s%N) - t) / 1000000 ))
    if grep -q '^PASS: written' "$L"; then r='PASS: written'; else r='FAIL: not written'; fi
    bash "$HERE/check-efivars-write.sh" --delete 2>&1 | tee -a "$L" | grep 'FAIL: delete' > /dev/null && r="$r, but not deleted again"
    { echo '== kernel errors'; journalctl -k -b --no-pager -p err -o cat | head -60; } >> "$L"
    chmod 644 "$L"; echo "RESULT: $r, $tree, $t ms in all" | tee -a "$L"; echo "Log: $L" ;;
*) sed -n 2,9p "${BASH_SOURCE[0]}"; exit 1 ;;
esac
