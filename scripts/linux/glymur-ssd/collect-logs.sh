#!/usr/bin/env bash
set -u

# Packs what the next kernel build needs into one archive: the test logs, and
# the journals of the last boots of the kernels named below. Changes nothing.
#   sudo bash collect-logs.sh [RELEASE PATTERN]     default: -38 to -41 and linux-next
# The archive goes to glymur-logs/ on the boot stick, or to the home folder if
# the stick is not plugged in or is full. MAC addresses, SSIDs and UUIDs are
# replaced, but it is private all the same: do not publish it.

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=${1:-7.4.0-@(glymur-3[89]|glymur-4[01]|next-*)}
H=$(getent passwd "$SUDO_USER" | cut -d: -f6)
T=$(mktemp -d); STICK=; MNT=
cleanup() { [ -n "$MNT" ] && umount "$MNT" && rmdir "$MNT"; rm -rf "$T"; }
trap cleanup EXIT
N=glymur-logs-$(date +%Y%m%dT%H%M%S); D=$T/$N; mkdir -p "$D/journal"
redact() {
    sed -E -e 's/\b([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b/xx:xx:xx:xx:xx:xx/g' \
        -e 's/\b[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\b/<uuid>/g' \
        -e "s/(SSID|ssid)[ :=]+.*/\\1 <ssid>/; s/connection '[^']*'/connection '<name>'/g; s/network '[^']*'/network '<name>'/g"
}

n=0
while read -r b; do
    rel=$(journalctl -k -b "$b" -o cat --no-pager 2>/dev/null | grep -m1 -oE 'Linux version [^ ]+' | cut -d' ' -f3)
    # shellcheck disable=SC2053
    [[ "$rel" == $KREL ]] || continue
    t=$(journalctl -b "$b" -o short-iso --no-pager 2>/dev/null | tail -1 | cut -c1-19 | tr -d ':-')
    f=$D/journal/$t-${b:0:8}-${rel##*-}
    journalctl -k -b "$b" -o short-precise --no-pager 2>/dev/null | redact > "$f-kernel.txt"
    journalctl -b "$b" -o short-precise --no-pager 2>/dev/null |
        grep -E 'pipewire|wireplumber|gsd-media|systemd-(sleep|logind|suspend|shutdown)|NetworkManager|ModemManager|gnome-shell\[|test-[34][0-9]|check-|suspend-test' | redact > "$f-services.txt"
    n=$((n + 1)); echo "boot ${b:0:8}, $rel, ended $t: $(wc -l < "$f-kernel.txt") kernel lines"
done < <(journalctl --list-boots --no-pager 2>/dev/null | awk '{print $2}' | tail -30)
echo "$n boots"

mkdir "$D/var-log-glymur"; cp -p /var/log/glymur/* "$D/var-log-glymur/" 2>/dev/null
cp -rp /var/log/glymur/adrenotop-* /var/log/glymur/follow-up-* "$D/var-log-glymur/" 2>/dev/null
cp -p /var/lib/glymur/good-boot "$D/" 2>/dev/null
cp -rp /var/lib/glymur-test-3[6789] /var/lib/glymur-test-4[01] /var/lib/glymur-collect-39 "$D/" 2>/dev/null
# Memory dumps of the audio DSP: they hold HP's firmware, so never publish them.
cp -rp /var/log/glymur/adsp-restart /var/log/glymur/dsp-dump-* "$D/" 2>/dev/null
for d in "$H"/*/.work/k3[678]-* "$H"/*/*/.work/k3[678]-*; do [ -d "$d" ] && cp -rp "$d" "$D/$(basename "$d")" && echo "with $d"; done
cp "$H"/power-devices-*.txt "$D/" 2>/dev/null
find "$D" -type f -size +80M -print -delete | sed 's/^/left out, too large: /'

# As it is now: useful if a fault is still there.
{
    uname -r; tr -d '\0' < /sys/firmware/devicetree/base/model; echo; date; uptime
    echo; grep . /sys/devices/system/cpu/cpufreq/policy*/{scaling_governor,scaling_cur_freq,cpuinfo_avg_freq,scaling_max_freq} 2>/dev/null
    echo; grep -s . /sys/power/suspend_stats/* ; systemctl is-enabled suspend.target
    echo; cat /proc/asound/cards; amixer -c 0 contents 2>/dev/null
    echo; cat /sys/kernel/debug/devices_deferred 2>/dev/null
    echo; cat /etc/libinput/local-overrides.quirks 2>/dev/null; ls -la /boot/vmlinuz-glymur* /boot/glymur-dtb* 2>/dev/null
} | redact > "$D/now.txt" 2>&1

(cd "$T" && tar -cJf "$N.tar.xz" "$N") || { echo 'packing failed'; exit 1; }
S=$(stat -c %s "$T/$N.tar.xz")
P=$(blkid -L 'UBUNTU 26_0' 2>/dev/null)
if [ -n "$P" ]; then
    STICK=$(findmnt -n -o TARGET "$P" | head -1)
    if [ -z "$STICK" ]; then MNT=$(mktemp -d); if mount "$P" "$MNT"; then STICK=$MNT; else rmdir "$MNT"; MNT=; fi; fi
fi
OUT=$H/$N.tar.xz
if [ -n "$STICK" ] && [ "$(df -B1 --output=avail "$STICK" | tail -1)" -gt $((S + 5000000)) ] &&
    mkdir -p "$STICK/glymur-logs" && cp "$T/$N.tar.xz" "$STICK/glymur-logs/" && sync &&
    cmp -s "$T/$N.tar.xz" "$STICK/glymur-logs/$N.tar.xz"; then
    echo "On the stick: glymur-logs/$N.tar.xz, $((S / 1000000)) MB"
else
    cp "$T/$N.tar.xz" "$OUT" && chown "$SUDO_USER:" "$OUT" && echo "Not on the stick; saved as $OUT, $((S / 1000000)) MB"
fi
