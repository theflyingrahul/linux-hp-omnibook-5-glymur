#!/usr/bin/env bash
set -u

# What kernel -38 changed, one command, one boot entry ("Ubuntu on SSD"):
#   sudo bash test-38.sh                do what is left
#   sudo bash test-38.sh --status       what is done and what is left
#   sudo bash test-38.sh --again STEP
# idle (which devices save power while the laptop is awake; idle2 the same after
# the sleeps), cpu (the firmware's speed table, and speeds asked for as Windows does), dp
# (sound over HDMI/DisplayPort on both USB-C ports), headset (jack, sound,
# microphone), video (decoder; the encoder at real-time speed), sleep (real
# sleeps: Wi-Fi asleep with its firmware up, power), key (one held key press),
# power (idle and full load on battery), connected (everything plugged in: errors,
# power, one sleep, is all of it back).
# docs/linux-runbook-38-2026-12-27.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=7.4.0-glymur-38
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-38
LOG=/var/log/glymur
SUM=$LOG/test-38-summary.txt
STEPS="idle cpu dp headset video sleep idle2 key power connected"
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
done_() { [ -e "$S/$1.done" ]; }
finish() { echo "${2:-no result}" > "$S/$1.done"; rm -f -- "${S:?}/$1.started"; printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" | tee -a "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-38 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
klog() { journalctl -k -b --no-pager -o cat; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started" ;;
    '') ;;
    *) echo 'usage: test-38.sh [--status | --again STEP]'; exit 1 ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first"; exit 1; }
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
    journalctl -k -b "$old" --no-pager > "$LOG/test-38-hang-$s.txt" 2>/dev/null
    finish "$s" 'HUNG: the laptop was restarted during it'
done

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
        [ -r "$d" ] && { timeout 5 cat "$d" > "$LOG/test-38-codec-$1.txt" 2>&1; echo "  bus registers: test-38-codec-$1.txt, $(wc -l < "$LOG/test-38-codec-$1.txt") lines"; }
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
        grep -v '^#' "$TR/trace" > "$LOG/test-38-codec-trace.txt"; echo > "$TR/trace"
        echo "register accesses recorded: $(wc -l < "$LOG/test-38-codec-trace.txt")"
    fi
}
asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" "$@"; }
CARD=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
jack() { amixer -D "hw:${CARD:-0}" contents 2>/dev/null | awk -v k="$1" 'index($0, "name=") {on = index($0, k)} on && /: values=/ {sub(/.*values=/, ""); print; exit}'; }
# The PipeWire node of one of the card's PCMs
node() {
    asuser pw-dump 2>/dev/null | python3 -c '
import json, sys
for o in json.load(sys.stdin):
    p = (o.get("info") or {}).get("props") or {}
    if p.get("api.alsa.path", "").endswith("," + sys.argv[1]) and p.get("node.name", "").startswith(sys.argv[2]):
        print(p["node.name"]); break
' "$1" "$2"
}
# A quiet 440 Hz tone (about -30 dBFS) of $2 seconds with soft ends
tone() {
    python3 -c '
import math, struct, sys, wave
n = int(48000 * float(sys.argv[2]))
w = wave.open(sys.argv[1], "w"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<hh", *[int(1000 * min(1, i / 4800, (n - i) / 4800) * math.sin(2 * math.pi * 440 * i / 48000))] * 2) for i in range(n)))
' "$1" "$2"
    chmod 644 "$1"
}
yes_() { local a; read -r -p "$1 y/n " a; echo "answer: $a"; [ "$a" = y ]; }

dp() {
    local bad= n side s try=0
    tone /tmp/t38-3.wav 3; tone /tmp/t38-12.wav 12
    aplay -l 2>/dev/null | grep -E '^card'
    for n in 0 1; do
        [ "$n" = 0 ] && side='LEFT, at the hinge' || side='LEFT, away from the hinge'
        read -r -p "Connect the monitor to the port $side, wait for the picture, volume up, then Enter (s and Enter to skip). " s
        [ "$s" = s ] && continue
        try=1; sleep 3
        echo "port $n: DP$n Jack $(jack "DP$n Jack")"
        s=$(node $((n + 2)) alsa_output)
        if [ -z "$s" ]; then bad="$bad port $n: no sound device;"; continue; fi
        asuser timeout 10 pw-play --target "$s" /tmp/t38-3.wav || bad="$bad port $n: playing failed;"
        yes_ 'Did the monitor play a quiet tone?' || bad="$bad port $n: silent;"
        echo 'The tone plays again for 12 s: pull the cable out while it plays.'
        asuser timeout 20 pw-play --target "$s" /tmp/t38-12.wav; sleep 3
        echo "after the unplug: DP$n Jack $(jack "DP$n Jack")"
    done
    klog | grep -E 'audio comp timeout|CMD timeout|DISPLAY_PORT' | tail -5 | grep . && bad="$bad messages above;"
    [ "$try" = 1 ] || { echo 'RESULT: skipped'; return; }
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
headset() {
    local bad= f n s st j
    read -r -p 'No headset plugged in? Then Enter (s and Enter to skip). ' n
    [ "$n" = s ] && { echo 'RESULT: skipped'; return; }
    codeclog +; codec before
    for n in 1 2; do
        for st in in out; do
            read -r -p "Round $n of 2: plug the headset $st, then Enter. " _
            sleep 3; codec "$st-$n"; j=$(jack 'Headphone Jack')
            echo "$st: headphone jack ${j:-?}"
            case "$st$j" in inon | outoff) ;; *) bad="$bad round $n $st: jack ${j:-?};" ;; esac
            if [ "$st$n$j" = in1on ]; then
                s=$(node 4 alsa_output)
                echo 'Keep the headset off your ears for the first tone.'
                tone /tmp/t38-3.wav 3; asuser timeout 10 pw-play --target "$s" /tmp/t38-3.wav || bad="$bad playing failed;"
                yes_ 'Did the headset play it?' || bad="$bad headphones silent;"
                echo 'Speak into the headset for 4 s.'
                s=$(node 5 alsa_input)
                asuser timeout 4 pw-record --target "$s" /tmp/t38-mic.wav
                s=$(node 4 alsa_output); asuser timeout 10 pw-play --target "$s" /tmp/t38-mic.wav
                yes_ 'Was that your voice, without heavy noise?' || bad="$bad microphone;"
            fi
        done
    done
    codeclog -
    echo "alert retries $(klog | grep -c 'MAX_RETRY on alert read')"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
video() {
    local bad= c i f a b
    # No driver option any more: decode as shipped, compare with software.
    f=/tmp/t38-dec.mp4
    ffmpeg -nostdin -y -v error -f lavfi -i testsrc2=size=1920x1080:rate=30:duration=3 -c:v libx264 -pix_fmt yuv420p "$f"
    a=$(timeout -k 3 30 ffmpeg -nostdin -v error -c:v h264_v4l2m2m -i "$f" -pix_fmt yuv420p -f framemd5 - | grep -v '^#' | awk '{print $NF}')
    b=$(ffmpeg -nostdin -v error -i "$f" -pix_fmt yuv420p -f framemd5 - | grep -v '^#' | awk '{print $NF}')
    echo "decoder: $(echo "$a" | grep -c .) pictures, $(echo "$b" | grep -c .) expected"
    [ -n "$a" ] && [ "$a" = "$b" ] || bad="$bad decoder;"
    # Stopping during the drain used to hang the firmware in most runs.
    # 736 lines and a raw file: ffmpeg reads past the end of a 720-line picture
    # and crashes, and cannot start an .mkv without the encoder's headers.
    for c in h264 hevc; do
        for i in 1 2 3 4; do
            f=/tmp/t38-$c.$c
            timeout -k 3 25 ffmpeg -nostdin -y -v error -re -f lavfi -i testsrc2=size=1280x736:rate=30:duration=3 -pix_fmt nv12 -c:v ${c}_v4l2m2m -b:v 4M -f $c "$f" ||
                bad="$bad $c run $i failed;"
            i="$i: $(ffprobe -v error -count_packets -select_streams v -show_entries stream=nb_read_packets -of csv=p=0 "$f" 2>/dev/null | tr -dc 0-9) of 90 pictures"
            echo "$c $i"; case "$i" in *' 90 of 90'*) ;; *) bad="$bad $c $i;" ;; esac
        done
    done
    i=$(klog | grep -c 'firmware not responding'); echo "firmware restarts: $i"; [ "$i" = 0 ] || bad="$bad firmware restarted $i times;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
sleep_() {
    local r
    echo 'For the 10 minutes on battery: pull out the boot stick and everything else on USB.'
    bash "$HERE/check-suspend.sh" --drain | tee "$S/sleep.txt"
    # The target: the SoC in its lowest state more than 99 % of the time.
    r=$(awk '/^residency cxsd/ {c = $5; t = $8} END {if (t) printf "last sleep: CXSD %.1f %% of %d s, battery line: ", 100 * c / t, t}' "$S/sleep.txt")
    echo "$r $(grep 'mW average' "$S/sleep.txt" | tail -1)"
    klog | grep -iE 'wow wakeup host reason' | sed 's/.*reason/Wi-Fi wake reason/' | sort | uniq -c
    echo "standby announced to the charger firmware: $(klog | grep -c 'failed to announce') failures"
    echo "RESULT: $(grep -h '^RESULT' "$S/sleep.txt" | tail -1 | sed 's/^RESULT: //'); $r"
}
key() {
    echo 'The keyboard only takes a press that is HELD for more than a tenth of a second.'
    echo 'Wait one minute after the screen is dark, then press one key ONCE and hold it for about half a second.'
    read -r -p 'Enter to sleep. ' _
    systemctl suspend || { echo 'RESULT: FAIL: suspend refused'; return; }
    sleep 6; read -r -p 'Back? Enter. ' _
    if yes_ 'Did the one held press wake it?'; then echo 'RESULT: PASS: one held press is enough'; else echo 'RESULT: FAIL: a held press is not enough'; fi
}
run() { find "$LOG/dsp-stall-summary.txt" -newer "$S/mark" -exec tail -1 {} + 2>/dev/null; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started" ;;
    '') ;;
    *) echo 'usage: test-38.sh [--status | --again STEP]'; exit 1 ;;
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
    journalctl -k -b "$old" --no-pager > "$LOG/test-38-hang-$s.txt" 2>/dev/null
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
        [ -r "$d" ] && { timeout 5 cat "$d" > "$LOG/test-38-codec-$1.txt" 2>&1; echo "  bus registers: test-38-codec-$1.txt, $(wc -l < "$LOG/test-38-codec-$1.txt") lines"; }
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
        grep -v '^#' "$TR/trace" > "$LOG/test-38-codec-trace.txt"; echo > "$TR/trace"
        echo "register accesses recorded: $(wc -l < "$LOG/test-38-codec-trace.txt")"
    fi
}
headset() {
    local bad= f n
    read -r -p 'No headset plugged in? Then Enter (s and Enter to skip). ' n
    [ "$n" = s ] && { echo 'RESULT: skipped'; return; }
    codeclog +; codec before
    for n in 1 2; do
        logger -t test-38 "headset in, $n"; read -r -p "Round $n of 2: plug the headset in, then Enter. " _
        sleep 3; codec "in-$n"
        logger -t test-38 "headset out, $n"; read -r -p "Round $n of 2: pull it out, then Enter. " _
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
run() { local s=$1; shift; start "$s"; "$@" 2>&1 | tee "$LOG/test-38-$s.txt"; finish "$s" "$(grep -h '^RESULT' "$LOG/test-38-$s.txt" | tail -1 | sed 's/^RESULT: //')"; }
ready() { read -r -p "$1 Enter to start, or Ctrl+C and run this again later. " _; }


done_ idle || { title 'power saving while awake (1 minute, hands off)'; run idle bash "$HERE/check-idle.sh"; }
done_ cpu || { title 'the CPU speed table (1 minute)'; run cpu python3 "$HERE/check-pdp-table.py" --try; echo "read, see $LOG/test-38-cpu.txt" > "$S/cpu.done"; }
done_ dp || { title 'sound over HDMI / DisplayPort'; run dp dp; }
done_ headset || { title 'the headset'; run headset headset; }
done_ video || { title 'video (2 minutes)'; run video video; }
done_ sleep || { title 'real sleeps (about 20 minutes)'; ready 'Save your work; no monitor, no phone on USB-C.'; run sleep sleep_; }
done_ idle2 || { title 'power saving after the sleeps (1 minute, hands off)'; run idle2 bash "$HERE/check-idle.sh"; }
done_ key || { title 'one key press'; run key key; }
done_ power || { title 'power on battery (4 minutes, hands off)'; ready 'Unplug the charger and everything on USB; close all programs.'; run power bash "$HERE/check-power.sh"; [ -z "$(grep 'full load' "$LOG/test-38-power.txt")" ] && rm -f -- "$S/power.done" || echo 'measured' > "$S/power.done"; }
done_ connected || { title 'everything connected'; ready 'Unplug the charger. Plug in all you own: hub, monitor, stick, phone, receiver.'; run connected bash "$HERE/check-power.sh" --connected; }

title 'so far'; status
for s in $STEPS; do done_ "$s" || exit 0; done
echo "All done. Results: $SUM."
echo 'Now plug the boot stick in and run: sudo bash ~/collect-logs.sh'
