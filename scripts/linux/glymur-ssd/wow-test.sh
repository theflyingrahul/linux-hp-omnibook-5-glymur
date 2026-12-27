#!/usr/bin/env bash
set -u
# Practice sleeps with wake-over-wireless on: does ath12k keep its firmware up?
#   sudo bash wow-test.sh ROUNDS SECONDS
# Never sleeps again before Wi-Fi answers; stops at the first problem.
N=${1:-1} SEC=${2:-3}
[ "$(id -u)" = 0 ] || exit 1
if [ -z "${WOW_INH:-}" ]; then export WOW_INH=1; exec systemd-inhibit --what=sleep:idle:handle-lid-switch --why='driver test' bash "$0" "$@"; fi
OUT=/var/log/glymur/wow-test-$(date +%Y%m%dT%H%M%S).txt
exec > >(tee "$OUT") 2>&1
D=/sys/module/suspend/parameters/pm_test_delay; DW=$(cat $D); MW=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/power/mem_sleep)
W=$(iw dev | awk '/Interface/ {print $2; exit}'); PHY=phy$(iw dev "$W" info | awk '/wiphy/ {print $2}')
trap 'echo none >/sys/power/pm_test; echo $DW >$D; echo $MW >/sys/power/mem_sleep; iw phy $PHY wowlan disable; echo "restored; $(iw phy $PHY wowlan show)"; sync' EXIT
up() { [ $(( $(cat /sys/class/net/$W/flags) & 1 )) = 1 ] && GW=$(ip route show default dev "$W" | awk '{print $3; exit}') && [ -n "$GW" ] && ping -c1 -W1 -I "$W" "$GW" >/dev/null 2>&1; }
uname -r; up || { echo 'Wi-Fi is not up: not started'; exit 1; }
[ "$(cat /sys/class/power_supply/qcom-battmgr-bat/capacity)" -ge 20 ] || { echo 'battery low'; exit 1; }
echo "$SEC" >$D; echo s2idle >/sys/power/mem_sleep
for n in $(seq "$N"); do
    iw phy "$PHY" wowlan enable magic-packet || { echo 'cannot turn WoWLAN on'; exit 1; }
    echo "== round $n $(date +%T): $(iw phy $PHY wowlan show | tr '\n' ' ')"
    s0=$(iw dev "$W" link | awk '/Connected/ {print "connected"}'); T=$(dmesg | tail -1 | awk -F'[][]' '{print $2 + 0}'); sync; journalctl --sync
    snap() { awk '{c = 0; for (i = 2; i <= 13; i++) c += $i; $1 = $1; if ($0 ~ /wake|msmgpio|PME|pdc|smp2p|glink|mbox/) print $1, c, $(NF-2), $(NF-1), $NF}' /proc/interrupts; }
    snap >/tmp/wow-irq0; awk 'NR > 1 {print $1, $3}' /sys/kernel/debug/wakeup_sources | sort >/tmp/wow-ws0
    echo platform >/sys/power/pm_test; echo mem >/sys/power/state; rc=$?; echo none >/sys/power/pm_test
    for i in $(seq 0 60); do up && break; sleep 0.5; done
    up && w="answers after $((i / 2)) s" || w='NOT BACK after 30 s'
    L=$(dmesg | awk -F'[][]' -v t="$T" '$2 + 0 > t')
    if echo "$L" | awk -F'[][]' '/suspend debug: Waiting/ {a = $2} /link up/ && a && !b {b = $2} END {exit !(b - a < '"$SEC"')}'; then
        echo "ENDED EARLY; pm_wakeup_irq: $(cat /sys/power/pm_wakeup_irq 2>/dev/null || echo none)"
        echo "$L" | grep -i 'wakeup from IRQ'
        awk 'NR > 1 {print $1, $3}' /sys/kernel/debug/wakeup_sources | sort | diff /tmp/wow-ws0 - | grep '^>' | sed 's/^/  wakeup source /'
        snap | diff /tmp/wow-irq0 - | grep '^>' | sed 's/^/  interrupt /'
    fi
    # A silent filter once hid everything: no log is an error too.
    echo "$L" | grep -q 'PM: suspend exit' || { echo 'STOP: no kernel log of this round'; exit 1; }
    echo "$L" | awk -F'[][]' '/suspend debug: Waiting/ {a = $2 + '"$SEC"'} /Restarting tasks: Done/ {b = $2} END {printf "wake to running programs: %.2f s\n", b - a}'
    echo "firmware loads: $(echo "$L" | grep -c 'fw_version'); tries to put it to sleep: $(( $(echo "$L" | grep -c 'htc suspend not complete') + 1 ))"
    echo "$L" | grep -E 'ath12k|mhi|wlo1|1bf0000|0004:|noirq (suspend|resume) of|(early|late) .* of devices|(^|\] PM: )(resume|suspend) of|suspend exit|WARNING|Unbalanced' | grep -vE 'link up|suspend exit|htc suspend' | cut -c1-170
    echo "round $n: rc $rc, Wi-Fi $w; link before: ${s0:-none}"
    echo "$L" | grep -qE 'WARNING|Oops|failed to|no mission mode|crashed|System error|-110|-108' && { echo 'STOP: errors above'; exit 1; }
    [ $rc = 0 ] && up || { echo 'STOP'; exit 1; }
    sync; sleep 2
done
echo "all $N rounds done"
