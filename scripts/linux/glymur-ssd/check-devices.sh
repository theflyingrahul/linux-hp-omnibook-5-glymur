#!/usr/bin/env bash
set -u

# What is this laptop's hardware doing under Linux? Read-only, a few
# seconds. Devices without a driver, then what each driver offers
# userspace. See README.md.
#   sudo bash check-devices.sh

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
LOG=/var/log/glymur
mkdir -p "$LOG"
OUT="$LOG/devices-$(date +%Y%m%dT%H%M%S).txt"
exec > >(tee "$OUT") 2>&1
sect() { printf '\n==== %s\n' "$*"; }
val() { [ -r "$1" ] && head -c 200 "$1" 2>/dev/null | tr '\0\n' '  '; }

uname -r; val /sys/firmware/devicetree/base/model; echo

sect 'devices without a driver'
# These have no driver by design: containers, memory, and children that
# their parent's driver handles.
skip='simple-bus|simple-mfd|syscon|mmio-sram|fixed-clock|opp-|cache|idle-state|shared-dma-pool|reserved|psci|interrupt-map|scmi-shmem|coresight|pil-reloc|cmd-db|smem$|spmi-pmic$'
n=0
for d in /sys/bus/{platform,i2c,spi,spmi,soundwire,serial,pci,usb,auxiliary,apr,gprbus,rpmsg,slimbus,tee,mhi,typec,sdca,nvmem}/devices/*; do
    [ -e "$d" ] && [ ! -e "$d/driver" ] || continue
    c=$(val "$d/of_node/compatible"); bus=${d#/sys/bus/}; bus=${bus%%/*}
    case "$bus" in
        platform|spmi) [ -n "$c" ] || continue ;;
        i2c|usb) case "${d##*/}" in i2c-*|usb*|*:*) [ "$bus" = usb ] && [ -e "$d/bInterfaceClass" ] || continue ;; esac ;;
        typec|nvmem) continue ;;
    esac
    printf '%s' "$c" | grep -qE "$skip" && continue
    n=$((n + 1)); printf '%-10s %-42s %s\n' "$bus" "${d##*/}" "$c"
done
echo "$n without a driver"
echo "deferred: $(cat /sys/kernel/debug/devices_deferred 2>/dev/null | tr '\n' ' ')"

sect 'battery current limiting, power limits, throttling'
for h in /sys/class/hwmon/hwmon*; do
    printf '%-28s' "$(cat "$h/name")"
    for f in "$h"/{in,curr,power,fan}*_input; do [ -r "$f" ] && printf ' %s=%s' "$(basename "$f" _input)" "$(cat "$f" 2>/dev/null || echo error)"; done
    echo
done | grep -vE '_thermal +$'
for p in /sys/class/powercap/*/; do
    [ -r "$p/name" ] || continue
    printf '%-28s energy=%s' "$(cat "$p/name")" "$(val "$p/energy_uj")"
    for f in "$p"/constraint_*_power_limit_uw; do [ -r "$f" ] && printf ' %s=%s' "$(basename "$f" _power_limit_uw)" "$(cat "$f" 2>/dev/null || echo unreadable)"; done
    echo
done
grep -H . /sys/class/devfreq/*/{governor,cur_freq,max_freq} 2>/dev/null | sed 's,/sys/class/devfreq/,,'
find /sys/devices/system/cpu/cpufreq/ -name 'scaling_max_freq' -exec grep -H . {} + 2>/dev/null

sect 'power supplies'
for s in /sys/class/power_supply/*; do echo "${s##*/}: online=$(val "$s/online") status=$(val "$s/status") type=$(val "$s/usb_type")"; done

sect 'security and trusted firmware'
ls -d /dev/tpm* /dev/tee* /dev/hwrng 2>&1
echo "TEE services: $(ls /sys/bus/tee/devices 2>/dev/null | tr '\n' ' ')"
echo "random: $(val /sys/class/misc/hw_random/rng_current)  watchdog: $(ls -d /sys/class/watchdog/* 2>/dev/null | xargs -r -n1 basename | tr '\n' ' ')$(val /sys/class/watchdog/watchdog0/identity) state=$(val /sys/class/watchdog/watchdog0/state)"
systemctl show -p RuntimeWatchdogUSec -p RebootWatchdogUSec 2>/dev/null

sect 'video, camera, accelerators'
for v in /sys/class/video4linux/video*; do [ -e "$v" ] && echo "${v##*/}: $(val "$v/name")"; done
ls -d /dev/accel/* /dev/fastrpc-* /dev/dri/render* 2>&1
for r in /sys/class/remoteproc/remoteproc*; do echo "$(val "$r/name"): $(val "$r/state")"; done

sect 'what userspace sees'
U="${SUDO_USER:-}"
if [ -n "$U" ] && [ "$U" != root ]; then
    as() { timeout 8 sudo -u "$U" XDG_RUNTIME_DIR="/run/user/$(id -u "$U")" "$@" 2>&1; }
    echo '--- UPower'; as upower -d | grep -E 'Device:|state|percentage|online|icon|charge-' | head -24
    echo '--- power profiles'; as powerprofilesctl list | head -12
    echo '--- audio'; as wpctl status | sed -n '/^Audio/,/^Video/p' | head -30
    echo '--- cameras'; as wpctl status | sed -n '/^Video/,/^Settings/p' | head -16
    echo '--- keyboard backlight'; as busctl --system call org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower EnumerateKbdBacklights
fi
echo '--- Bluetooth'; timeout 8 bluetoothctl show 2>&1 | grep -E 'Controller|Powered|Roles|UUID' | head -20
echo '--- firmware updates (list only)'; timeout 8 fwupdmgr get-devices --no-unreported-check --no-metadata-check 2>&1 | grep -E '[├└]─|Current version|Update State' | head -30

sect 'missing firmware files and errors in this boot'
journalctl -k -b --no-pager -o cat | grep -E 'Direct firmware load|failed to load firmware' | sort | uniq -c
journalctl -k -b -p err --no-pager -o cat | cut -c1-160 | sort | uniq -c | sort -rn | head -30
echo; echo "RESULT: $n devices without a driver, listed in the log"
echo "log: $OUT"
