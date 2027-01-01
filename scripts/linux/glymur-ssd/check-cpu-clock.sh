#!/usr/bin/env bash
set -u

# Does the CPU really run at the speed Linux asks for? The reported frequency
# is only the request; this compares it with the cycle counter. 15 s.
#   sudo bash check-cpu-clock.sh
# On -36, after many suspends, both clusters stayed at one speed whatever was
# asked (notes/docs/runbook-results-36-2026-12-26.md). Run it first after a fresh
# boot, then again after a suspend.

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
command -v perf >/dev/null || { echo 'perf is missing'; exit 1; }
P=/sys/devices/system/cpu/cpufreq
OUT=/var/log/glymur/cpu-clock-$(date +%Y%m%dT%H%M%S).txt
mkdir -p /var/log/glymur
declare -A GOV MAX
for p in 0 6; do GOV[$p]=$(cat $P/policy$p/scaling_governor); MAX[$p]=$(cat $P/policy$p/scaling_max_freq); done
# Not the limits: writing them back would make them a limit of the user, which boost cannot pass
restore() { local p; for p in 0 6; do echo "${GOV[$p]}" > $P/policy$p/scaling_governor; done; }
trap restore EXIT
# The nearest level the driver has: anything between two is rounded up
level() { tr ' ' '\n' < $P/policy"$1"/scaling_available_frequencies | awk -v w="$2" 'NF { d = $1 > w ? $1 - w : w - $1; if (b == "" || d < b) { b = d; f = $1 } } END { print f }'; }
real() {
    perf stat -x, -C "$1" -e cycles -- taskset -c "$1" timeout 1 sh -c 'while :; do :; done' 2>&1 | awk -F, '/cycles/ {printf "%.0f", $1 / 1e6}'
}
{
    echo "$(uname -r), up $(cut -d. -f1 /proc/uptime) s, sleeps $(cat /sys/power/suspend_stats/success), $(cat /sys/class/power_supply/qcom-battmgr-bat/status)"
    bad=0 seen=
    for p in 0 6; do
        echo userspace > $P/policy$p/scaling_governor
        for f in $(level $p 902400) $(level $p "$([ $p = 0 ] && echo 2073600 || echo 2208000)") "${MAX[$p]}"; do
            echo "$f" > $P/policy$p/scaling_setspeed; sleep 0.3
            r=$(real "$p"); w=$((f / 1000))
            printf 'cpu%s: asked %4d MHz, runs at %4d MHz\n' "$p" "$w" "$r"
            [ "$r" -gt $((w * 85 / 100)) ] && [ "$r" -lt $((w * 115 / 100)) ] || bad=$((bad + 1))
            seen="$seen $r"
        done
    done
    [ "$bad" -eq 0 ] && echo 'RESULT: PASS' || echo "RESULT: FAIL: $bad of 6 speeds not followed"
} | tee "$OUT"
