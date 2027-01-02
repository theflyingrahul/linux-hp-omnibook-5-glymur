#!/usr/bin/env bash
set -u

# What changed in kernels -41 and -42, in one command that goes on where it stopped:
#   sudo bash test-42.sh [--status | --again STEP]
# new (what can be read off), charge (pausing it), timer (waking at a set time), video (the newer firmware), record (no empty headset recording), sides (left stays left), clean (no pops in a
# longer playback), jack (a plug is noticed while the codec sleeps), usb (the receiver in the USB-A port), sleep
# (one short one, and the first things again). docs/linux-runbook-42-2027-01-02.md

STEPS="new charge timer video record sides clean jack usb sleep"
KREL=7.4.0-glymur-42
case "${1:-}" in '' | --status | --again) ;; *) echo 'usage: test-42.sh [--status | --again STEP]'; exit 1 ;; esac
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-42; LOG=/var/log/glymur; SUM=$LOG/test-42-summary.txt
TX=0x07630000; RX=0x06a80000                      # the headset's two SoundWire controllers
PTX=/sys/bus/platform/devices/7630000.soundwire/power
PRX=/sys/bus/platform/devices/6a80000.soundwire/power
WAKE=/sys/module/soundwire_qcom/parameters/listen_for_wake
mkdir -p "$S" "$LOG"
done_() { [ -e "$S/$1.done" ]; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
title() { printf '\n######## %s\n' "$*"; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first (\"Ubuntu on SSD\")"; exit 1; }
CARD=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
CODEC=$(ls -d /sys/bus/soundwire/devices/*0217:0110*/power 2>/dev/null | head -1)
[ -n "$CARD" ] && [ -n "$CODEC" ] && [ -r "$PTX/control" ] || { echo 'the sound card or the headset codec is missing'; exit 1; }

klog() { journalctl -k -b --no-pager -o cat; }
stuck() { klog | grep -cF 'link failed to disconnect'; }
power() { local p; for p in "$PTX" "$PRX" "$CODEC"; do echo "$1" > "$p/control"; done; }
resume_charge() { # only if it is still paused
    local f=/sys/class/power_supply/qcom-battmgr-bat/charge_behaviour
    case "$(cat "$f" 2>/dev/null)" in *'[inhibit-charge]'*) echo auto > "$f" && echo 'charging goes on' ;; esac
}
ec_log() { echo "func gpi_process_events $1p" > /sys/kernel/debug/dynamic_debug/control 2>/dev/null; } # + or -
quiet() { echo N > "$WAKE" 2>/dev/null; power auto; resume_charge; ec_log -; }
trap quiet EXIT
trap 'exit 130' INT TERM

BAT=/sys/class/power_supply/qcom-battmgr-bat
DT=/sys/firmware/devicetree/base
new() { # everything that needs no hands
    local bad= v f r n
    say() { if [ "$2" -eq 0 ]; then echo "  ok    $1"; else echo "  FAIL  $1"; bad="$bad $1;"; fi; }
    v=$(cat /sys/firmware/acpi/bgrt/xoffset 2>/dev/null) ; f=$(cat /sys/firmware/acpi/bgrt/yoffset 2>/dev/null)
    [ "$v,$f" = 900,492 ]; say "HP's own boot logo (at ${v:-nothing},${f:-nothing})" $?
    v=$(cat /sys/class/rtc/rtc0/name 2>/dev/null); case "$v" in *pm8xxx*) true ;; *) false ;; esac; say "the clock is rtc0 (${v:-none})" $?
    r=$(grep -lE 'rtc[-_]glink' /sys/class/rtc/rtc*/name 2>/dev/null | head -1); [ -n "$r" ]; say "the wake timer ($r)" $?
    v=$(cat $BAT/charge_behaviour 2>/dev/null); case "$v" in *inhibit-charge*) true ;; *) false ;; esac; say "pausing the charge ($v)" $?
    f=$(grep -l . /sys/bus/auxiliary/devices/pmic_glink.power-supply.*/power/wakeup 2>/dev/null | head -1)
    [ "$(cat "$f" 2>/dev/null)" = enabled ]; say 'a low battery may wake the laptop' $?
    n=$(find $DT/cpus/domain-idle-states/cluster-sleep-0 -name system-state 2>/dev/null | wc -l); [ "$n" -eq 1 ]; say 'the deep state of a CPU cluster only while asleep' $?
    v=$(eglinfo -B 2>/dev/null | grep -m1 -oE 'Mesa [0-9][^ ]*( \([^)]*\))?' || sudo -u "$SUDO_USER" eglinfo -B 2>/dev/null | grep -m1 -oE 'Mesa [0-9][^ ]*( \([^)]*\))?')
    case "$v" in *27.0*) true ;; *) false ;; esac; say "the new Mesa (${v:-not named})" $?
    n=$(klog | grep -cE 'Oops|Call trace|Internal error|SMMU may be deadlocked'); [ "$n" -eq 0 ]; say "no crash in the kernel log ($n)" $?
    # for information: the firmware warns below this charge, and what the desktop does then
    v=$(cat "$BAT/energy_empty" 2>/dev/null); f=$(cat "$BAT/energy_full" 2>/dev/null)
    [ "${v:-0}" -gt 0 ] && [ "${f:-0}" -gt 0 ] && echo "  the battery's alert level: $((v / 1000)) mWh, $((v / (f / 1000))) per mille of the full charge"
    echo "  at a very low battery the desktop does: $(busctl --json=short call org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower GetCriticalAction 2>/dev/null | grep -oE '(PowerOff|HybridSleep|Hibernate|Suspend|Ignore)' || echo unknown)"
    echo; echo '  what waits for a driver:'; klog | grep -oE 'sync_state\(\) pending due to [^ ]+' | sort | uniq -c
    if [ -z "$bad" ]; then echo 'RESULT: PASS'; else echo "RESULT: FAIL:$bad"; fi
}
charge() {
    local p0 p1 p2 cap
    read -r -p 'Plug the charger in, then Enter. Nothing else to do for a minute. ' _
    sleep 8; cap=$(cat $BAT/capacity); p0=$(($(cat $BAT/power_now) / 1000)); echo "charging: $(cat $BAT/status), $p0 mW, $cap %"
    [ "$(cat $BAT/status)" = Charging ] || { echo 'RESULT: not done: it does not charge now (full, or at the limit); again below 75 %'; return; }
    echo inhibit-charge > $BAT/charge_behaviour || { echo 'RESULT: FAIL: the firmware refuses'; return; }
    sleep 20; p1=$(($(cat $BAT/power_now) / 1000)); echo "paused: $(cat $BAT/status), $p1 mW, $(cat $BAT/charge_behaviour)"
    echo auto > $BAT/charge_behaviour; sleep 20; p2=$(($(cat $BAT/power_now) / 1000)); echo "again: $(cat $BAT/status), $p2 mW"
    if [ "${p1#-}" -lt 1500 ] && [ "$(cat $BAT/status)" = Charging ]; then echo "RESULT: PASS: $p0 mW, paused $p1 mW, then $p2 mW"
    else echo "RESULT: FAIL: $p0 mW, paused $p1 mW, then $p2 mW ($(cat $BAT/status))"; fi
}
timer() { bash "$HERE/test-wake-timer.sh"; }
video() {
    local out r v
    echo 'Close browsers and players. About three minutes.'
    out=$(mktemp); python3 "$HERE/check-video-formats.py" dec- enc-h264-720p enc-hevc-720p enc-h264-1080p enc-hevc-1080p enc-h264-2160p | tee "$out"
    r=$(grep -oE '[0-9]+ of [0-9]+ pass' "$out"); rm -f "$out"
    v=$(strings -n 20 /usr/lib/firmware/updates/qcom/glymur/hp/omnibook-5-16-bf1xxx/qcvss8480.mbn 2>/dev/null | grep -m1 -oE 'vfw-3\.6:rel[0-9]+|video-firmware\.3\.6')
    echo "firmware installed: ${v:-unknown}"
    # shellcheck disable=SC2086
    set -- $r
    if [ $# -ge 3 ] && [ "$1" -eq "$3" ]; then echo "RESULT: PASS: $r with $v"; else echo "RESULT: FAIL: ${r:-no result} with $v"; fi
}

# reg ADDRESS [VALUE]: one register of a controller that is awake
reg() {
    [ "$(cat "$PTX/runtime_status")$(cat "$PRX/runtime_status")" = activeactive ] || { echo asleep; return 1; }
    python3 - "$@" <<'PY'
import mmap, os, sys
a = int(sys.argv[1], 0)
fd = os.open('/dev/mem', os.O_RDWR | os.O_SYNC)
w = memoryview(mmap.mmap(fd, 0x1000, offset=a & ~0xfff)).cast('I')
if len(sys.argv) > 2:
    w[(a & 0xfff) // 4] = int(sys.argv[2], 0)
print(hex(w[(a & 0xfff) // 4]))
PY
}
# What HP's driver has different from ours, by hand. HP's is no model: on Windows
# this headset pops. So a setting counts only if it is also clean. The controllers stay awake
# meanwhile; the next time they wake, the kernel sets its own values again.
change() {
    local c v
    power on; sleep 1
    case "$1" in
        bit9) for c in $TX $RX; do v=$(reg $((c + 0x10))) || return 1; reg $((c + 0x10)) $((v & ~0x200)) > /dev/null; done ;;
        sync) for c in 0x101c 0x105c; do v=$(reg $((RX + c))) || return 1; reg $((RX + c)) $((v & ~0xff0000)) > /dev/null; done ;;
    esac
    echo "  now: 0x10 is $(reg $((TX + 0x10))) and $(reg $((RX + 0x10))), RX frame $(reg $((RX + 0x101c))) $(reg $((RX + 0x105c)))"
}
back() { power auto; sleep 6; }

full() { # recordings: how many of them held data
    local n=0 i b sizes=
    for ((i = 0; i < $1; i++)); do
        b=$(timeout 4 arecord -q -D "hw:$CARD,5" -f S16_LE -r 48000 -c 2 -d 1 -t raw 2>/dev/null | wc -c)
        sizes="$sizes $b"; [ "$b" -ge 192000 ] && n=$((n + 1))
    done
    echo "  bytes:$sizes" >&2
    echo "$n"
}
route() { # the microphone's path, as the desktop sets it
    local c
    for c in 'MultiMedia6 Mixer TX_CODEC_DMA_TX_3=1' 'TX DEC0 MUX=SWR_MIC' 'TX SMIC MUX0=SWR_MIC0' 'TX_AIF1_CAP Mixer DEC0=1'; do
        amixer -q -D "hw:$CARD" cset "name=${c%=*}" "${c##*=}" 2>/dev/null || echo "  could not set ${c%=*}"
    done
}
bank() { # 0 or 1, or "?" if it cannot be read
    local v; v=$(reg $(($1 + 0x104c)) 2>/dev/null); case "$v" in 0x*) echo $((v & 1)) ;; *) echo '?' ;; esac
}
ports() { echo "port 2: $(reg $((TX + 0x1324))) $(reg $((TX + 0x1364)))"; }
banks() { # which register bank the two controllers think they are in, around a recording
    local a
    power on; sleep 1; echo "  bank before: $(bank $TX) and $(bank $RX)"
    arecord -q -D "hw:$CARD,5" -f S16_LE -r 48000 -c 2 -d 2 -t raw > /dev/null 2>&1 & a=$!
    sleep 1; echo "  bank during: $(bank $TX) and $(bank $RX); $(ports)"
    wait "$a"; echo "  bank after:  $(bank $TX) and $(bank $RX); $(ports)"
    back
}
record() {
    local n m c
    read -r -p 'Close everything that plays or records, plug the headset in, then Enter. Hands off for 20 seconds. ' _
    route
    n=$(full 12); echo "as the kernel does it: $n of 12 full"
    banks
    [ "$n" -lt 12 ] || { echo 'RESULT: PASS: no empty recording'; return; }
    for c in bit9 sync; do
        change $c || { echo "  $c: not possible, the controllers slept"; back; continue; }
        m=$(full 8); echo "with $c as in Windows: $m of 8 full"; back
        [ "$m" -lt 8 ] || { echo "RESULT: FAIL: $n of 12 full, but all with $c as in Windows"; return; }
    done
    echo "RESULT: FAIL: $n of 12 full, and the two settings by hand change nothing"
}

tones() { # six tones on the left, the port off and on between them
    python3 - "$CARD" <<'PY'
import math, mmap, os, struct, subprocess, sys, threading, time
N, SEG = 6, 2.0
fd = os.open('/dev/mem', os.O_RDWR | os.O_SYNC)
w = memoryview(mmap.mmap(fd, 0x10000, offset=0x06a80000)).cast('I')
tone = b''.join(struct.pack('<hh', int(1000 * math.sin(2 * math.pi * 440 * i / 48000)), 0) for i in range(48000))
p = subprocess.Popen(['aplay', '-q', '-D', f'hw:{sys.argv[1]},4', '-f', 'S16_LE', '-r', '48000', '-c', '2', '-t', 'raw',
                      '--buffer-time=200000'], stdin=subprocess.PIPE)
def feed():
    try:
        for _ in range(int(N * SEG) + 1):
            p.stdin.write(tone)
        p.stdin.close()
    except (BrokenPipeError, ValueError):
        pass
threading.Thread(target=feed, daemon=True).start()
time.sleep(.6)
# port 1, in the bank that is in use
reg = next((r for r in (0x1224 // 4, 0x1264 // 4) if p.poll() is None and w[r] >> 24), None)
if reg is None:
    p.terminate()
    sys.exit('  the playback port is not on')
v = w[reg]
print('  1', end='', flush=True)
time.sleep(SEG - .6)
for i in range(2, N + 1):
    w[reg] = v & 0xffffff
    time.sleep(.3)
    w[reg] = v
    print(f' {i}', end='', flush=True)
    time.sleep(SEG - .3)
print()
p.terminate()
p.wait()
PY
}
listen() { # label: sets "heard" and "pops"
    heard=; pops=
    power on; sleep 1
    tones || { heard='?'; return; }
    read -r -p "$1: which side, six letters like LLRLRL (x = heard nothing): " heard
    heard=$(tr 'a-z' 'A-Z' <<< "$heard" | tr -cd 'LRX'); echo "  $1: $heard"
    read -r -p 'Any pops or crackling? [y/N] ' pops
    case "$pops" in [yY]*) pops=' with pops' ;; *) pops= ;; esac; echo "  $1: ${pops:- clean}"
}
sides() {
    local out=$LOG/test-42-sides-auto.txt
    [ -f "$HERE/check-headset-sides.py" ] || { by_ear; return; }
    python3 "$HERE/check-headset-sides.py" | tee "$out"
    if [ "${PIPESTATUS[0]}" -ne 0 ] || ! grep -q '^RESULT' "$out" || grep -q 'RESULT: not done' "$out"; then
        echo 'That did not work, so by ear instead.'
        by_ear
    fi
}
by_ear() {
    local first c
    echo 'Headset on, quiet room. Six quiet tones, 2 seconds each, all meant for the LEFT ear.'
    read -r -p 'Enter to start. ' _
    listen 'as the kernel does it'; first=$heard
    case "$first" in
        LLLLLL) back; echo "RESULT: ${pops:+FAIL:}${pops:-PASS:} always left"; return ;;
        RRRRRR) back; echo "RESULT: always right$pops: not random any more, but the sides are swapped"; return ;;
        ??????) ;;
        *) back; echo "RESULT: not done: $first"; return ;;
    esac
    for c in bit9 sync; do
        echo "Again, with $c as in Windows."
        change $c || { back; continue; }
        listen "$c"; back
        case "$heard" in LLLLLL | RRRRRR) echo "RESULT: FAIL: $first, but steady ($heard)$pops with $c as in Windows"; return ;; esac
    done
    echo "RESULT: FAIL: $first, and the two settings by hand change nothing"
}

clean() {
    local n
    echo 'Headset on. A quiet, steady tone in both ears for 45 seconds, started three times.'
    read -r -p 'Count the pops and crackles. Enter to start. ' _
    python3 - <<'PY' > /run/glymur-tone.raw
import math, struct, sys
t = b''.join(struct.pack('<hh', *(2 * [int(300 * min(1, i / 4800) * math.sin(2 * math.pi * 220 * i / 48000))])) for i in range(48000))
s = b''.join(struct.pack('<hh', *(2 * [int(300 * math.sin(2 * math.pi * 220 * i / 48000))])) for i in range(48000))
sys.stdout.buffer.write(t + s * 14)
PY
    for n in 1 2 3; do aplay -q -D "hw:$CARD,4" -f S16_LE -r 48000 -c 2 -t raw /run/glymur-tone.raw || echo '  could not play'; sleep 4; done
    rm -f /run/glymur-tone.raw
    read -r -p 'How many pops or crackles in all (0 = none)? ' n
    n=$(tr -cd '0-9' <<< "$n")
    case "$n" in '') echo 'RESULT: not done: no number given' ;; 0) echo 'RESULT: PASS: clean' ;; *) echo "RESULT: FAIL: $n pops in 45 s" ;; esac
}

line() { awk '$1 == "gpio193" {print $4; exit}' /sys/kernel/debug/gpio; }
wakes() { awk '/swr_wake_irq/ {for (i = 2; i <= 13; i++) n += $i} END {print n + 0}' /proc/interrupts; }
asleep() { local i; for ((i = 0; i < 15; i++)); do [ "$(cat "$PTX/runtime_status")" = suspended ] && return 0; sleep 1; done; return 1; }
jack() {
    local s0 s1 lo=0 hi=0 i a b n=0 mon ev
    power auto
    read -r -p 'Pull the headset out and close everything that plays, then Enter. ' _
    s0=$(stuck)
    amixer -D "hw:$CARD" cget 'name=GE 35 Detected Mode' > /dev/null 2>&1
    asleep || { echo 'RESULT: not done: something keeps the codec awake'; return; }
    sleep 1; s1=$(stuck)
    echo "the bus stops: $([ "$s1" -eq "$s0" ] && echo yes || echo 'NO, link failed to disconnect')"
    for ((i = 0; i < 50; i++)); do case "$(line)" in high) hi=$((hi + 1)) ;; *) lo=$((lo + 1)) ;; esac; sleep .05; done
    echo "its data line while it sleeps: $lo times low, $hi times high"
    [ -w "$WAKE" ] || { echo 'RESULT: not done: this kernel has no listen_for_wake'; return; }
    echo Y > "$WAKE"
    amixer -D "hw:$CARD" cget 'name=GE 35 Detected Mode' > /dev/null 2>&1
    asleep || true
    a=$(wakes); sleep 15; b=$(wakes)
    echo "listening for 15 s without touching it: woken $((b - a)) times"
    if [ $((b - a)) -gt 2 ]; then
        echo N > "$WAKE"
        echo "RESULT: FAIL: the line wakes the bus by itself ($((b - a)) times in 15 s)"; return
    fi
    ev=$(mktemp)
    stdbuf -oL alsactl monitor "hw:$CARD" > "$ev" 2>&1 & mon=$!
    sleep 1
    for i in in out in out; do
        asleep || true; : > "$ev"
        read -r -p "Headset $i, then Enter. " _
        sleep 2
        if grep -q 'Jack' "$ev"; then n=$((n + 1)); echo "  $i: noticed"; else echo "  $i: not noticed"; fi
        amixer -D "hw:$CARD" cget 'name=GE 35 Detected Mode' > /dev/null 2>&1
    done
    kill "$mon" 2>/dev/null; wait "$mon" 2>/dev/null; rm -f "$ev"
    echo "woken $(($(wakes) - b)) times in all"; echo N > "$WAKE"
    if [ "$n" -eq 4 ]; then echo 'RESULT: PASS: noticed while asleep, 4 of 4'; else echo "RESULT: FAIL: noticed $n of 4"; fi
}

usb() {
    bash "$HERE/test-usb-a-repeater.sh"
}
tuned() { # HP's values still in the chip?
    local bus p
    bus=$(ls -d /sys/bus/platform/devices/b94000.i2c/i2c-* 2>/dev/null | sed 's/.*i2c-//' | head -1)
    [ -n "$bus" ] || return 1
    for p in 01:02 03:80 04:10 05:20 06:40 07:01 0b:80 0f:00; do
        [ "$(i2cget -f -y "$bus" 0x6f "0x${p%:*}" 2>/dev/null)" = "0x${p#*:}" ] || return 1
    done
}
ec_reason() { # why the first message to HP's controller after a sleep fails; for information only
    klog | grep -oE 'type:22( [0-9a-f]{8}){4}' | awk '
        substr($4, 1, 2) == "10" { n[substr($5, 5)]++ }
        END { for (s in n) printf "  controller chip: %d failed, status 0x%s (%s)\n", n[s], s,
              s == "0040" ? "no answer: it sleeps" : "not a plain missing answer" }'
}
sleep_() {
    local bad= n0 n1 f0 f1 w= s0 r
    [ "$(systemctl is-enabled suspend.target 2>/dev/null)" != masked ] || systemctl unmask sleep.target suspend.target
    n0=$(cat /sys/power/suspend_stats/success); f0=$(cat /sys/power/suspend_stats/fail); s0=$(stuck)
    ec_log +
    read -r -p 'Save your work, headset in. Close the lid for two minutes, open it, log in, then Enter. ' _
    ec_log -; ec_reason
    n1=$(cat /sys/power/suspend_stats/success); f1=$(cat /sys/power/suspend_stats/fail)
    echo "sleeps: $((n1 - n0)) worked, $((f1 - f0)) failed"
    [ "$n1" -gt "$n0" ] || bad="$bad it did not sleep;"
    for _ in $(seq 20); do grep -qx up /sys/class/net/wl*/operstate 2>/dev/null && { w=1; break; }; sleep 1; done
    if [ -n "$w" ]; then echo "Wi-Fi is back"; else bad="$bad Wi-Fi did not come back;"; fi
    klog | grep -q 'CMD timeout' && bad="$bad the audio DSP stopped answering;"
    [ "$(stuck)" -eq "$s0" ] || bad="$bad the headset's bus did not stop;"
    klog | grep -q 'no wakeup for a low battery' && bad="$bad the low-battery warning was not set;"
    klog | grep -q 'failed to announce' && bad="$bad the charger firmware was not told about the sleep;"
    if tuned; then echo "the USB-A chip has HP's values"; else bad="$bad the USB-A chip lost HP's values;"; fi
    route; r=$(full 4); echo "headset recordings: $r of 4 full"
    [ "$r" -eq 4 ] || bad="$bad $((4 - r)) of 4 recordings empty;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
run() {
    local s=$1 r
    title "$2"
    "$3" 2>&1 | tee "$LOG/test-42-$s.txt"
    r=$(grep -h '^RESULT' "$LOG/test-42-$s.txt" | tail -1 | sed 's/^RESULT: //')
    echo "${r:-no result}" > "$S/$s.done"
    printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$s" "${r:-no result}" >> "$SUM"; sync
}

done_ new || run new 'what can be read off' new
done_ charge || run charge 'pausing the charge (1 minute)' charge
done_ timer || run timer 'waking at a set time (3 minutes)' timer
done_ video || run video 'video in hardware (3 minutes)' video
done_ record || run record 'headset recordings (1 minute)' record
done_ sides || run sides 'left and right (3 minutes)' sides
done_ clean || run clean 'a longer playback (1 minute)' clean
done_ jack || run jack 'the jack while the codec sleeps (2 minutes)' jack
done_ usb || run usb 'the USB-A port (3 minutes)' usb
done_ sleep || run sleep 'one short sleep' sleep_
echo; status
echo 'Next step: docs/linux-runbook-42-2027-01-02.md'
