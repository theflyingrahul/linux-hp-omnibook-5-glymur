#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo 'sudo bash test-39-follow-up.sh [--all | --cpu | --headset | --sleep | --inventory]'
}

case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    ''|--all|--cpu|--headset|--sleep|--inventory) ;;
    *) usage >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || { usage >&2; exit 2; }
[ "$(id -u)" -eq 0 ] || { echo 'Run with sudo.' >&2; exit 1; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
files=(test-39-follow-up.sh check-cpu-boost.sh record-sleeps.py)
clean_scratch() {
    local path=$1 file
    cd /
    for file in "${files[@]}"; do rm -f -- "$path/$file"; done
    rmdir -- "$path"
}
if [ "${GLYMUR_FOLLOW_UP_LOCAL:-}" != 1 ]; then
    usb_uuid=
    if [[ "$here" = */glymur-tools/follow-up-39 ]] &&
            [ "$(findmnt -n -o FSTYPE --target "$here")" = vfat ]; then
        usb_uuid=$(findmnt -n -o UUID --target "$here" || true)
    fi
    scratch=$(mktemp -d /run/glymur-follow-up.XXXXXX)
    trap 'clean_scratch "$scratch"' EXIT
    for file in "${files[@]}"; do cp -- "$here/$file" "$scratch/"; done
    cd "$scratch"
    GLYMUR_FOLLOW_UP_LOCAL=1 GLYMUR_FOLLOW_UP_USB_UUID="$usb_uuid" \
        exec bash "$scratch/test-39-follow-up.sh" "$@"
fi
if [[ "$here" = /run/glymur-follow-up.* ]]; then trap 'clean_scratch "$here"' EXIT; fi

release=$(uname -r)
mode=${1:-all}
case "$release:$mode" in
    7.4.0-glymur-39:*|7.4.0-glymur-4[01]:*|7.4.0-glymur-38:--headset) ;;
    *) echo 'Boot -39, -40 or -41 for these checks, or -38 for the headset comparison.' >&2; exit 1 ;;
esac

umask 077
mkdir -p /var/log/glymur
logs=$(mktemp -d "/var/log/glymur/follow-up-$(date +%Y%m%dT%H%M%S).XXXXXX")
exec 3>&1 4>&2
exec > >(tee "$logs/results.txt") 2>&1
log_pid=$!
echo "Kernel $release. Results: $logs"

battery=/sys/class/power_supply/qcom-battmgr-bat
ask() {
    local reply
    read -r -p "$1 [y/N] " reply && [[ "$reply" = [yY] ]]
}
inventory() {
    local path
    echo '== Bluetooth UART and SSD status'
    for path in /sys/bus/platform/devices/a98000.serial/power/{runtime_status,wakeup}; do
        if [ -r "$path" ]; then printf '%s: %s\n' "$path" "$(cat "$path")"; fi
    done
    grep -Ei 'a98000|geni.*wake' /proc/interrupts || true
    if command -v lspci >/dev/null; then
        lspci -vv -s 0005:01:00.0 | grep -E 'Non-Volatile|LnkSta:|Latency Tolerance|LTR|L1SubCtl' || true
    fi
    if command -v setpci >/dev/null; then
        printf 'NVMe LTR allowance: '
        setpci -s 0005:01:00.0 ECAP_LTR+4.l || true
    fi
}
cpu() {
    echo '== CPU boost and thermal throttling'
    if ! command -v perf >/dev/null || [ ! -r /sys/devices/system/cpu/cpufreq/policy6/scaling_max_freq ]; then
        echo 'SKIP: perf or the CPUFreq policy is unavailable.'
        return 1
    fi
    bash "$here/check-cpu-boost.sh"
}

headset() (
    local codec controller card old_codec old_controller monitor_pid= phase action before bytes=0 attempt reply
    local -a matches
    shopt -s nullglob
    matches=(/sys/bus/soundwire/devices/*0217:0110*)
    controller=/sys/bus/platform/devices/7630000.soundwire
    card=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
    if [ "${#matches[@]}" -ne 1 ] || [ ! -r "$controller/power/control" ] || [ -z "$card" ]; then
        echo 'SKIP: could not locate the HP audio card and WCD9378 controller.'
        return 1
    fi
    if ! command -v alsactl >/dev/null || ! command -v amixer >/dev/null; then
        echo 'SKIP: alsa-utils is required for the headset test.'
        return 1
    fi
    codec=${matches[0]}
    old_codec=$(cat "$codec/power/control")
    old_controller=$(cat "$controller/power/control")
    restore() {
        if [ -n "$monitor_pid" ]; then kill "$monitor_pid" 2>/dev/null || true; wait "$monitor_pid" 2>/dev/null || true; fi
        printf '%s\n' "$old_codec" > "$codec/power/control" || true
        printf '%s\n' "$old_controller" > "$controller/power/control" || true
    }
    trap restore EXIT
    trap 'exit 130' INT TERM

    read -r -p 'Stop audio streams, unplug the headset, then press Enter. ' || return 1
    stdbuf -oL -eL alsactl monitor "hw:$card" > "$logs/jack-events.txt" 2>&1 &
    monitor_pid=$!
    sleep 1
    if ! kill -0 "$monitor_pid" 2>/dev/null; then
        echo "ALSA monitor failed to open hw:$card."
        cat "$logs/jack-events.txt"
        return 1
    fi
    runtime() { printf '%s/%s\n' "$(cat "$codec/power/runtime_status")" "$(cat "$controller/power/runtime_status")"; }
    wait_state() {
        local tries
        for ((tries = 0; tries < 15; tries++)); do
            [ "$(runtime)" = "$1/$1" ] && return 0
            sleep 1
        done
        return 1
    }

    # The DSP always asks for two channels, the desktop's route feeds one. Eight
    # recordings each with one converter, with both, and with one again.
    set_ctl() { amixer -q -D "hw:$card" cset "name=$1" "$2" || echo "could not set $1"; }
    captures() {
        local label=$1 full=0 sizes=
        for ((attempt = 1; attempt <= 8; attempt++)); do
            bytes=$(timeout 4 arecord -q -D "hw:$card,5" -f S16_LE -r 48000 -c 2 -d 1 -t raw 2>> "$logs/arecord.txt" | wc -c) || true
            sizes="$sizes $bytes"
            if [ "$bytes" -ge 192000 ]; then full=$((full + 1)); fi
        done
        printf 'Capture, %s: %d of 8 full (bytes:%s)\n' "$label" "$full" "$sizes"
        result=$full
    }
    capture_routes() {
        local one both again result=0
        set_ctl 'MultiMedia6 Mixer TX_CODEC_DMA_TX_3' 1
        set_ctl 'TX DEC0 MUX' SWR_MIC
        set_ctl 'TX SMIC MUX0' SWR_MIC0
        set_ctl 'TX_AIF1_CAP Mixer DEC0' 1
        captures 'one converter'; one=$result
        set_ctl 'TX DEC1 MUX' SWR_MIC
        set_ctl 'TX SMIC MUX1' SWR_MIC0
        set_ctl 'DEC1 MODE' ADC_DEFAULT
        set_ctl 'TX_DEC1 Volume' 84
        set_ctl 'TX_AIF1_CAP Mixer DEC1' 1
        captures 'both converters'; both=$result
        set_ctl 'TX_AIF1_CAP Mixer DEC1' 0
        captures 'one converter again'; again=$result
        if [ "$both" -eq 8 ] && [ "$one" -lt 8 ] && [ "$again" -lt 8 ]; then
            echo 'RESULT capture: CAUSE FOUND: the second channel had no source.'
        elif [ "$one" -eq 8 ] && [ "$again" -eq 8 ]; then
            echo 'RESULT capture: no empty recording this time.'
        else
            echo 'RESULT capture: the second channel is not the cause.'
        fi
    }

    for phase in auto on; do
        printf '%s\n' "$phase" > "$controller/power/control" || return 1
        printf '%s\n' "$phase" > "$codec/power/control" || return 1
        for action in plug unplug; do
            if [ "$phase" = auto ]; then wait_state suspended || true; else wait_state active || true; fi
            echo "== $phase, $action. Before (codec/controller): $(runtime)"
            before=$(wc -l < "$logs/jack-events.txt")
            read -r -p "${action^} the headset, then press Enter. " || return 1
            sleep 2
            echo "After (codec/controller): $(runtime)"
            sed -n "$((before + 1)),\$p" "$logs/jack-events.txt"
            grep -Ei '0217:0110|GE_DET|wcd|sdca' /proc/interrupts || true
            amixer -D "hw:$card" cget 'name=GE 35 Detected Mode' || true
            echo "After reading the control (codec/controller): $(runtime)"
            sed -n "$((before + 1)),\$p" "$logs/jack-events.txt"
        done
    done

    if [ "$mode" = --all ] || [ "$mode" = --headset ] || ask 'Check headset stereo ordering and empty captures?'; then
        read -r -p 'Plug in the headset and press Enter. ' || return 1
        sleep 2
        if command -v aplay >/dev/null; then
            echo 'Each trial plays a quiet tone on the left, then on the right.'
            for ((attempt = 1; attempt <= 4; attempt++)); do
                if python3 - <<'PY' | timeout 5 aplay -q -D "hw:$card,4" -f S16_LE -r 48000 -c 2 -t raw; then
import math
import struct
import sys

tone = [int(1000 * math.sin(2 * math.pi * 440 * i / 48000)) for i in range(24000)]
left = b''.join(struct.pack('<hh', sample, 0) for sample in tone)
right = b''.join(struct.pack('<hh', 0, sample) for sample in tone)
sys.stdout.buffer.write(left + b'\0' * 48000 + right)
PY
                    read -r -p "Trial $attempt: left-right, right-left, or silent? " reply || return 1
                    printf 'Stereo %d: %s\n' "$attempt" "$reply"
                else
                    echo "Stereo $attempt: could not play headset PCM."
                fi
            done
        fi
        if command -v arecord >/dev/null; then capture_routes; fi
    fi
)

sleep_test() {
    if [ "$(cat "$battery/status" 2>/dev/null || true)" != Discharging ]; then
        echo 'SKIP: unplug the charger before measuring battery suspend.'
        return 1
    fi
    if [ ! -r /sys/kernel/debug/qcom_stats/cxsd ]; then modprobe qcom_stats || true; fi
    if [ ! -r /sys/kernel/debug/qcom_stats/cxsd ]; then
        echo 'SKIP: the Qualcomm sleep counters are unavailable.'
        return 1
    fi
    echo 'Close the lid. Open it when you want to end the recording.'
    python3 "$here/record-sleeps.py"
}

suite_status=0
run_step() {
    local step=$1 status=0
    shift
    "$@" || status=$?
    if [ "$status" -eq 130 ]; then exit 130; fi
    if [ "$status" -ne 0 ]; then
        echo "$step did not complete (exit $status)."
        suite_status=1
    fi
}

usb_kit() {
    local mount_path
    mount_path=$(findmnt -rn -S "UUID=$GLYMUR_FOLLOW_UP_USB_UUID" -o TARGET) || return 1
    [[ -n "$mount_path" && "$mount_path" != *$'\n'* ]] || return 1
    printf '%b/glymur-tools/follow-up-39\n' "$mount_path"
}

export_results() {
    local kit destination
    [ -n "${GLYMUR_FOLLOW_UP_USB_UUID:-}" ] || return 0
    if ! kit=$(usb_kit); then
        read -r -p 'Reinsert the Ubuntu stick. Once it is mounted, press Enter to copy the logs. ' || return 1
        kit=$(usb_kit) || return 1
    fi
    [ -f "$kit/test-39-follow-up.sh" ] || return 1
    destination="$kit/${logs##*/}"
    mkdir -- "$destination" || return 1
    cp -- "$logs"/*.txt "$destination/" || return 1
    sync -f "$destination" || return 1
    echo "Copied results to $destination"
}

case "$mode" in
    --cpu) cpu ;;
    --headset) run_step Headset headset ;;
    --sleep) sleep_test ;;
    --inventory) inventory ;;
    --all)
        inventory
        read -r -p 'Save your work and set the laptop on a hard surface. Press Enter for the CPU load test. '
        run_step CPU cpu
        run_step Headset headset
        echo 'The helpers are in RAM. You can unplug the boot stick now.'
        read -r -p 'Unplug the charger and peripherals, then press Enter for the suspend test. '
        run_step Suspend sleep_test
        ;;
    all)
        inventory
        if ask 'Run the CPU load test for about 90 seconds?'; then cpu; fi
        if ask 'Run the headset jack and capture checks?'; then headset || echo 'Headset check exited early.'; fi
        if ask 'Record a lid-close suspend on battery?'; then
            echo 'You can unplug the boot stick now. The tests are running from RAM.'
            read -r -p 'Unplug the charger and optional peripherals, then press Enter. '
            sleep_test
        fi
        ;;
esac
echo "Results: $logs"
exec 1>&3 2>&4 3>&- 4>&-
wait "$log_pid"
if [ "$mode" = --all ] || [ "$mode" = --headset ]; then
    export_results || echo "USB copy did not complete. The logs are saved in $logs."
fi
exit "$suite_status"
