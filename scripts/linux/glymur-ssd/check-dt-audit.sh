#!/usr/bin/env bash
# Checks for kernel -27's device tree audit (notes/docs/dt-audit-2026-12-15.md):
# the RPMh rails Linux controls, NVMe and the panel with both USB-C ports
# idle, the GPU's clock range under load, and SCMI CPU frequency scaling.
#   bash check-dt-audit.sh
# Read-only apart from a 1 GiB read from the NVMe. Writes ~/dt-audit-<time>.txt.
set -u
OUT="$HOME/dt-audit-$(date +%Y%m%dT%H%M%S).txt"
exec > >(tee "$OUT") 2>&1
[ "$(id -u)" -ne 0 ] || { echo 'run as your normal user' >&2; exit 1; }
sudo -v || exit 1
step() { printf '\n=== %s\n' "$*"; }
ask() { read -r -p "$* [Enter] " _; }
klog_mark() { sudo journalctl -k -b --no-pager -o short-monotonic | wc -l; }
klog_since() { sudo journalctl -k -b --no-pager -o short-monotonic | tail -n +"$(( $1 + 1 ))"; }

step "kernel and device tree"
uname -r
tr -d '\0' </proc/device-tree/model; echo
grep -o 'glymur-dtb[^ ]*\|dtb=[^ ]*' /proc/cmdline || true

step "RPMh rails (regulator_summary)"
# Expected always on: LDO1_C LDO1_F LDO2_F_E0 LDO2_F_E1 LDO3_F LDO4_C LDO4_F
# LDO4_H LDO7_B LDO15_B LDO18_B; LDO2_F_E0 at 936 mV.
sudo grep -E '^ *(regulator|vreg_)' /sys/kernel/debug/regulator/regulator_summary
for r in /sys/class/regulator/regulator.*; do
    n=$(cat "$r/name" 2>/dev/null)
    case "$n" in vreg_*) printf '%-20s state=%-8s uV=%-8s users=%s\n' "$n" \
        "$(cat "$r/state" 2>/dev/null)" "$(cat "$r/microvolts" 2>/dev/null)" \
        "$(cat "$r/num_users" 2>/dev/null)";;
    esac
done

step "USB-C idle: NVMe and panel"
ask "Unplug everything from BOTH USB-C ports (the USB-A stick stays), then press"
# dwc3 forbids runtime PM by default (power/control=on), so the controllers
# never idle unless allowed; allow it for this step, restore it afterwards.
usbc=$(ls -d /sys/bus/platform/devices/a600000.usb /sys/bus/platform/devices/a800000.usb \
    /sys/bus/platform/devices/a600000.usb/xhci-hcd.*.auto /sys/bus/platform/devices/a800000.usb/xhci-hcd.*.auto 2>/dev/null)
declare -A ctl
for u in $usbc; do
    ctl[$u]=$(cat "$u/power/control")
    printf '%s control=%s runtime=%s\n' "${u##*/}" "${ctl[$u]}" "$(cat "$u/power/runtime_status" 2>/dev/null)"
    echo auto | sudo tee "$u/power/control" >/dev/null
done
echo "waiting 60 s for the USB-C controllers to go idle (runtime PM allowed)"
sleep 60
for u in $usbc; do
    printf '%s runtime=%s\n' "${u##*/}" "$(cat "$u/power/runtime_status" 2>/dev/null)"
done
m=$(klog_mark)
root=$(findmnt -n -o SOURCE / | sed 's/p[0-9]*$//')
echo "reading 1 GiB from $root (O_DIRECT)"
sudo dd if="$root" of=/dev/null bs=4M count=256 iflag=direct status=none && echo 'NVMe read OK' || echo 'NVMe read FAILED'
for c in /sys/class/drm/card*-eDP-*; do printf '%s status=%s enabled=%s\n' "${c##*/}" "$(cat "$c/status")" "$(cat "$c/enabled")"; done
ask "Is the panel still showing a normal picture? Note it, then press"
klog_since "$m" | grep -iE 'nvme|pcie|qcom-pcie|edp|msm_dp|dpu|regulator|error|fail' | head -30
echo "(no lines above = no errors while idle)"
for u in $usbc; do echo "${ctl[$u]}" | sudo tee "$u/power/control" >/dev/null; done
ask "Plug a USB device into each USB-C port in turn: does it still work? Note it, then press"
klog_since "$m" | grep -iE 'dwc3|xhci|usb [0-9]|ucsi|error' | tail -15

step "GPU clock range"
d=$(ls -d /sys/class/devfreq/*.gpu 2>/dev/null | head -1)
echo "available: $(cat "$d/available_frequencies")"
echo "max_freq:  $(cat "$d/max_freq")"
gl=$(command -v glmark2 glmark2-es2-wayland glmark2-wayland | head -1)
if [ -n "$gl" ]; then
    m=$(klog_mark)
    peak=0
    "$gl" --off-screen >"$HOME/glmark2-dt-audit.txt" 2>&1 &
    g=$!
    while kill -0 "$g" 2>/dev/null; do
        f=$(cat "$d/cur_freq"); [ "$f" -gt "$peak" ] && peak=$f
        sleep 0.5
    done
    echo "glmark2: $(grep -i 'glmark2 Score' "$HOME/glmark2-dt-audit.txt")"
    echo "highest GPU clock seen: $peak"
    klog_since "$m" | grep -iE 'adreno|a8xx|a6xx|gmu|hang|fault|recover|msm' | head -20
    echo "(no lines above = no GPU faults)"
else
    echo 'glmark2 not installed: sudo apt install glmark2-es2-wayland glmark2-wayland'
fi
command -v sensors >/dev/null && sensors 2>/dev/null | grep -A6 -i 'omnibook\|ec' | head -12

step "SCMI CPU frequency"
printf 'arm,no-completion-irq: %s\n' "$( [ -e /proc/device-tree/firmware/scmi/arm,no-completion-irq ] && echo set || echo absent)"
sudo journalctl -k -b --no-pager | grep -iE 'arm-scmi|scmi_protocol|timed out' | head -20
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    printf '%s driver=%s min=%s max=%s\n' "${p##*/}" "$(cat "$p/scaling_driver")" \
        "$(cat "$p/cpuinfo_min_freq")" "$(cat "$p/cpuinfo_max_freq")"
done
echo "idle:"; for p in /sys/devices/system/cpu/cpufreq/policy*; do printf '  %s cur=%s\n' "${p##*/}" "$(cat "$p/scaling_cur_freq")"; done
for i in $(seq 0 11); do taskset -c "$i" timeout 5 sh -c 'while :; do :; done' & done
sleep 3
echo "busy:"; for p in /sys/devices/system/cpu/cpufreq/policy*; do printf '  %s cur=%s\n' "${p##*/}" "$(cat "$p/scaling_cur_freq")"; done
wait

step "done"
echo "saved $OUT"
