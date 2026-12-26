#!/usr/bin/env bash
set -u

# Repeats a suspend and resume of all drivers, without sleeping, until the
# audio DSP stops answering (seen on -17 and, in one of 22 rounds, on -36).
#   sudo bash check-dsp-stall.sh [ROUNDS]              audio as usual; default 100
#   sudo bash check-dsp-stall.sh [ROUNDS] --silence    a silent stream is open in each round
#   sudo bash check-dsp-stall.sh [ROUNDS] --no-audio   audio services stopped
# --silence is the hard test: the DSP died while a stream was closed after a
# resume, and in 100 rounds without it no stream was seen open.
# About 14 s a round (20 s with --silence); nobody is needed. Save everything first: a stall can
# freeze the laptop. Ctrl+C ends it cleanly between rounds.
# docs/runbook-results-36-2026-12-26.md

ROUNDS=100
NOAUDIO=0
SILENCE=0
for a in "$@"; do
    case "$a" in
        --no-audio) NOAUDIO=1 ;;
        --silence) SILENCE=1 ;;
        ''|*[!0-9]*) echo 'usage: check-dsp-stall.sh [ROUNDS] [--silence | --no-audio]' >&2; exit 1 ;;
        *) ROUNDS=$a ;;
    esac
done
[ "$NOAUDIO$SILENCE" != 11 ] || { echo "--silence or --no-audio, not both" >&2; exit 1; }
[ "$ROUNDS" -gt 0 ] || { echo 'ROUNDS must be at least 1' >&2; exit 1; }
[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
# While it runs, nothing else may put the laptop to sleep: pm_test is global.
if [ -z "${DSP_STALL_INHIBITED:-}" ]; then
    export DSP_STALL_INHIBITED=1
    exec systemd-inhibit --what=sleep:idle:handle-lid-switch --who=check-dsp-stall --why='driver test' \
        bash "${BASH_SOURCE[0]}" "$@"
fi

PWR=/sys/power
grep -qw platform "$PWR/pm_test" 2>/dev/null || { echo 'this kernel has no pm_test'; exit 1; }
grep -q s2idle "$PWR/mem_sleep" || { echo 'no s2idle'; exit 1; }
LOG=/var/log/glymur
SUM=$LOG/dsp-stall-summary.txt
MODE=audio; [ "$NOAUDIO" = 1 ] && MODE=no-audio
[ "$SILENCE" = 1 ] && MODE=silence
OUT=$LOG/dsp-stall-$(date +%Y%m%dT%H%M%S)-$MODE.txt
mkdir -p "$LOG"
# Ctrl+C reaches the whole group: the log must outlive it, or cleanup is lost.
trap '' PIPE INT TERM
exec > >(sed -u -E 's/\b([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b/xx:xx:xx:xx:xx:xx/g' | tee "$OUT") 2>&1
BAT=/sys/class/power_supply/qcom-battmgr-bat
TIMEOUT='qcom-(apm|prm) .*CMD timeout'
BEGAN=$(date +%s)
mark() { logger -t check-dsp-stall "$*"; journalctl --sync 2>/dev/null; sync; }
klog() { journalctl -k -b --no-pager -o short-precise --since "@$BEGAN"; }
# The sockets go first, or a client starts the daemons again.
AUDIO="pipewire.socket pipewire-pulse.socket wireplumber.service pipewire-pulse.service filter-chain.service pipewire.service"
audio() { timeout 30 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" systemctl --user "$@" $AUDIO; }
# The open sound streams: which, in what state, by whom.
streams() {
    local s
    for s in /proc/asound/card*/pcm*/sub*/status; do
        [ -r "$s" ] || continue
        printf '%s=%s ' "$(echo "$s" | cut -d/ -f4,5)" "$(awk 'NR == 1 {print $NF}' "$s")"
    done
}

# Two seconds of silence into the default sink, so the stream is open when the
# drivers suspend and the desktop closes it after the resume.
ZERO=$(mktemp /tmp/dsp-stall-XXXXXX.wav); chmod 644 "$ZERO"
silence() {
    timeout 20 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" pw-play "$ZERO" >/dev/null 2>&1 &
    sleep 1
}
# After a failed firmware start the driver leaves the interface closed. A real
# sleep has NetworkManager open it again; a practice round does not.
WIFI=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: '$2 == "wifi" {print $1; exit}')
wifi_is_up() { [ $(( $(cat "/sys/class/net/$WIFI/flags" 2>/dev/null || echo 1) & 1 )) = 1 ]; }
WIFI_WAS=0; [ -n "$WIFI" ] && wifi_is_up && WIFI_WAS=1
wifi_fix() {
    [ "$WIFI_WAS" = 1 ] && ! wifi_is_up || return
    # The driver's own recovery takes up to about 20 s.
    for _ in $(seq 20); do klog | grep -q 'recovered from the failed resume' && break; sleep 1; done
    timeout 10 nmcli radio wifi off; sleep 2; timeout 10 nmcli radio wifi on; sleep 3
    if wifi_is_up; then echo "round $1: Wi-Fi was left off; on again"; else echo "round $1: Wi-Fi is off and did not come back"; fi
}

MEMWAS=$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$PWR/mem_sleep")
STOP=0 STOPPED=0 STALL=0
cleanup() {
    # Left on, pm_test would turn every later sleep into a practice round.
    echo none > "$PWR/pm_test"
    [ -n "$MEMWAS" ] && echo "$MEMWAS" > "$PWR/mem_sleep"
    rm -f -- "$ZERO"
    [ "$STOPPED" = 1 ] && [ "$STALL" = 0 ] && audio start && echo 'audio services on again'
    sync
}
trap cleanup EXIT
trap 'STOP=1; echo "stopping after this round"' INT TERM

# What the machine looked like, each part with a limit: some may block.
evidence() {
    local p
    echo; echo '==== kernel log up to the stall'
    klog | grep -vE 'PM: calling|returned 0 after [0-9]{1,4} usecs|VFW_|mhi mhi0' | tail -150
    echo; echo '==== audio services around it'
    timeout 10 journalctl -b --no-pager -o short-precise --since "@$1" | grep -iE 'pipewire|wireplumber|gsd-media|ASoC|soundwire|check-dsp' | tail -40
    echo; echo '==== blocked tasks'
    for p in /proc/[0-9]*; do
        [ "$(awk '/^State:/ {print $2}' "$p/status" 2>/dev/null)" = D ] || continue
        echo "-- ${p#/proc/} $(cat "$p/comm" 2>/dev/null)"; timeout 2 head -14 "$p/stack" 2>/dev/null
    done
    echo; echo "==== streams: $(streams)"
    for p in /sys/class/remoteproc/remoteproc*; do echo "$(cat "$p/name"): $(cat "$p/state")"; done 2>/dev/null
    sync
}

uname -r; tr -d '\0' < /sys/firmware/devicetree/base/model; echo
echo "mode $MODE, $ROUNDS rounds, battery $(cat $BAT/status 2>/dev/null) $(cat $BAT/capacity 2>/dev/null) %"
if journalctl -k -b --no-pager | grep -qE "$TIMEOUT"; then
    echo 'The DSP already stopped answering in this boot: restart first.'; exit 1
fi
if [ "$NOAUDIO" = 1 ]; then
    STOPPED=1; audio stop || { echo 'could not stop the audio services'; exit 1; }
    echo "programs that still have a sound device open: $(fuser /dev/snd/pcm* 2>/dev/null | wc -w)"
    sleep 6
fi
if [ "$SILENCE" = 1 ]; then
    python3 -c 'import sys, wave; w = wave.open(sys.argv[1], "wb"); w.setparams((2, 2, 48000, 0, "NONE", "")); w.writeframes(bytes(4 * 96000)); w.close()' "$ZERO"
    silence
    case "$(streams)" in *p=RUNNING*) ;; *) echo 'the silent stream did not start; is the sound working?'; exit 1 ;; esac
    sleep 8
fi
echo s2idle > "$PWR/mem_sleep"
echo 'Leave the laptop alone; the screen goes dark in every round.'

done_=0 refused=0 inrow=0 result=
for n in $(seq "$ROUNDS"); do
    [ "$STOP" = 0 ] || break
    if [ "$(cat $BAT/status 2>/dev/null)" = Discharging ] && [ "$(cat $BAT/capacity 2>/dev/null || echo 100)" -lt 20 ]; then
        echo 'battery below 20 %'; break
    fi
    [ "$SILENCE" = 1 ] && silence
    before=$(streams); t0=$(date +%s)
    mark "round $n: suspending"
    echo platform > "$PWR/pm_test"
    if echo mem > "$PWR/state"; then rc=ok; inrow=0; else rc=refused; refused=$((refused + 1)); inrow=$((inrow + 1)); fi
    echo none > "$PWR/pm_test"
    mark "round $n: back"
    # A command that gets no answer is reported after 5 s. An idle stream is
    # closed after about 5 s, so a stall then shows in the next round.
    sleep 6; [ "$SILENCE" = 1 ] && sleep 5
    done_=$n
    echo "$(date +%T) round $n $rc, $(cat $BAT/status 2>/dev/null); streams before: ${before:-none}; after: $(streams)"
    if klog | grep -qE "$TIMEOUT"; then
        STALL=1; result="STALL in round $n"
        echo ">>> The audio DSP stopped answering in round $n. Do not use the laptop yet."
        mark "$result"; evidence "$t0"
        audio --no-block stop
        break
    fi
    wifi_fix "$n"
    [ "$inrow" -lt 3 ] || { result="stopped: three rounds in a row refused"; klog | grep -E 'failed to (suspend|resume)' | tail -5; break; }
done
result=${result:-no stall in $done_ rounds}
[ "$refused" -eq 0 ] || result="$result, $refused refused"
printf '%s  %-9s %s, battery %s, %s\n' "$(date '+%m-%d %H:%M')" "$MODE" "$(uname -r)" "$(cat $BAT/status 2>/dev/null)" "$result" | tee -a "$SUM"
echo "log: $OUT"
[ "$STALL" = 0 ] || echo '>>> Save your work if you can, then restart. If it is frozen, hold the power button: the log is on the disk.'
