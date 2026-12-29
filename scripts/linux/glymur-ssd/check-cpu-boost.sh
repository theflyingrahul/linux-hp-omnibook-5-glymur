#!/usr/bin/env bash
# The boost speeds with one to six busy cores of the fast cluster, then 45 s
# of full load and one more burst. Stops at 100 C. 90 s.
#   sudo bash check-cpu-boost.sh
[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
P=/sys/devices/system/cpu/cpufreq; B=/sys/class/power_supply/qcom-battmgr-bat
hot() { for z in /sys/class/thermal/thermal_zone*; do case "$(cat $z/type)" in cpu-*) cat $z/temp;; esac; done | sort -n | tail -1; }
mhz() { perf stat -x, -C "$1" -e cycles -- sleep 1 2>&1 | awk -F, '/cycles/{printf "%.0f",$1/1e6}'; }
boost_status() { if [ -r "$P/boost" ]; then cat "$P/boost"; else echo 'no software switch'; fi; }
L=
trap 'kill $L 2>/dev/null' EXIT
trap 'exit 130' INT TERM
load() { L=; for c in $1; do taskset -c $c sh -c 'while :; do :; done' & L="$L $!"; done; }
stop() { kill $L 2>/dev/null; wait $L 2>/dev/null; L=; }
echo "boost $(boost_status), limit $(cat $P/policy6/scaling_max_freq), governor $(cat $P/policy6/scaling_governor), $(cat $B/status)"
for s in "6" "6 7" "6 7 8" "6 7 8 9" "6 7 8 9 10 11"; do
  load "$s"; sleep 1; m=$(mhz 6); echo "busy [$s]: runs at $m MHz, asked $(cat $P/policy6/scaling_cur_freq), $(($(hot)/1000)) C"; stop; sleep 4
done
echo "== all 12 cores, 45 s"; load "0 1 2 3 4 5 6 7 8 9 10 11"; e=$((SECONDS+45)); n=0; top=0
while [ $SECONDS -lt $e ]; do
  m=$(mhz 6); t=$(hot); [ $t -gt $top ] && top=$t; n=$((n+1))
  [ $((n%5)) = 1 ] && echo "$((45-e+SECONDS)) s: cpu6 runs $m, asked $(cat $P/policy6/scaling_cur_freq), cpu0 asked $(cat $P/policy0/scaling_cur_freq), $((t/1000)) C, $(($(cat $B/power_now)/-1000)) mW"
  [ $t -ge 100000 ] && { echo 'STOPPED at 100 C'; break; }
done
stop; echo "hottest $((top/1000)) C"; sleep 10; load 6; sleep 1; echo "burst 10 s later: $(mhz 6) MHz, $(($(hot)/1000)) C"; stop
echo "boost $(boost_status), limit $(cat $P/policy6/scaling_max_freq)"
journalctl -k -b --no-pager -o cat | grep -iE 'CMD timeout|thermal.*critical|cpufreq|SError' | tail -5
