#!/usr/bin/env bash
set -u
# Real sleeps with wake-over-wireless on. You close the lid or press a key; the
# script reports each sleep. Ctrl+C ends it. WoWLAN is off again afterwards.
#   sudo bash wow-sleep.sh [SLEEPS]      default 3
N=${1:-3}
[ "$(id -u)" = 0 ] || { echo 'run with sudo'; exit 1; }
OUT=/var/log/glymur/wow-sleep-$(date +%Y%m%dT%H%M%S).txt
exec > >(tee "$OUT") 2>&1
[ "$(systemctl is-enabled suspend.target)" != masked ] || { echo 'sleep is switched off: sudo systemctl unmask sleep.target suspend.target'; exit 1; }
[ "$(cat /sys/power/pm_test | grep -o '\[.*\]')" = '[none]' ] || { echo 'pm_test is on'; exit 1; }
W=$(iw dev | awk '/Interface/ {print $2; exit}'); PHY=phy$(iw dev "$W" info | awk '/wiphy/ {print $2}')
BAT=/sys/class/power_supply/qcom-battmgr-bat
up() { [ $(( $(cat /sys/class/net/$W/flags) & 1 )) = 1 ] && GW=$(ip route show default dev "$W" | awk '{print $3; exit}') && [ -n "$GW" ] && ping -c1 -W1 -I "$W" "$GW" >/dev/null 2>&1; }
aop() { awk -F': *' '/^Accumulated Duration/ {print $2 + 0}' "/sys/kernel/debug/qcom_stats/$1"; }
off() { python3 -c 'import time; print(int((time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)) * 10))'; }
# Seconds that stand still while asleep: it may sleep again before Wi-Fi is back.
mono() { python3 -c 'import time; print(int(time.monotonic()))'; }
P=$(cat /sys/power/pm_debug_messages)
trap 'iw phy $PHY wowlan disable; echo $P >/sys/power/pm_debug_messages; echo "WoWLAN off again. Log: $OUT"; sync' EXIT
trap 'exit 0' INT TERM
up || { echo 'Wi-Fi is not connected'; exit 1; }
iw phy "$PHY" wowlan enable magic-packet || exit 1
echo 1 >/sys/power/pm_debug_messages
echo "$(uname -r), battery $(cat $BAT/status) $(cat $BAT/capacity) %, $(iw phy $PHY wowlan show | tr '\n' ' ')"
for n in $(seq "$N"); do
    echo; echo ">>> Sleep $n of $N: ready. Do not close the lid again before the next 'ready'."
    s=$(cat /sys/power/suspend_stats/success); c=$(aop cxsd); d=$(aop ddr); o=$(off); e=$(cat $BAT/energy_now 2>/dev/null || echo 0); T=$(dmesg | tail -1 | awk -F'[][]' '{print $2 + 0}'); sync
    while [ "$(cat /sys/power/suspend_stats/success)" = "$s" ]; do sleep 0.5; done
    t0=$(mono); while ! up && [ $(( $(mono) - t0 )) -lt 60 ]; do sleep 0.5; done
    up && w="answers after $(( $(mono) - t0 )) s" || w='NOT back after 60 s'
    z=$(( $(off) - o )); L=$(dmesg | awk -F'[][]' -v t="$T" '$2 + 0 > t')
    # Read before the gauge updates it is stale: it does so every 10 s.
    sleep 11; e1=$(cat $BAT/energy_now 2>/dev/null || echo 0)
    echo "asleep $((z / 10)) s; deepest state $(( ($(aop cxsd) - c) / 19200000 )) s; memory asleep $(( ($(aop ddr) - d) / 19200000 )) s; battery $(( (e - e1) / 1000 )) mWh"
    echo "$L" | awk -F'[][]' '/resume from suspend-to-idle/ {a = $2} /Restarting tasks: Done/ {b = $2} END {printf "wake to running programs: %.1f s\n", b - a}'
    echo "Wi-Fi $w; firmware loads $(echo "$L" | grep -c fw_version); wake-ups on the way: $(echo "$L" | grep -c 'Timekeeping suspended')"
    echo "$L" | grep 'wakeup from IRQ' | sed 's/.*IRQ //' | while read -r i; do awk -v i="$i:" '$1 == i {print "woken by IRQ " i, $(NF-3), $(NF-2), $(NF-1), $NF}' /proc/interrupts; done
    echo "$L" | grep -E 'htc suspend|WARNING|failed to|no mission mode|crashed|System error' | cut -c1-150
    up || { echo 'STOP: Wi-Fi is not back. Wait for it before you close the lid again.'; exit 1; }
done
echo; echo 'All done.'
