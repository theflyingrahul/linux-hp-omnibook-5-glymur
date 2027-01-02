#!/usr/bin/env bash
set -u
# Can the laptop wake itself at a set time? Uses the timer of HP's charger
# firmware (notes/docs/wake-timer-2027-01-02.md).
#   sudo bash test-wake-timer.sh            about 3 minutes
#   sudo bash test-wake-timer.sh MINUTES    one sleep of that length, with its power use
# On kernel -41 it loads the driver from the boot stick's kit first.
[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
LEN=${1:-1}; case "$LEN" in *[!0-9]*|'') echo 'minutes, please' >&2; exit 1 ;; esac
SYS=${SYS:-/sys}; HERE=$(cd "$(dirname "$0")" && pwd)
LOG=${LOG:-/var/log/glymur}; mkdir -p "$LOG"; OUT=$LOG/wake-timer-$(date +%Y%m%dT%H%M%S).txt
exec > >(tee "$OUT") 2>&1
BAT=$SYS/class/power_supply/qcom-battmgr-bat
find_rtc() { local r; for r in "$SYS"/class/rtc/rtc*; do case "$(cat "$r/name" 2>/dev/null)" in *rtc-glink*|*rtc_glink*) basename "$r"; return 0 ;; esac; done; return 1; }
energy() { cat "$BAT/energy_now" 2>/dev/null || echo 0; }
asleep() { python3 -c 'import time; print(int(time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)))'; }
deep() { awk '/^Accumulated Duration/ {print int($3 / 19200000)}' "$SYS/kernel/debug/qcom_stats/cxsd" 2>/dev/null || true; }
echo "$(uname -r), $(date), battery $(cat "$BAT/status" 2>/dev/null)"

if ! RTC=$(find_rtc); then
    KO=$HERE/rtc-qcom-glink-$(uname -r).ko
    if ! modprobe rtc-qcom-glink 2>/dev/null; then
        [ -f "$KO" ] || { echo "RESULT: not done: no driver for this kernel ($KO)"; exit 1; }
        insmod "$KO" || { echo 'RESULT: FAIL: the driver does not load'; dmesg | tail -5; exit 1; }
    fi
    # It waits one second for an answer that HP's firmware does not give
    for _ in 1 2 3 4 5 6; do sleep 1; RTC=$(find_rtc) && break; done
fi
if [ -z "${RTC:-}" ]; then echo 'RESULT: FAIL: the firmware offers no timer'; dmesg | grep -iE 'rtc|glink' | tail -8; exit 1; fi
echo "timer: $RTC ($(cat "$SYS/class/rtc/$RTC/name")), the clock stays rtc0"
[ -e "$SYS/class/rtc/$RTC/wakealarm" ] || { echo 'RESULT: FAIL: it has no alarm'; exit 1; }

if [ $# -eq 0 ]; then
    echo; echo '== 1. awake: an alarm in 10 seconds'
    t0=$(date +%s)
    timeout 40 rtcwake -u -d "$RTC" -m on -s 10; rc=$?
    t=$(( $(date +%s) - t0 ))
    if [ "$rc" -ne 0 ] || [ "$t" -lt 8 ] || [ "$t" -gt 15 ]; then
        echo "RESULT: FAIL: the alarm did not come as set (code $rc after $t s)"
        rtcwake -u -d "$RTC" -m disable >/dev/null 2>&1
        exit 1
    fi
    echo "came after $t s"
fi

echo; echo "== $([ $# -eq 0 ] && echo '2. ')asleep for $LEN minute(s)"
[ "$(systemctl is-enabled suspend.target 2>/dev/null)" != masked ] || systemctl unmask sleep.target suspend.target
echo 'The screen goes dark. Leave the laptop alone; it should come back by itself.'
echo "If it is still asleep $((LEN + 1)) minutes from now, press a key."
sync; sleep 3
a0=$(asleep) e0=$(energy) d0=$(deep) n0=$(cat "$SYS/power/suspend_stats/success" 2>/dev/null || echo 0)
rtcwake -u -d "$RTC" -m no -s $((LEN * 60)) >/dev/null || { echo 'RESULT: FAIL: the alarm could not be set'; exit 1; }
systemctl suspend
for _ in $(seq $((LEN * 60 + 120))); do
    [ "$(cat "$SYS/power/suspend_stats/success" 2>/dev/null || echo 0)" -gt "$n0" ] && break
    sleep 1
done
sleep 2
a=$(( $(asleep) - a0 )) e=$(energy) d=$(deep)
rtcwake -u -d "$RTC" -m disable >/dev/null 2>&1
echo "asleep $a s${d:+, in the deepest state $((d - d0)) s}; interrupt noted: $(cat "$SYS/power/pm_wakeup_irq" 2>/dev/null || echo none)"
if [ "$(cat "$BAT/status" 2>/dev/null)" = Discharging ] && [ "$a" -ge 1200 ]; then
    echo "average power asleep: $(( (e0 - e) * 36 / a / 10 )) mW"
fi
dmesg | grep -iE 'PM: suspend (entry|exit)|Triggering wakeup|wow wakeup' | tail -6
want=$((LEN * 60))
if [ "$a" -lt 5 ]; then echo 'RESULT: not done: it did not sleep'
elif [ "$a" -lt $((want - 15)) ]; then echo "RESULT: not clear: something else woke it after $a s; try again"
elif [ "$a" -le $((want + 10)) ]; then echo 'RESULT: PASS: the timer woke it'
else echo "RESULT: FAIL: the timer did not wake it ($a s instead of about $want)"; fi
echo "log: $OUT"
