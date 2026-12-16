#!/usr/bin/env bash
set -u

# A/B power test of the memory-latency devfreq read-back interval.
#   sudo bash check-memlat-power.sh [minutes-per-window] [cycles]
# On battery, desktop idle: alternates the default interval and 1000 ms,
# logging the CPUCP mailbox interrupt rate and the mean battery power of
# each window, then restores the original intervals. See README.md.

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
MIN="${1:-3}"
CYC="${2:-3}"
BAT=/sys/class/power_supply/qcom-battmgr-bat
OUT="/var/log/glymur/memlat-power-$(date +%Y%m%dT%H%M%S).txt"
mkdir -p /var/log/glymur
exec > >(tee "$OUT") 2>&1

files=(/sys/class/devfreq/*/polling_interval)
[ -e "${files[0]}" ] || { echo 'no devfreq polling_interval'; exit 1; }
declare -A orig
for f in "${files[@]}"; do orig[$f]=$(cat "$f"); done
restore() { for f in "${files[@]}"; do echo "${orig[$f]}" > "$f"; done; }
trap restore EXIT

echo "kernel $(uname -r), $(date)"
grep -H . "${files[@]}"
echo "status $(cat $BAT/status), capacity $(cat $BAT/capacity 2>/dev/null)%"
if [ "$(cat $BAT/status)" != Discharging ]; then
    echo 'the charger is in: unplug it for a power reading'
    exit 1
fi

irqs() { awk '/cpucp/ {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) s += $i} END {print s + 0}' /proc/interrupts; }
setint() { for f in "${files[@]}"; do echo "$1" > "$f"; done; }

window() {
    local label=$1 val=$2 n=0 sum=0 i0 i1 p t0 t1
    if [ "$val" = default ]; then restore; else setint "$val"; fi
    sleep 20
    i0=$(irqs); t0=$(date +%s)
    for ((s = 0; s < MIN * 60; s += 5)); do
        p=$(cat $BAT/power_now)
        sum=$((sum + ${p#-})); n=$((n + 1))
        sleep 5
    done
    i1=$(irqs); t1=$(date +%s)
    awk -v l="$label" -v r=$(((i1 - i0) / (t1 - t0))) -v s="$sum" -v n="$n" \
        -v b="$(cat /sys/class/backlight/*/brightness 2>/dev/null | head -1)" \
        'BEGIN { printf "%-8s irq/s %6d  mean power %5.2f W  (%d samples, backlight %s)\n", l, r, s / n / 1e6, n, b }'
}

for ((c = 1; c <= CYC; c++)); do
    echo "== cycle $c of $CYC"
    window default default
    window 1000ms 1000
done
echo "log: $OUT"
