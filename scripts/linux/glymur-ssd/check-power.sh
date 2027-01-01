#!/usr/bin/env bash
set -u

# Power on battery, to compare with Windows (scripts/windows/power-profile.ps1
# measures the same phases there). Hands off, 4 minutes:
#   sudo bash check-power.sh             idle, bright screen, Wi-Fi off, full load
#   sudo bash check-power.sh --connected one sleep of 10 minutes with everything
#                                        plugged in: errors, power, all back?
# Sets the screen's brightness and Wi-Fi for its phases and puts them back.
# notes/docs/power-comparison-2026-12-27.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
LOG=/var/log/glymur; mkdir -p "$LOG"
OUT=$LOG/power-$(date +%Y%m%dT%H%M%S).txt
exec > >(tee "$OUT") 2>&1
BAT=/sys/class/power_supply/qcom-battmgr-bat
BL=$(ls -d /sys/class/backlight/* 2>/dev/null | head -1)
[ "$(cat $BAT/status)" = Discharging ] || { echo 'unplug the charger first'; exit 1; }
klog() { journalctl -k --no-pager -o cat --since "@$1"; }
ERR='error -|-71|over-current|not responding|timed out|timeout|cannot enable|failed|disabled by hub|I/O error|reset (high|Super|full)'
devices() { lsusb | cut -d' ' -f7- | sort; }
monitors() { grep -l '^connected' /sys/class/drm/card*-DP-*/status 2>/dev/null | sed 's#.*/card[0-9]*-##; s#/status##' | paste -sd' '; }
energy() { local z; for z in /sys/class/powercap/qcom-spel*; do [ -r "$z/energy_uj" ] && echo "$(cat "$z/name") $(cat "$z/energy_uj")"; done | sort; }
clocks() { cat /sys/devices/system/cpu/cpufreq/policy{0,6}/cpuinfo_avg_freq 2>/dev/null | awk '{printf "%s%.1f", s, $1 / 1e6; s = "/"}'; }
T=$(mktemp -d)
# phase NAME SECONDS: the battery's reading lags, so the first 20 s do not count
phase() {
    local s=0 n=0 end; sleep 20
    energy > "$T/a"; end=$((SECONDS + $2))
    while [ $SECONDS -lt $end ]; do sleep 5; s=$((s - $(cat $BAT/power_now))); n=$((n + 1)); done
    energy > "$T/b"
    printf '%-22s battery %5.2f W |' "$1" "$(awk -v s=$s -v n=$n 'BEGIN {print s / n / 1e6}')"
    join "$T/a" "$T/b" | awk -v t="$2" '$1 ~ /^(sys|soc|cl0|cl1|igpu|wlan|usb1|usb2)$/ {printf " %s %.2f", $1, ($3 - $2) / t / 1e6}'
    echo " | CPU $(clocks) GHz"
}
echo "$(uname -r), battery $(cat $BAT/capacity) %, brightness $(cat "$BL/brightness") of $(cat "$BL/max_brightness")"
echo 'USB:'; devices | sed 's/^/  /'; echo "monitors: $(monitors)"

if [ "${1:-}" = --connected ]; then
    bad=
    [ "$(systemctl is-enabled suspend.target)" = masked ] && { echo 'suspend is masked: run check-suspend.sh first'; exit 1; }
    t0=$(date +%s)
    echo; echo 'Awake for a minute, hands off.'; phase 'everything connected' 40
    klog "$t0" | grep -iE "$ERR" | sort | uniq -c | sort -rn | head -10 > "$T/err"
    if [ -s "$T/err" ]; then echo 'errors while awake:'; cat "$T/err"; bad="$bad errors while awake;"; fi
    devices > "$T/d0"; m0=$(monitors); q=/sys/kernel/debug/qcom_stats/cxsd
    c0=$(awk -F': *' '/^Accumulated Duration/ {print $2}' $q); e0=$(cat $BAT/energy_now 2>/dev/null)
    s0=$(python3 -c 'import time; print(time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC))')
    # Not by the lid: logind ignores it while a second screen is connected, and
    # closed after a sleep has begun, it ends that sleep.
    echo 'It goes to sleep by itself in 5 s. Leave the lid OPEN and everything plugged in.'
    echo 'After 10 minutes, HOLD one key for half a second.'
    t1=$(date +%s); sync; n0=$(cat /sys/power/suspend_stats/success)
    (sleep 5; systemctl suspend) &
    for _ in $(seq 120); do sleep 1; [ "$(cat /sys/power/suspend_stats/success)" -gt "$n0" ] && break; done
    [ "$(cat /sys/power/suspend_stats/success)" -gt "$n0" ] || { echo 'RESULT: FAIL: no sleep within 2 minutes'; exit 1; }
    echo "woken by interrupt $(cat /sys/power/pm_wakeup_irq 2>/dev/null): $(grep -E "^ *$(cat /sys/power/pm_wakeup_irq 2>/dev/null):" /proc/interrupts | awk '{print $NF}')"
    ew=$(cat $BAT/energy_now 2>/dev/null); sleep 25
    c1=$(awk -F': *' '/^Accumulated Duration/ {print $2}' $q); e1=$ew
    s1=$(python3 -c 'import time; print(time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC))')
    awk -v a="$s0" -v b="$s1" -v c="$c0" -v d="$c1" -v e="${e0:-0}" -v f="${e1:-0}" 'BEGIN {z = b - a; printf "asleep %.0f s, deepest state %.1f %% of it, %.2f W on average\n", z, z ? 100 * (d - c) / 19.2e6 / z : 0, z ? (e - f) * 3600 / z / 1e6 : 0; exit z < 240}' ||
        bad="$bad woke early;"
    devices > "$T/d1"; m1=$(monitors)
    if ! cmp -s "$T/d0" "$T/d1"; then echo 'USB devices differ after the sleep:'; diff "$T/d0" "$T/d1"; bad="$bad USB devices missing;"; fi
    [ "$m0" = "$m1" ] || bad="$bad monitors: '$m0' before, '$m1' after;"
    ip route show default | grep -q . || bad="$bad no network;"
    klog "$t1" | grep -iE "$ERR" | sort | uniq -c | sort -rn | head -14 > "$T/err"
    [ -s "$T/err" ] && { echo 'messages around the sleep:'; cat "$T/err"; }
    rm -rf "$T"; echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"; echo "log: $OUT"; exit 0
fi

b0=$(cat "$BL/brightness"); w0=$(nmcli radio wifi 2>/dev/null); L=
restore() { echo "$b0" > "$BL/brightness"; [ "$w0" = enabled ] && nmcli radio wifi on; [ -n "$L" ] && kill $L 2>/dev/null; rm -rf "$T"; }
trap restore EXIT
[ -n "$(monitors)" ] && echo 'note: a monitor is connected; the Windows numbers must have it too'
echo; echo 'Hands off for 4 minutes. Watts:'
echo 1 > "$BL/brightness"; phase 'idle, darkest' 40
nmcli radio wifi off; phase 'idle, Wi-Fi off' 30; [ "$w0" = enabled ] && nmcli radio wifi on
cat "$BL/max_brightness" > "$BL/brightness"; phase 'idle, brightest' 30
echo 1 > "$BL/brightness"
for _ in $(seq "$(nproc)"); do nice sh -c 'while :; do :; done' & L="$L $!"; done
phase 'full load, 12 threads' 45
echo "log: $OUT"
