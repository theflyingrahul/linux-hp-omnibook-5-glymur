#!/usr/bin/env bash
set -u

# Compares two sets of Wi-Fi board data: the installed one (HP's file) and the
# public one of linux-firmware, each twice. See README.md. Nothing on the disk
# changes: the public file is mounted over the installed one and goes away.
#   sudo bash test-wifi-board.sh [FILE]      about 4 minutes, Wi-Fi drops meanwhile

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
NEW="${1:-/usr/local/share/glymur/board-2-linux-firmware.bin}"
OLD=/usr/lib/firmware/updates/ath12k/QCC2072/hw1.0/board-2.bin
URL="${URL:-http://ports.ubuntu.com/ubuntu-ports/ls-lR.gz}"
OUT="/var/log/glymur/wifi-board-$(date +%Y%m%dT%H%M%S).txt"
die() { echo "$*" >&2; exit 1; }
[ -f "$NEW" ] && [ -f "$OLD" ] || die "missing: $NEW or $OLD"
grep -q 'subsystem-vendor=103c,subsystem-device=8ef3' "$NEW" || die "$NEW has no entry for this laptop"
mountpoint -q "$OLD" && die 'still mounted from an earlier run: restart first'
IF=$(basename "$(ls -d /sys/class/net/wl* 2>/dev/null | head -1)"); [ -n "$IF" ] || die 'no Wi-Fi'
MOD=ath12k_wifi7; lsmod | grep -q "^$MOD" || MOD=ath12k
mkdir -p /var/log/glymur; exec > >(tee "$OUT") 2>&1

up() { local i; for ((i = 0; i < 45; i++)); do ip -4 addr show dev "$IF" 2>/dev/null | grep -q 'inet ' && return 0; sleep 1; done; return 1; }
load() { modprobe -r "$MOD" && { case "$1" in public) mount --bind "$NEW" "$OLD" ;; *) true ;; esac; } && modprobe "$MOD"; }
back() { trap - EXIT INT TERM; mountpoint -q "$OLD" && { modprobe -r "$MOD"; umount "$OLD"; modprobe "$MOD"; }; echo "Saved to $OUT"; }
trap back EXIT; trap 'exit 130' INT TERM

# the mean of five readings; "?" if the driver gives none
signal() { for _ in 1 2 3 4 5; do iw dev "$IF" link; sleep 1; done | awk '/signal:/ {s += $2; n++} END {if (n) printf "%d", s / n; else printf "?"}'; }

FAILED= FREQS=
for t in installed public installed public; do
    mountpoint -q "$OLD" && { modprobe -r "$MOD"; umount "$OLD"; }
    load "$t" || die "$t: the driver did not load again; restart the laptop"
    up || { echo "$t: no connection within 45 s"; FAILED="$FAILED $t"; continue; }
    sleep 5
    l=$(iw dev "$IF" link)
    s=$(signal); f=$(echo "$l" | awk '/freq/ {print $2}'); FREQS="$FREQS ${f:-?}"
    r=; for _ in 1 2 3; do r="$r $(curl -s -m 20 -o /dev/null -w '%{speed_download}' "$URL" | awk '{printf "%.0f", $1 * 8 / 1e6}')"; done
    printf '%-9s %s MHz, signal %s dBm, rx %s, tx %s, download%s Mbit/s\n' "$t" "${f:-?}" "$s" \
        "$(echo "$l" | sed -n 's/.*rx bitrate: \([0-9.]*\).*/\1/p')" "$(echo "$l" | sed -n 's/.*tx bitrate: \([0-9.]*\).*/\1/p')" "$r"
done
if [ -n "$FAILED" ]; then echo "RESULT: FAIL: no connection with:$FAILED"
elif [ "$(printf '%s\n' $FREQS | sort -u | wc -l)" -gt 1 ]; then echo "RESULT: not comparable, the channel changed ($FREQS ): run it again"
else echo 'RESULT: compare the lines; the public file is good enough if it is not worse in both rounds'; fi
