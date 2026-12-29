#!/usr/bin/env bash
# Remember the kernel and device tree of this start if it is a good one. The
# last good one becomes the boot menu's fallback when something new is
# installed (install-kernel.sh). Run by the boot report 60 s after each start.
#   sudo glymur-good-boot [--show]
set -u
STATE=/var/lib/glymur/good-boot
BOOT=/boot
[ "${1:-}" != --show ] || { cat "$STATE" 2>/dev/null || echo 'no good start recorded yet'; exit 0; }
[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
[ ! -e /run/glymur-installed ] || { echo 'something was installed since this start; record unchanged'; exit 0; }

# Which entry was started: the menu says it; older menus only start the newest or the next kernel
case " $(cat /proc/cmdline) " in
    *' glymur.entry=fallback '*) s=.old ;;
    *) s= ;;
esac
kernel=$(readlink "$BOOT/vmlinuz-glymur$s"); tree=$(readlink "$BOOT/glymur-dtb$s"); initrd=$(readlink "$BOOT/initrd-glymur$s")
[ "$kernel" = "vmlinuz-$(uname -r)" ] && [ -d "$BOOT/$tree" ] || { echo "$(uname -r) is not the daily kernel or its fallback; not recorded"; exit 0; }

bad=
has() { local n=$1; shift; "$@" >/dev/null 2>&1 || bad="$bad $n"; }
input() { grep -q "Name=\"hid-over-i2c $1" /proc/bus/input/devices; }
state() { grep -lx "$1" /sys/class/remoteproc/*/name | xargs -r dirname | while read -r d; do cat "$d/state"; done | grep -qx running; }
has display grep -qx connected /sys/class/drm/card*-eDP-1/status
has GPU test -e /dev/dri/renderD128
has keyboard input '.*Keyboard'
has touchpad input '.*Touchpad'
has Wi-Fi sh -c 'ls -d /sys/class/net/*/wireless'
has audio-DSP state adsp
has battery test -e /sys/class/power_supply/qcom-battmgr-bat
crash=$(journalctl -k -b --no-pager -o cat | grep -cE 'Oops|Internal error|BUG:|SError Interrupt|CMD timeout|blocked for more than')
# One missing part is allowed, a crash is not
if [ "$crash" -gt 0 ] || [ "$(wc -w <<< "$bad")" -gt 1 ]; then
    echo "not a good start: $crash crash messages, missing:${bad:- nothing}; record unchanged"
    exit 1
fi
mkdir -p "${STATE%/*}"
printf 'KERNEL=%s\nTREE=%s\nINITRD=%s\nWHEN=%s\n' "$kernel" "$tree" "$initrd" "$(date '+%F %T')" > "$STATE.new" && mv "$STATE.new" "$STATE"
echo "good start: $kernel with $tree${bad:+, missing:$bad}"
