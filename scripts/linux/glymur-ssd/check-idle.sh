#!/usr/bin/env bash
set -u

# Which devices save power while the laptop is AWAKE and idle, and whether they
# still do after a sleep. Reads only; one minute, hands off:
#   sudo bash check-idle.sh
# Run it once after a fresh boot and once after a sleep: a link that lost its
# power saving in the resume shows only in the second run. On battery it also
# gives the power. notes/docs/device-power-2026-12-27.md

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
SECS=50
LOG=/var/log/glymur; mkdir -p "$LOG"
OUT=$LOG/idle-$(date +%Y%m%dT%H%M%S).txt
exec > >(tee "$OUT") 2>&1
BAT=/sys/class/power_supply/qcom-battmgr-bat
sect() { printf '\n== %s\n' "$*"; }
bad=
echo "$(uname -r), up $(cut -d. -f1 /proc/uptime) s, sleeps so far: $(cat /sys/power/suspend_stats/success), battery $(cat $BAT/status) $(cat $BAT/capacity) %"

sect 'PCIe links: speed, and which power-saving states are on'
for d in 0004:00:00.0 0004:01:00.0 0005:00:00.0 0005:01:00.0; do
    v=$(lspci -s "$d" -vv 2>/dev/null)
    a=$(echo "$v" | sed -n 's/.*LnkCtl:\s*ASPM \([^;]*\);.*/\1/p'); l=$(echo "$v" | sed -n 's/.*L1SubCtl1:\s*//p')
    printf '%s %-24s now %s, ASPM %s, %s\n' "$d" "$(echo "$v" | head -1 | cut -d: -f3 | cut -c2-25)" \
        "$(echo "$v" | sed -n 's/.*LnkSta:\s*\([^,]*, Width x[0-9]*\).*/\1/p')" "${a:-?}" "${l:-no L1 substates}"
    case "$a" in *L1*) ;; *) bad="$bad $d has no L1;" ;; esac
    case "$l" in *ASPM_L1.2+*) ;; *) bad="$bad $d has no L1.2;" ;; esac
done

counts() {
    local f
    for f in /sys/kernel/debug/*pcie*/link_transition_count; do
        [ -r "$f" ] && echo "$(basename "$(dirname "$f")") $(grep -E 'L1 |L1.1 |L1.2 ' "$f" | awk '{print $NF}' | paste -sd' ')"
    done
}
# Time each device spent runtime suspended, ms
susp() { local f; for f in /sys/bus/{platform,pci,usb,soundwire,i2c}/devices/*/power/runtime_suspended_time; do [ -r "$f" ] && echo "$(cat "$f") ${f%/power/*}"; done; }
energy() { local z; for z in /sys/class/powercap/qcom-spel*; do [ -r "$z/energy_uj" ] && echo "$(cat "$z/name") $(cat "$z/energy_uj")"; done; }
genidle() { awk '/^S[0-9]/ {print $2, $3; exit}' "/sys/kernel/debug/pm_genpd/$1/idle_states" 2>/dev/null; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sect "measuring $SECS s: do not touch anything"
counts > "$T/c0"; susp > "$T/s0"; energy | sort > "$T/e0"; g0=$(genidle power-domain-system); i0=$(awk '/^intr/ {print $2}' /proc/stat)
s=0; n=0
for _ in $(seq $((SECS / 5))); do sleep 5; s=$((s - $(cat $BAT/power_now))); n=$((n + 1)); done
counts > "$T/c1"; susp > "$T/s1"; energy | sort > "$T/e1"; g1=$(genidle power-domain-system); i1=$(awk '/^intr/ {print $2}' /proc/stat)
[ "$(cat $BAT/status)" = Discharging ] && awk -v p="$s" -v n="$n" 'BEGIN {printf "battery: %.2f W on average\n", p / n / 1e6}'
echo "interrupts: $(( (i1 - i0) / SECS )) a second"
echo "whole chip idle (time ms, entries) before: ${g0:-?}, after: ${g1:-?}"
echo 'power by domain, W:'; join "$T/e0" "$T/e1" | awk -v t=$SECS '$3 > $2 {printf "  %-6s %.2f\n", $1, ($3 - $2) / t / 1e6}'

sect 'times each link entered L1, L1.1 and L1.2 (all 0 = never saved power)'
join "$T/c0" "$T/c1" | awk '{print "  " $1 ": L1 " $5 - $2 ", L1.1 " $6 - $3 ", L1.2 " $7 - $4}'

sect 'NVMe: its own low-power states'
echo "allowed wake-up time: $(cat /sys/module/nvme_core/parameters/default_ps_max_latency_us) us"
if command -v nvme >/dev/null; then
    nvme id-ctrl /dev/nvme0 2>/dev/null | grep -E '^ps +[0-9]' | cut -c1-110
    nvme get-feature /dev/nvme0 -f 0x0c -H 2>/dev/null | grep -m1 -i 'Autonomous Power State Transition Enable'
else echo 'nvme-cli is missing (sudo apt install nvme-cli)'; fi

sect 'devices that never slept in that time ("off" = Linux is not allowed to)'
join -1 2 -2 2 <(sort -k2 "$T/s0") <(sort -k2 "$T/s1") | while read -r d a b; do
    [ $((b - a)) -lt 1000 ] || continue
    st=$(cat "$d/power/runtime_status" 2>/dev/null); [ "$st" = active ] || continue
    c=$(cat "$d/power/control"); [ "$c" = on ] && c=off || c=allowed
    printf '  %-34s %-8s %s\n' "$(basename "$d")" "$c" "$(basename "$(readlink "$d/driver" 2>/dev/null)" 2>/dev/null)"
done

echo
echo "RESULT: ${bad:+FAIL:}${bad:-PASS: both PCIe links may use every power-saving state}"
echo "log: $OUT"
