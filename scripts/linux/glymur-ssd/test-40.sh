#!/usr/bin/env bash
set -u

# What changed in kernel -40, in one command that goes on where it stopped:
#   sudo bash test-40.sh [--status | --again STEP]
# ssd (the kernel sets its latency limit, its link reaches L1.2), charger (shown as
# connected), npu (Qualcomm reworked its driver), sleep (one short one, and the
# first two things again). docs/linux-runbook-2027-01-01.md

STEPS="ssd charger npu sleep"
KREL=7.4.0-glymur-40
case "${1:-}" in '' | --status | --again) ;; *) echo 'usage: test-40.sh [--status | --again STEP]'; exit 1 ;; esac
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-40; LOG=/var/log/glymur; SUM=$LOG/test-40-summary.txt
PS=/sys/class/power_supply
SSD=0005:01:00.0
mkdir -p "$S" "$LOG"
done_() { [ -e "$S/$1.done" ]; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
klog() { journalctl -k -b --no-pager -o cat; }
title() { printf '\n######## %s\n' "$*"; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first (\"Ubuntu on SSD\")"; exit 1; }

counter() {
    local c=/sys/kernel/debug/pcie@1b40000/link_transition_count
    [ -r "$c" ] || c=$(ls -d /sys/kernel/debug/*pcie*1b40000*/link_transition_count 2>/dev/null | head -1)
    [ -r "$c" ] && awk '/L1.2/ {print $NF; exit}' "$c"
}
# The register and the link, without changing anything.
link() {
    local v a b
    v=$(setpci -s "$SSD" ECAP_LTR+4.l 2>/dev/null)
    a=$(counter); sleep 25; b=$(counter)
    echo "latency limit ${v:-not readable}; L1.2 entered ${a:+$((b - a))} times in 25 s"
    [ "$v" = 10031003 ] || { bad="$bad latency limit is ${v:-not readable}, not 10031003;"; return; }
    [ -n "$a" ] || { bad="$bad no link counter;"; return; }
    [ "$b" -gt "$a" ] || bad="$bad the link did not reach L1.2;"
}
ssd() {
    local bad=
    klog | grep -F 'maximum LTR latency' || bad="$bad the kernel did not report setting it;"
    link
    dd if=/dev/nvme0n1 of=/dev/null bs=1M count=512 iflag=direct 2>&1 | tail -1
    if klog | grep -iE 'nvme.*(timeout|reset controller|error)|pcie.*error'; then bad="$bad SSD or PCI Express errors;"; fi
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
online() { local p n=0; for p in "$PS"/*/online; do [ "$(cat "$p" 2>/dev/null)" = 1 ] && n=1; done; echo "$n"; }
supplies() { local p; for p in "$PS"/*/online; do printf '  %s=%s' "$(basename "$(dirname "$p")")" "$(cat "$p" 2>/dev/null)"; done; echo "  battery $(cat $PS/qcom-battmgr-bat/status)"; }
charger() {
    local bad= on off i0 i1
    read -r -p 'Plug the charger in, wait 5 s, then Enter. ' _
    on=$(online); supplies
    [ "$on" = 1 ] || bad="$bad not shown as connected;"
    i0=$(awk '/pmic_glink|glink-native|battmgr/ {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) n += $i} END {print n + 0}' /proc/interrupts)
    sleep 10
    i1=$(awk '/pmic_glink|glink-native|battmgr/ {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) n += $i} END {print n + 0}' /proc/interrupts)
    echo "  firmware messages in 10 s: $((i1 - i0))"
    [ $((i1 - i0)) -lt 2000 ] || bad="$bad a flood of firmware messages;"
    read -r -p 'Pull the charger out, wait 5 s, then Enter. ' _
    off=$(online); supplies
    [ "$off" = 0 ] || bad="$bad still shown as connected without it;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
npu() { NPU_RPC=new bash "$HERE/check-npu-run.sh"; }
sleep_() {
    local bad= n0 n1 f0 f1 w=
    [ "$(systemctl is-enabled suspend.target 2>/dev/null)" != masked ] || systemctl unmask sleep.target suspend.target
    n0=$(cat /sys/power/suspend_stats/success); f0=$(cat /sys/power/suspend_stats/fail)
    read -r -p 'Save your work. Close the lid for two minutes, open it, log in, then Enter. ' _
    n1=$(cat /sys/power/suspend_stats/success); f1=$(cat /sys/power/suspend_stats/fail)
    echo "sleeps: $((n1 - n0)) worked, $((f1 - f0)) failed"
    [ "$n1" -gt "$n0" ] || bad="$bad it did not sleep;"
    for _ in $(seq 20); do grep -qx up /sys/class/net/wl*/operstate 2>/dev/null && { w=1; break; }; sleep 1; done
    if [ -n "$w" ]; then echo "Wi-Fi is back"; else bad="$bad Wi-Fi did not come back;"; fi
    klog | grep -q 'CMD timeout' && bad="$bad the audio DSP stopped answering;"
    link
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
run() {
    local s=$1 r
    title "$2"
    "$3" 2>&1 | tee "$LOG/test-40-$s.txt"
    r=$(grep -h '^RESULT' "$LOG/test-40-$s.txt" | tail -1 | sed 's/^RESULT: //')
    echo "${r:-no result}" > "$S/$s.done"
    printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$s" "${r:-no result}" >> "$SUM"; sync
}

done_ ssd || run ssd "the SSD's link (1 minute, hands off)" ssd
done_ charger || run charger 'the charger' charger
done_ npu || run npu 'the NPU (2 minutes, hands off)' npu
done_ sleep || run sleep 'one short sleep' sleep_
echo; status
echo 'Next step: docs/linux-runbook-2027-01-01.md'
