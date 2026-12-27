#!/usr/bin/env bash
set -u

# Everything the fixes for kernel -39 still need from Linux, on kernel -38.
#   sudo bash scripts/linux/glymur-ssd/collect-39.sh     goes on where it stopped
#   sudo bash .../collect-39.sh --status | --again STEP | --only STEP
# On linux-next it asks its own few questions instead.
# While it is in use, a small recorder also waits for the audio DSP to stop
# answering and saves the messages before that; it ends with the next restart.
# docs/linux-runbook-39-prep-2026-12-27.md

STEPS="dump power votes load eyes sleep connected dsp pack"
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-collect-39; LOG=/var/log/glymur
mkdir -p "$S" "$LOG"; chmod 700 "$S"
STALLED=/run/glymur-dsp-stalled
TR=/sys/kernel/tracing; INST=$TR/instances/glymur
BAT=/sys/class/power_supply/qcom-battmgr-bat
TIMEOUT='qcom-(apm|prm) .*CMD timeout'
H=$(getent passwd "$SUDO_USER" | cut -d: -f6)
U=$(id -u "$SUDO_USER")
asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$U" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$U/bus" "$@"; }
title() { printf '\n######## %s\n' "$*"; }
done_() { [ -e "$S/$1.done" ]; }
finish() { printf '%s  %-9s %s\n' "$(date '+%m-%d %H:%M')" "$1" "$2" | tee "$S/$1.done" >> "$S/summary.txt"; echo "$1: $2"; sync; }
discharging() { [ "$(cat $BAT/status 2>/dev/null)" = Discharging ]; }
dead() { [ -e "$STALLED" ] || journalctl -k -b --no-pager -o cat | grep -qE "$TIMEOUT"; }
AUDIO="pipewire.socket pipewire-pulse.socket wireplumber.service pipewire-pulse.service filter-chain.service pipewire.service"
# shellcheck disable=SC2086
audio() { timeout 30 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$U" systemctl --user "$@" $AUDIO; }

# ---- The recorder: every message to and from the DSP's audio software
arm() {
    local e bad=
    [ -d "$INST" ] && return
    # gpr_hdr: the opcode is its sixth word; a reply names the command in its payload
    {
        echo 'p:glymur/to_dsp apr:gpr_send_pkt op=+0x14(%x1):x32 token=+0x10(%x1):x32'
        echo 'p:glymur/to_dsp_port apr:gpr_send_port_pkt op=+0x14(%x1):x32 token=+0x10(%x1):x32'
        echo 'p:glymur/from_apm snd_q6apm:apm_callback op=+0x14(%x0):x32 about=+0(+0x18(%x0)):x32 status=+4(+0x18(%x0)):x32'
        echo 'p:glymur/from_graph snd_q6apm:graph_callback op=+0x14(%x0):x32 about=+0(+0x18(%x0)):x32 status=+4(+0x18(%x0)):x32'
        echo 'p:glymur/from_prm q6prm:prm_callback op=+0x14(%x0):x32 about=+0(+0x18(%x0)):x32 status=+4(+0x18(%x0)):x32'
    } | while read -r e; do echo "$e" >> "$TR/kprobe_events" 2>/dev/null || echo "recorder: without ${e%% op=*}"; done
    mkdir "$INST" || { echo 'recorder: not available'; return; }
    echo 1024 > "$INST/buffer_size_kb"
    for e in tx_data rx_done intent rx_intent_req rx_intent_req_ack; do
        echo 'channel == "adsp_apps"' > "$INST/events/qcom_glink/qcom_glink_cmd_$e/filter" 2>/dev/null &&
            echo 1 > "$INST/events/qcom_glink/qcom_glink_cmd_$e/enable" || bad="$bad $e"
    done
    echo 1 > "$INST/events/glymur/enable" 2>/dev/null || bad="$bad commands"
    echo "recorder on${bad:+, but without:$bad}"
    systemctl reset-failed glymur-dsp-watch 2>/dev/null
    systemd-run -q --unit=glymur-dsp-watch --setenv=SUDO_USER="$SUDO_USER" bash "$HERE/collect-39.sh" --watch
}
savetrace() {
    local f; f=$LOG/dsp-messages-$1-$(date +%H%M%S).txt
    { uname -r; grep . /sys/kernel/debug/qcom_stats/adsp; journalctl -k -b --no-pager -o short-monotonic | grep -vE 'ath12k|audit' | tail -120; echo '== messages'; tail -n 40000 "$INST/trace"; } > "$f" 2>&1
    sync; echo "$f"
}
watch_() {
    # Reads until the first command without an answer
    grep -m1 -E "$TIMEOUT" < <(journalctl -kf -n0 -o cat) > /dev/null
    sleep 1; savetrace stall; date +%T > "$STALLED"
    sleep 30; savetrace later
}
if [ "${1:-}" = --watch ]; then watch_; exit 0; fi

status() { local s; for s in $STEPS; do if done_ "$s"; then cat "$S/$s.done"; else echo "             $s: to do"; fi; done; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) rm -f -- "${S:?}/$2.done" ;; *) echo "steps: $STEPS"; exit 1 ;; esac ;;
    --only)
        case " $STEPS " in *" ${2:-?} "*) ONLY=$2 ;; *) echo "steps: $STEPS"; exit 1 ;; esac ;;
    '') ;;
    *) echo 'usage: collect-39.sh [--status | --again STEP | --only STEP]'; exit 1 ;;
esac

ask() { local a; read -r -p "$1 y/n " a; echo "$1 -> $a" >> "$2"; }

# ---- linux-next: only what the upstream device tree still lacks
case "$(uname -r)" in
    *-next-*)
        f=$S/next.txt; { uname -r; date; } > "$f"
        echo 'Five questions on linux-next.'
        ask 'Do the two brightness keys change the brightness?' "$f"
        ask 'Does the touchscreen react to a finger?' "$f"
        read -r -p 'Now the screen goes dark. When it is dark, touch the touchpad. Enter. ' _
        asuser busctl --user call org.gnome.ScreenSaver /org/gnome/ScreenSaver org.gnome.ScreenSaver SetActive b true > /dev/null
        sleep 12; read -r -p 'Enter once the picture is back (restart if it never comes). ' _
        ask 'Did the picture come back without faults?' "$f"
        for w in 'Plug the charger in' 'Pull the charger out'; do
            read -r -p "$w, wait 10 s, then Enter. " _
            echo "$w: $(grep -H . /sys/class/power_supply/qcom-battmgr-{ac,usb}/online $BAT/status | sed 's#.*/power_supply/##' | tr '\n' ' ')" | tee -a "$f"
        done
        journalctl -k -b --no-pager -o short-monotonic | grep -vE 'audit|ath12k' > "$S/next-kernel.txt"
        echo "Done. Now restart into \"Ubuntu on SSD\" and run this again for the rest."; exit 0 ;;
    7.4.0-glymur-38) ;;
    *) echo "this is $(uname -r); boot 7.4.0-glymur-38 (\"Ubuntu on SSD\")"; exit 1 ;;
esac
modprobe qcom_stats 2>/dev/null

# What a step has changed, put back even if it is ended with Ctrl+C
UNDO=
undo() { local u=$UNDO; UNDO=; [ -z "$u" ] || eval "$u"; }
trap undo EXIT; trap 'exit 130' INT TERM

# ---- Steps
dump() {
    local f got= b
    while read -r f; do
        [ "$(sha256sum < "$f" | cut -c1-16)" = fabc63ee6c2ee9de ] && { got=$f; break; }
    done < <(find "$LOG" /var/lib/glymur* "$H" -xdev -type f -size 60813447c 2>/dev/null)
    # collect-logs.sh takes it from here
    if [ -n "$got" ]; then mkdir -p "$LOG/adsp-restart"; [ "$(dirname "$got")" = "$LOG/adsp-restart" ] || cp -n "$got" "$LOG/adsp-restart/"; fi
    b=$(journalctl --list-boots --no-pager 2>/dev/null | awk '$2 ~ /^41b476ff/ {print $2}')
    b=${b:+$(journalctl -k -b "$b" --no-pager -o short-monotonic 2>/dev/null | tail -1 | cut -c1-15)}
    finish dump "memory dump ${got:-NOT FOUND}; log of boot 41b476ff $([ -n "$b" ] && echo "ends at $b" || echo NOT FOUND)"
}
power() {
    if dead; then finish power 'not run: the DSP is dead'; rm -f "$S/power.done"; return 1; fi
    bash "$HERE/check-power.sh" | tee "$S/power.txt"
    bash "$HERE/check-idle.sh" | tee "$S/idle.txt"
    if grep -q 'full load' "$S/power.txt"; then finish power "$(grep 'idle, darkest' "$S/power.txt" | cut -c1-40)"; else return 1; fi
}
votes() { python3 "$HERE/check-pdp-table.py" --votes | tee "$S/votes.txt"; finish votes "$(grep -c 'one core' "$S/votes.txt") of 4 lines on differing cores"; }
load() { python3 "$HERE/check-pdp-table.py" --load | tee "$S/load.txt"; finish load "$(grep 'asked' "$S/load.txt" | tail -1)"; }
eyes() {
    local k=org.gnome.settings-daemon.plugins.color a b c d o=$S/eyes.txt
    g() { asuser gsettings "$@"; }
    a=$(g get $k night-light-enabled); b=$(g get $k night-light-schedule-automatic)
    c=$(g get $k night-light-schedule-from); d=$(g get $k night-light-schedule-to)
    echo "before: $a $b $c $d" > "$o"
    echo 'Watch the colours of the screen for the next 10 seconds.'; sleep 3
    g set $k night-light-schedule-automatic false; g set $k night-light-schedule-from 0.0
    g set $k night-light-schedule-to 23.99; g set $k night-light-enabled true
    sleep 8
    ask 'Has the picture turned clearly warmer (yellow)?' "$o"
    g set $k night-light-enabled "$a"; g set $k night-light-schedule-automatic "$b"
    g set $k night-light-schedule-from "$c"; g set $k night-light-schedule-to "$d"
    finish eyes "$(tail -1 "$o")"
}
sleep_on() {
    local m; m=$(systemctl is-enabled suspend.target 2>/dev/null)
    [ "$m" != masked ] || { systemctl unmask sleep.target suspend.target > /dev/null 2>&1; echo 'sleep was switched off; on again'; }
}
sleep_() {
    local mask m w
    # What Wi-Fi's firmware reports as it wakes the laptop; the bytes need both
    mask=/sys/module/ath12k/parameters/debug_mask; w=$(cat $mask)
    m=$(cat /sys/power/pm_debug_messages)
    UNDO="audio start; echo $m > /sys/power/pm_debug_messages; echo $w > $mask; echo 'func ath12k_dbg_dump -p' > /sys/kernel/debug/dynamic_debug/control"
    echo $((w | 2)) > $mask; echo 'func ath12k_dbg_dump +p' > /sys/kernel/debug/dynamic_debug/control
    echo 1 > /sys/power/pm_debug_messages
    sleep_on; audio stop; sleep 6
    echo; echo '>>> Close the lid now and leave it closed for at least an hour, best overnight.'
    echo '>>> Then open it and wait half a minute. Nothing else to press.'
    python3 "$HERE/record-sleeps.py" | tee "$S/sleep.txt"
    undo
    if grep -q '^RESULT: recorded' "$S/sleep.txt"; then finish sleep "$(grep ' sleeps, ' "$S/sleep.txt")"; else return 1; fi
}
connected() {
    local t0; t0=$(date +%s)
    UNDO="python3 '$HERE/check-pdp-table.py' --set 3090,3450 | tail -2; audio start"
    sleep_on; audio stop; sleep 3
    # Does the speed asked for outlast a sleep? The driver must know.
    python3 "$HERE/check-pdp-table.py" --set 2000,2000 | tail -2 | tee "$S/connected.txt"
    bash "$HERE/check-power.sh" --connected | tee -a "$S/connected.txt"
    { echo 'after the sleep, asked for 2000 before it:'; python3 "$HERE/check-pdp-table.py" --speed | tail -1; } | tee -a "$S/connected.txt"
    undo
    journalctl -k --no-pager -o short-monotonic --since "@$t0" | grep -v ath12k > "$S/connected-kernel.txt"
    grep -q '^asleep' "$S/connected.txt" || return 1
    finish connected "$(grep '^asleep' "$S/connected.txt"); $(grep '^RESULT' "$S/connected.txt" | tail -1)"
}
memdump() {
    local r d c o i
    for r in /sys/class/remoteproc/remoteproc*; do [ "$(cat "$r/name")" = adsp ] && break; done
    d=/sys/kernel/debug/remoteproc/${r##*/}
    [ "$(cat "$r/name")" = adsp ] && [ -w "$d/crash" ] || { echo 'no memory dump: no such file'; return 1; }
    for i in $(seq 40); do fuser /dev/snd/pcm* > /dev/null 2>&1 || break; sleep 1; done
    ! fuser /dev/snd/pcm* 2>/dev/null || { echo 'no memory dump: a program still holds the sound device'; return 1; }
    o=$LOG/dsp-dump-$(date +%Y%m%dT%H%M%S); mkdir -m 700 "$o"; sync
    echo enabled > "$d/coredump"; echo 1 > "$d/crash"
    for i in $(seq 60); do
        for c in /sys/class/devcoredump/devcd*; do
            [ -e "$c/data" ] || continue
            timeout 60 cat "$c/data" > "$o/adsp.elf"; echo 1 > "$c/data"; echo disabled > "$d/coredump"
            sync; echo "memory dump: $(stat -c %s "$o/adsp.elf") bytes"; return 0
        done
        sleep 0.5
    done
    echo disabled > "$d/coredump"; echo 'no memory dump appeared'; return 1
}
dsp() {
    local card n=0 end r t
    if dead; then echo 'The DSP has already stopped answering: taking what there is.'; audio stop
    else
        UNDO='audio start'; audio stop; sleep 6
        card=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
        for r in 'RX_CODEC_DMA_RX_0 Audio Mixer MultiMedia5' 'MultiMedia2 Mixer VA_CODEC_DMA_TX_0'; do amixer -q -D "hw:$card" cset "name='$r'" 1; done
        out() { timeout -k 8 15 aplay -q -D "plughw:$card,4" -t raw -f S16_LE -r 48000 -c 2 -s 9600 /dev/zero 2>> "$S/dsp-err.txt"; }
        in_() { timeout -k 8 15 arecord -q -D "plughw:$card,1" -t raw -f S16_LE -r 48000 -c 2 -s 9600 /dev/null 2>> "$S/dsp-err.txt"; }
        # A fixed length: aplay hangs when a signal ends it
        : > "$S/dsp-err.txt"; out; t=$?; in_; r=$?; echo "headphone stream $t, microphone stream $r (0 is good)" | tee "$S/dsp.txt"
        if [ "$r" != 0 ]; then echo 'the test streams do not run:'; tail -5 "$S/dsp-err.txt"; undo; return 1; fi
        [ "$t" = 0 ] || out() { in_; }
        echo 'Opening and closing them for up to 10 minutes. The speakers are not used.'
        end=$((SECONDS + 600))
        while [ $SECONDS -lt $end ] && [ ! -e "$STALLED" ]; do
            out; sleep "0.$(printf %03d $((RANDOM % 310 + 40)))"
            in_; sleep "0.$(printf %03d $((RANDOM % 310 + 40)))"
            n=$((n + 1)); [ $((n % 100)) = 0 ] && echo "$n rounds"
        done
    fi
    # The recorder needs a moment after the time-out
    if dead; then
        UNDO=
        for r in $(seq 40); do [ -e "$STALLED" ] && break; sleep 1; done
        t="STOPPED ANSWERING after $n rounds"; echo "$t" | tee -a "$S/dsp.txt"
        sleep 32; memdump | tee -a "$S/dsp.txt"
        finish dsp "$t; $(tail -1 "$S/dsp.txt")"
        echo '>>> Restart the laptop now: sound will not work until then. Then run this once more, for the last step.'
        exit 0
    fi
    savetrace good > /dev/null; undo
    finish dsp "no stall in $n rounds"
}
pack() {
    read -r -p 'Plug the boot stick in, wait until it shows up, then Enter. ' _
    bash "$HERE/collect-logs.sh" | tee "$S/pack.txt"
    grep -qE '^(On the stick|Not on the stick; saved)' "$S/pack.txt" && finish pack "$(tail -1 "$S/pack.txt")"
}

arm
if [ -n "${ONLY:-}" ]; then
    f=$ONLY; [ "$f" = sleep ] && f=sleep_
    title "$ONLY"; "$f"; exit
fi
done_ dump || { title 'the memory dump and the log of the last stall'; dump; }
if ! done_ power || ! done_ votes || ! done_ load; then
    until discharging; do read -r -p 'Pull out the charger and everything on USB, close all programs, then Enter. ' _; sleep 3; done
fi
done_ power || { title 'power, 6 minutes, hands off'; power || exit 1; }
done_ votes || { title 'CPU speed: cores that differ, 1 minute'; votes; }
done_ load || { title 'CPU speed: full load up to the highest level, 1 minute'; read -r -p 'Save your work first. Enter. ' _; load; }
done_ eyes || { title 'Night Light, 15 seconds'; eyes; }
done_ sleep || { title 'a long sleep on battery, nothing on USB'; read -r -p 'Nothing plugged in, work saved? Enter. ' _; sleep_ || exit 1; }
done_ connected || { title 'a sleep with everything plugged in, 12 minutes'; read -r -p 'On battery: plug in the hub with monitor, stick, card reader and receiver, but NOT the phone. Enter. ' _; connected || exit 1; }
done_ dsp || { title 'the audio DSP, up to 10 minutes'; read -r -p 'No headset plugged in, work saved? Enter. ' _; dsp || exit 1; }
done_ pack || { title 'packing'; pack; }
echo; status
