#!/bin/bash
# Tests the device tree meant for Linux itself (second version) on the menu entry
# "Ubuntu on SSD: linux-next, upstream device tree (test)".
#   sudo bash test-board-v2.sh install   from glymur-tools/board-v2/ on the stick, then boot that entry
#   sudo bash ~/test-board-v2.sh check   save your work first
#   sudo bash ~/test-board-v2.sh restore the old device tree back
# docs/linux-runbook-board-v2-2026-12-27.md
set -u
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
N=mahua-hp-omnibook-5-bf1xxx.dtb
T=/boot/glymur-dtb-next/$N
OLD=/var/lib/glymur-dtb-next-before-v2.dtb
SUM=91708da9ba0f39b5a5d32151ba2b5b6c8fc39e25a44e0c9c8e78afa3a5258c45
fail() { echo "RESULT: FAIL: $*"; exit 1; }
case "${1:-}" in
install)
    [ "$(sha256sum < "$HERE/$N" | cut -d' ' -f1)" = "$SUM" ] || fail "$HERE/$N is missing or damaged"
    [ -f "$T" ] || fail "no $T: the linux-next kernel is not installed"
    [ -f "$OLD" ] || cp -L "$T" "$OLD" || fail 'could not keep the old device tree'
    cp "$HERE/$N" "$T" && sync && cmp "$HERE/$N" "$T" || fail 'copying; run restore'
    home=$(getent passwd "$SUDO_USER" | cut -d: -f6)
    [ "$HERE" = "$home" ] || install -o "$SUDO_USER" -m 755 "${BASH_SOURCE[0]}" "$home/test-board-v2.sh"
    echo 'RESULT: OK. Boot "linux-next, upstream device tree (test)", then: sudo bash ~/test-board-v2.sh check' ;;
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
*) sed -n 2,7p "${BASH_SOURCE[0]}"; exit 1 ;;
esac
