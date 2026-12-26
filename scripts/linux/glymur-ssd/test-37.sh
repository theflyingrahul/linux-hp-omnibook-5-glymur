#!/usr/bin/env bash
set -u

# What kernel -37 changed, with one command on every boot:
#   sudo bash test-37.sh                do what is left for this device tree
#   sudo bash test-37.sh --status       what is done and what is left
#   sudo bash test-37.sh --again STEP
# Daily tree: clock (does the CPU follow Linux; only on a fresh boot), touchpad
# (is it ignored while typing; nothing to do), rounds (30 practice sleeps
# without an open stream: Wi-Fi starts, the audio DSP, and whether the speakers still
# play), sleep (real sleeps, 10 minutes on battery included), ec (the embedded
# controller after those sleeps).
# Test tree: headset (may no longer refuse a sleep), video (the encoder with
# the driver's own buffer size).
# Pin-test tree: pins (does the short list of reserved GPIOs boot).
# docs/linux-runbook-37-2026-12-26.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=7.4.0-glymur-37
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-37
LOG=/var/log/glymur
SUM=$LOG/test-37-summary.txt
STEPS="clock touchpad rounds sleep ec headset video pins"
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
done_() { [ -e "$S/$1.done" ]; }
finish() { echo "${2:-no result}" > "$S/$1.done"; rm -f -- "${S:?}/$1.started"; printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" | tee -a "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-37 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
klog() { journalctl -k -b --no-pager -o cat; }
# What check-dsp-stall.sh wrote about the run since the mark.
stallrun() { find "$LOG/dsp-stall-summary.txt" -newer "$S/mark" -exec tail -1 {} + 2>/dev/null; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started" ;;
    '') ;;
    *) echo 'usage: test-37.sh [--status | --again STEP]'; exit 1 ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first"; exit 1; }
case "$(tr -d '\0' < /sys/firmware/devicetree/base/model)" in
    *'(test)') TREE=test ;;
    *'(pin test)') TREE=pins ;;
    *) TREE=daily ;;
esac
echo "kernel $KREL, $TREE device tree"

# A step started in an earlier boot and never finished: it hung, unless that
# boot shut down cleanly.
for f in "$S"/*.started; do
    [ -e "$f" ] || continue
    s=$(basename "$f" .started)
    [ "$(cat "$f")" = "$BOOT" ] && continue
    old=$(tr -d '-' < "$f")
    if journalctl -b "$old" -t systemd-shutdown -q -o cat --no-pager 2>/dev/null | grep -q .; then
        echo "$s was interrupted, not hung (boot ${old:0:8} shut down cleanly)"
        rm -f -- "${f:?}"; continue
    fi
    journalctl -k -b "$old" --no-pager > "$LOG/test-37-hang-$s.txt" 2>/dev/null
    finish "$s" 'HUNG: the laptop was restarted during it'
done

# Palms, see the runbook: libinput says "dwt activated" once it has paired the
# touchpad with the keyboard. Only then does typing turn the touchpad off.
touchpad() {
    local bad= e d abs pair set pad=
    command -v libinput >/dev/null || { echo 'RESULT: not run (libinput-tools is missing)'; return; }
    echo "libinput $(libinput --version 2>/dev/null)"
    for e in /sys/class/input/event*; do
        d=/dev/input/${e##*/}
        case "$(cat "$e/device/name" 2>/dev/null)" in
            *0416:C300*)
                udevadm info -q property "$d" | grep -q '^ID_INPUT_KEYBOARD=1' || continue
                echo "keyboard ${e##*/}, libinput's rules for it: $(libinput quirks list "$d" 2>&1 | tr '\n' ' ')" ;;
            *04F3:32EF*Touchpad)
                pad=1; abs=$(awk '{print $NF}' "$e/device/capabilities/abs")
                # Bit 55 is ABS_MT_TOOL_TYPE, the touchpad's own "this is a palm".
                if [ $(( (16#$abs >> 55) & 1 )) = 1 ]; then echo "touchpad ${e##*/}: can report palms itself"
                else echo "touchpad ${e##*/}: cannot report palms itself"; fi ;;
        esac
    done
    pair=$(timeout -s INT 5 libinput debug-events --verbose 2>&1 | grep 'dwt activated')
    echo "libinput: ${pair:-no pairing reported}"
    set=$(sudo -u "$SUDO_USER" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u "$SUDO_USER")/bus" gsettings get org.gnome.desktop.peripherals.touchpad disable-while-typing 2>/dev/null)
    echo "GNOME, disable while typing: ${set:-unknown}"
    [ -n "$pad" ] || bad="$bad touchpad not found;"
    [ -n "$pair" ] || bad="$bad touchpad and keyboard are not paired;"
    [ "$set" = true ] || bad="$bad GNOME's switch is ${set:-unknown};"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
rounds() {
    local bad= f n wifi=
    # No open stream here: that opens the speakers twice a round, and they popped.
    touch "$S/mark"
    bash "$HERE/check-dsp-stall.sh" 30
    f=$(stallrun); wifi=$(echo "$f" | grep -o 'Wi-Fi first start.*')
    case "$f" in *refused*) bad="$bad sleeps were refused;" ;; *'no stall in 30 rounds'*) ;; *) bad="$bad ${f:-no result};" ;; esac
    echo "requests to a dead DSP refused: $(klog | grep -c 'DSP does not answer, refusing') times"
    echo "after a failed start: $(klog | grep -c 'no event from the boot loader in resume') without the event, $(klog | grep -c 'no mission mode in resume.*crashed') crashed; interrupt warnings: $(klog | grep -c 'Unbalanced enable for IRQ')"
    # On -36 the speakers were silent after many rounds.
    bash "$HERE/check-speaker-cycle.sh" 3 | tee "$S/cycle.txt"
    grep -q '^result: 0 of 3' "$S/cycle.txt" || bad="$bad speakers: bad tries;"
    read -r -p 'Did you hear the short tone at the end? y/n ' n
    echo "tone: $n"; [ "$n" = y ] || bad="$bad speakers silent;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS} ($wifi)"
}
ec() {
    # The first transfer after a sleep on battery wakes the EC and may fail.
    echo "sleeps in this boot: $(cat /sys/power/suspend_stats/success); first transfers that failed: $(klog | grep -c 'GPI transfer failed'); EC not told about a resume: $(klog | grep -c 'cannot tell the EC')"
    bash "$HERE/check-ec.sh" | tee "$S/ec.txt"
    if klog | grep -q 'cannot tell the EC'; then echo 'RESULT: FAIL: the EC was not told about a resume'
    else grep -h '^RESULT' "$S/ec.txt" | tail -1; fi
}
# What the headset codec reports at one moment: controls, bus registers.
TR=/sys/kernel/tracing
DD=/sys/kernel/debug/dynamic_debug/control
codec() {
    local c d
    c=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
    echo "-- $1"
    amixer -D "hw:${c:-0}" contents 2>/dev/null | grep -A3 -E "GE 35|Headphone Jack|Headset|Mic Jack" | grep -E "name=|: values" | paste - - | sed -E 's/.*name=/  /; s/ *: values=/ = /'
    echo "  codec interrupts: $(awk '/wcd|sdca|0217:0110|GE_DET|SDCA/ {print}' /proc/interrupts | tr -s ' ' | tr '\n' ';')"
    for d in /sys/kernel/debug/soundwire/*/*0217:0110*/registers; do
        [ -r "$d" ] && { timeout 5 cat "$d" > "$LOG/test-37-codec-$1.txt" 2>&1; echo "  bus registers: test-37-codec-$1.txt, $(wc -l < "$LOG/test-37-codec-$1.txt") lines"; }
    done
}
codeclog() {
    local m
    for m in soundwire_bus snd_soc_sdca snd_soc_sdca_class snd_soc_sdca_class_function snd_soc_wcd9378_sdca snd_soc_wcd9378; do
        echo "module $m $1p" > "$DD" 2>/dev/null
    done
    if [ "$1" = + ]; then
        echo 8192 > "$TR/buffer_size_kb"; echo > "$TR/trace"
        for m in regmap_reg_read regmap_reg_write; do
            echo 'name ~ "*0217:0110*"' > "$TR/events/regmap/$m/filter" 2>/dev/null; echo 1 > "$TR/events/regmap/$m/enable"
        done
    else
        for m in regmap_reg_read regmap_reg_write; do echo 0 > "$TR/events/regmap/$m/enable"; echo 0 > "$TR/events/regmap/$m/filter"; done
        grep -v '^#' "$TR/trace" > "$LOG/test-37-codec-trace.txt"; echo > "$TR/trace"
        echo "register accesses recorded: $(wc -l < "$LOG/test-37-codec-trace.txt")"
    fi
}
headset() {
    local bad= f n
    read -r -p 'No headset plugged in? Then Enter (s and Enter to skip). ' n
    [ "$n" = s ] && { echo 'RESULT: skipped'; return; }
    codeclog +; codec before
    for n in 1 2; do
        logger -t test-37 "headset in, $n"; read -r -p "Round $n of 2: plug the headset in, then Enter. " _
        sleep 3; codec "in-$n"
        logger -t test-37 "headset out, $n"; read -r -p "Round $n of 2: pull it out, then Enter. " _
        sleep 3; codec "out-$n"
    done
    codeclog -
    touch "$S/mark"
    bash "$HERE/check-dsp-stall.sh" 3
    f=$(stallrun)
    case "$f" in *refused*) bad="$bad a sleep was refused;" ;; *'no stall in 3 rounds'*) ;; *) bad="$bad ${f:-no result};" ;; esac
    echo "headset driver: $(klog | grep -c 'failed to resume for suspend.*going on') times without an answer; alert retries $(klog | grep -c 'MAX_RETRY on alert read')"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
encoder() {
    bash "$HERE/check-video.sh" --late-core | tee "$S/video.txt"
    if grep -qE 'encoded frames that decode: [1-9]' "$S/video.txt"; then echo "RESULT: encoder: $(grep -hE '^encoded frames|^PSNR' "$S/video.txt" | tr '\n' ' ')"
    else echo "RESULT: FAIL: no encoded frames ($(grep -h '^RESULT' "$S/video.txt" | tail -1 | sed 's/^RESULT: //'))"; fi
}
pins() {
    local bad= n
    n=$(grep -cE '^ *gpio[0-9]+ ' /sys/kernel/debug/gpio)
    echo "pins Linux can see: $n"
    ip route show default | grep -q . || bad="$bad no network;"
    [ "$(cat /sys/class/power_supply/qcom-battmgr-bat/present 2>/dev/null)" = 1 ] || bad="$bad no battery;"
    n=$(cat /sys/kernel/debug/devices_deferred 2>/dev/null); [ -z "$n" ] || bad="$bad deferred: $n;"
    klog | grep -E 'SError|synchronous external|Oops|Internal error' | head -3 | grep . && bad="$bad errors above;"
    echo 'The laptop started and every free pin was read. Use it for a few minutes, then restart into "Ubuntu on SSD".'
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
run() { local s=$1; shift; start "$s"; "$@" 2>&1 | tee "$LOG/test-37-$s.txt"; finish "$s" "$(grep -h '^RESULT' "$LOG/test-37-$s.txt" | tail -1 | sed 's/^RESULT: //')"; }
ready() { read -r -p "$1 Enter to start, or Ctrl+C and run this again later. " _; }

if [ "$TREE" = daily ]; then
    if ! done_ clock; then
        if [ "$(cat /sys/power/suspend_stats/success)" != 0 ]; then echo 'clock: only on a boot that has not slept; left for the next one'
        else title 'the real speed of the CPU'; run clock bash "$HERE/check-cpu-clock.sh"; fi
    fi
    done_ touchpad || { title 'the touchpad while typing (5 s, leave it alone)'; run touchpad touchpad; }
    done_ rounds || { title '30 practice sleeps and the speakers (about 3 minutes)'; ready 'Save your work; close the browser and the sound settings.'; run rounds rounds; }
    done_ sleep || { title 'real sleeps (about 20 minutes)'; ready 'Save your work; no monitor, no phone on USB-C.'; run sleep bash "$HERE/check-suspend.sh" --drain; }
    done_ ec || { title 'the embedded controller'; run ec ec; }
elif [ "$TREE" = test ]; then
    done_ headset || { title 'the headset and sleep'; run headset headset; }
    done_ video || { title 'the video encoder'; run video encoder; }
else
    done_ pins || { title 'the short list of reserved pins'; run pins pins; }
fi

title 'so far'; status
left() { local s; for s in $1; do done_ "$s" || return 0; done; return 1; }
echo
if left 'clock touchpad rounds sleep ec'; then echo 'Next: "Ubuntu on SSD", then this command.'
elif left 'headset video'; then echo 'Next: "Ubuntu on SSD: test device tree", then this command.'
elif left pins; then echo 'Next: "Ubuntu on SSD: pin test", then this command. If it does not start, go back to "Ubuntu on SSD".'
else
    echo "All done. Results: $SUM."
    echo 'Now plug the boot stick in and run: sudo bash ~/collect-logs.sh'
fi
