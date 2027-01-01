#!/usr/bin/env bash
set -u

# Everything to test on kernel -39, in one command that goes on where it stopped:
#   sudo bash test-39.sh [--status | --again STEP]
# leak (the audio DSP's buffers), cpu (speeds are followed), heat (full load, slows
# down in time), ssd (its deepest link state), headset, sleep (long, sound on),
# connected (a sleep with everything plugged in). notes/docs/linux-runbook-39-2026-12-27.md

STEPS="leak cpu heat ssd headset sleep connected"
KREL=7.4.0-glymur-39
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-39; LOG=/var/log/glymur; SUM=$LOG/test-39-summary.txt
BAT=/sys/class/power_supply/qcom-battmgr-bat
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
done_() { [ -e "$S/$1.done" ]; }
finish() { echo "${2:-no result}" > "$S/$1.done"; rm -f -- "${S:?}/$1.started"; printf '%s  %-9s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" | tee -a "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-39 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() { local s; for s in $STEPS; do printf '  %-9s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
klog() { journalctl -k -b --no-pager -o cat; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started" ;;
    '') ;;
    *) echo 'usage: test-39.sh [--status | --again STEP]'; exit 1 ;;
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
    journalctl -k -b "$old" --no-pager > "$LOG/test-39-hang-$s.txt" 2>/dev/null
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
        [ -r "$d" ] && { timeout 5 cat "$d" > "$LOG/test-39-codec-$1.txt" 2>&1; echo "  bus registers: test-39-codec-$1.txt, $(wc -l < "$LOG/test-39-codec-$1.txt") lines"; }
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
        grep -v '^#' "$TR/trace" > "$LOG/test-39-codec-trace.txt"; echo > "$TR/trace"
        echo "register accesses recorded: $(wc -l < "$LOG/test-39-codec-trace.txt")"
    fi
}
asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" "$@"; }
CARD=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
jack() { amixer -D "hw:${CARD:-0}" contents 2>/dev/null | awk -v k="$1" 'index($0, "name=") {on = index($0, k)} on && /: values=/ {sub(/.*values=/, ""); print; exit}'; }
node() {
    asuser pw-dump 2>/dev/null | python3 -c '
import json, sys
for o in json.load(sys.stdin):
    p = (o.get("info") or {}).get("props") or {}
    if p.get("api.alsa.path", "").endswith("," + sys.argv[1]) and p.get("node.name", "").startswith(sys.argv[2]):
        print(p["node.name"]); break
' "$1" "$2"
}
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
                tone /tmp/t39-3.wav 3; asuser timeout 10 pw-play --target "$s" /tmp/t39-3.wav || bad="$bad playing failed;"
                yes_ 'Did the headset play it?' || bad="$bad headphones silent;"
                echo 'Speak into the headset for 4 s.'
                s=$(node 5 alsa_input)
                asuser timeout 4 pw-record --target "$s" /tmp/t39-mic.wav
                s=$(node 4 alsa_output); asuser timeout 10 pw-play --target "$s" /tmp/t39-mic.wav
                yes_ 'Was that your voice, without heavy noise?' || bad="$bad microphone;"
            fi
        done
    done
    codeclog -
    echo "alert retries $(klog | grep -c 'MAX_RETRY on alert read')"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}

AUDIO="pipewire.socket pipewire-pulse.socket wireplumber.service pipewire-pulse.service filter-chain.service pipewire.service"
# shellcheck disable=SC2086
audio() { timeout 30 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" systemctl --user "$@" $AUDIO; }
leak() {
    audio stop; sleep 6
    python3 "$HERE/check-dsp-leak.py"
    audio start
}
hottest() { local z; for z in /sys/class/thermal/thermal_zone*; do case "$(cat "$z/type")" in cpu-*) cat "$z/temp" ;; esac; done | sort -n | tail -1; }
freq() { cat /sys/devices/system/cpu/cpufreq/policy"$1"/scaling_cur_freq; }
cpu() {
    echo "driver: $(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_driver 2>/dev/null || echo none)"
    klog | grep -i 'pdp-cpufreq' | tail -3
    bash "$HERE/check-cpu-clock.sh"
}
# All cores busy for 90 s. Windows slows down at about 86 C, and so should this.
heat() {
    local i t top=0 L= f0 f6 bad= end lo6=9999999
    for i in $(seq "$(nproc)"); do nice sh -c 'while :; do :; done' & L="$L $!"; done
    # shellcheck disable=SC2064
    trap "kill $L 2>/dev/null; exit 130" INT TERM
    end=$((SECONDS + 90)); i=0
    while [ $SECONDS -lt $end ]; do
        sleep 1; t=$(hottest); f0=$(freq 0); f6=$(freq 6); i=$((i + 1))
        [ "$t" -gt "$top" ] && top=$t; [ "$f6" -lt "$lo6" ] && lo6=$f6
        [ $((i % 6)) = 0 ] && echo "$i s: $((t / 1000)) C, $((f0 / 1000))/$((f6 / 1000)) MHz, battery $(($(cat $BAT/power_now) / -1000)) mW, fan $(cat /sys/class/hwmon/hwmon*/fan1_input 2>/dev/null | head -1) rpm"
        [ "$t" -lt 100000 ] || { bad="$bad 100 C reached, stopped;"; break; }
    done
    # shellcheck disable=SC2086
    kill $L 2>/dev/null; wait 2>/dev/null; trap - INT TERM
    echo "hottest $((top / 1000)) C, lowest speed of the fast cluster $((lo6 / 1000)) MHz"
    [ "$top" -lt 95000 ] || bad="$bad hotter than 95 C;"
    [ "$top" -lt 86000 ] || [ "$lo6" -lt 4000000 ] || bad="$bad did not slow down;"
    sleep 20; echo "20 s later: $(($(hottest) / 1000)) C, $(($(freq 0) / 1000))/$(($(freq 6) / 1000)) MHz"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
# Its link never reached L1.2. Suspect: the longest delay it may ask for is 0,
# as nothing sets it without ACPI. Set it by hand until the next restart, compare.
ssd() {
    local d=0005:01:00.0 c=/sys/kernel/debug/pcie@1b40000/link_transition_count v a b w=
    [ -r "$c" ] || c=$(ls -d /sys/kernel/debug/*pcie*1b40000*/link_transition_count 2>/dev/null | head -1)
    lspci -vvv -s "$d" | grep -A3 -E 'Latency Tolerance|L1SubCtl1' | sed 's/^/  /'
    v=$(setpci -s "$d" ECAP_LTR+4.l) || { echo 'RESULT: FAIL: no LTR capability'; return; }
    l12() { awk '/L1.2/ {print $NF; exit}' "$c"; }
    a=$(l12); sleep 25; b=$(l12); echo "longest delay register $v; L1.2 entered $((b - a)) times in 25 s"
    [ $((b - a)) -gt 0 ] && { echo 'RESULT: PASS: already works'; return; }
    [ "$v" = 00000000 ] || { echo 'RESULT: FAIL: the register is set, so this is not the reason'; return; }
    setpci -s "$d" ECAP_LTR+4.l=10031003; echo "set to $(setpci -s "$d" ECAP_LTR+4.l), 3 ms each"
    a=$(l12); sleep 25; b=$(l12); w=$((b - a)); echo "L1.2 entered $w times in 25 s"
    dd if=/dev/nvme0n1 of=/dev/null bs=1M count=512 iflag=direct 2>&1 | tail -1
    klog | grep -iE 'nvme.*(timeout|reset|error)|pcie.*error' | tail -3
    [ "$w" -gt 0 ] && echo 'RESULT: PASS: this was the reason; belongs into the kernel' || echo 'RESULT: FAIL: no change'
}
sleep_on() { [ "$(systemctl is-enabled suspend.target 2>/dev/null)" != masked ] || systemctl unmask sleep.target suspend.target; }
sleep_() {
    local w=/sys/module/ath12k/parameters/debug_mask o
    [ "$(cat $BAT/status)" = Discharging ] || { echo 'RESULT: unplug the charger first'; return; }
    sleep_on; o=$(cat $w); echo $((o | 2)) > $w; echo 'func ath12k_dbg_dump +p' > "$DD"; echo 1 > /sys/power/pm_debug_messages
    echo '>>> Close the lid now, for at least an hour, best overnight. Open it, wait half a minute.'
    python3 "$HERE/record-sleeps.py"
    echo "$o" > $w; echo 'func ath12k_dbg_dump -p' > "$DD"; echo 0 > /sys/power/pm_debug_messages
    echo "audio DSP after it: $(klog | grep -c 'CMD timeout') commands without an answer"
}
connected() { sleep_on; bash "$HERE/check-power.sh" --connected; }
run() { local s=$1; shift; start "$s"; "$@" 2>&1 | tee "$LOG/test-39-$s.txt"; finish "$s" "$(grep -h '^RESULT' "$LOG/test-39-$s.txt" | tail -1 | sed 's/^RESULT: //')"; }
ready() { read -r -p "$1 Enter to start, or Ctrl+C and run this again later. " _; }

done_ leak || { title "the audio DSP's buffers (1 minute)"; ready 'Save your work. No headset plugged in.'; run leak leak; }
if ! grep -q PASS "$S/leak.done"; then echo 'Without this fix the rest may stall. Restart, then run this again; --again leak repeats it.'; exit 1; fi
done_ cpu || { title 'CPU speed (1 minute, hands off)'; run cpu cpu; }
done_ heat || { title 'full load (2 minutes)'; ready 'Unplug the charger, laptop on a table.'; run heat heat; }
done_ ssd || { title "the SSD's link (1 minute, hands off)"; run ssd ssd; }
done_ headset || { title 'the headset'; run headset headset; }
done_ sleep || { title 'a long sleep, sound on'; ready 'On battery, nothing plugged in, work saved.'; run sleep sleep_; }
done_ connected || { title 'a sleep with everything plugged in (12 minutes)'; ready 'On battery: plug in hub, monitor, stick, card reader, receiver, but not the phone.'; run connected connected; }
echo; status
echo 'Then plug in the boot stick and run: sudo bash collect-logs.sh'
