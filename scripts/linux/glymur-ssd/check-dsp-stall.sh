#!/usr/bin/env bash
set -u

# Repeats a suspend and resume of all drivers, without sleeping, until the
# audio DSP stops answering (seen on -17 and, in one of 22 rounds, on -36).
#   sudo bash check-dsp-stall.sh [ROUNDS]              audio as usual; default 60
#   sudo bash check-dsp-stall.sh [ROUNDS] --silence    a silent stream is open in each round; may pop
#   sudo bash check-dsp-stall.sh [ROUNDS] --wifi-off   Wi-Fi closed just before each suspend
#   sudo bash check-dsp-stall.sh [ROUNDS] --no-audio   audio services stopped
# --silence is the hard test: the DSP died while a stream was closed after a
# resume, and in 100 rounds without it no stream was seen open.
# It opens the speakers twice a round: they may pop each time. If the desktop
# wants them meanwhile it drops them ("Dummy Output"); put back at the end.
# About 5 s a round; nobody is needed. Save everything first: a stall can
# freeze the laptop. Ctrl+C ends it cleanly between rounds.
# notes/docs/runbook-results-36-2026-12-26.md

ROUNDS=60
NOAUDIO=0
SILENCE=0
WIFIOFF=0
for a in "$@"; do
    case "$a" in
        --no-audio) NOAUDIO=1 ;;
        --silence) SILENCE=1 ;;
        --wifi-off) WIFIOFF=1 ;;
        ''|*[!0-9]*) echo 'usage: check-dsp-stall.sh [ROUNDS] [--silence | --no-audio] [--wifi-off]' >&2; exit 1 ;;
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
[ "$WIFIOFF" = 1 ] && MODE=$MODE+wifi-off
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

# Silence straight to the sound card: opens in 0.03 s and closes in 0.1 s,
# where PipeWire would keep the stream for another 5 s.
PLAY=
play() {
    local i
    aplay -q -D plughw:0,0 -t raw -f S16_LE -r 48000 -c 2 /dev/zero >/dev/null 2>&1 & PLAY=$!
    # The stream must be ours: aplay ends at once if the desktop is playing.
    for i in $(seq 20); do kill -0 "$PLAY" 2>/dev/null || return 1; case "$(streams)" in *p=RUNNING*) sleep 0.05; kill -0 "$PLAY" 2>/dev/null; return ;; esac; sleep 0.05; done
    return 1
}
wp() { timeout 10 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" wpctl "$@" 2>/dev/null; }
sink() { wp inspect @DEFAULT_AUDIO_SINK@ | sed -n 's/.*node.name = "\(.*\)"/\1/p'; }
SINKWAS= VOLWAS=
sink_fix() {
    local d
    [ -n "$SINKWAS" ] && [ "$(sink)" != "$SINKWAS" ] || return 0
    d=$(wp status | sed -n '/Devices:/,/Sinks:/p' | awk '/\[alsa\]/ && /Qualcomm|OmniBook/ {gsub(/[^0-9 ]/, " "); print $1; exit}')
    [ -n "$d" ] && { wp set-profile "$d" 0; sleep 1; wp set-profile "$d" 1; sleep 2; }
    if [ "$(sink)" = "$SINKWAS" ]; then
        wp set-volume @DEFAULT_AUDIO_SINK@ "$VOLWAS"; echo 'the desktop had dropped the speakers; put back'
    else echo 'the desktop has lost the speakers: log out and in again'; fi
}
# Uptime, not the clock: that is set again after a resume.
ms() { local u; read -r u _ < /proc/uptime; echo $(( ${u/./} * 10 )); }
# Closing is where the DSP died: more than 2 s means it does not answer.
unplay() {
    local t
    [ -n "$PLAY" ] || return 0
    t=$(ms); kill "$PLAY" 2>/dev/null; wait "$PLAY" 2>/dev/null; PLAY=
    CLOSE=$(( $(ms) - t ))
    [ "$CLOSE" -lt 2000 ]
}
CLOSE=0
# After a failed firmware start the driver leaves the interface closed. A real
# sleep has NetworkManager open it again; a practice round does not.
WIFI=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: '$2 == "wifi" {print $1; exit}')
wifi_is_up() { [ $(( $(cat "/sys/class/net/$WIFI/flags" 2>/dev/null || echo 1) & 1 )) = 1 ]; }
WIFI_WAS=0; [ -n "$WIFI" ] && wifi_is_up && WIFI_WAS=1
wifi_fix() {
    [ "$WIFI_WAS" = 1 ] && ! wifi_is_up || return
    # The driver's own recovery takes up to about 20 s.
    for _ in $(seq 20); do journalctl -k -b --no-pager -o cat --since "@$t0" | grep -q 'recovered from the failed resume' && break; sleep 1; done
    timeout 10 nmcli radio wifi off; sleep 2; timeout 10 nmcli radio wifi on; sleep 3
    if wifi_is_up; then echo "round $1: Wi-Fi was left off; on again"; else echo "round $1: Wi-Fi is off and did not come back"; fi
}

# The kernel waits 5 s in every test round unless told otherwise.
DELAY=/sys/module/suspend/parameters/pm_test_delay
DELAYWAS=$(cat "$DELAY" 2>/dev/null)
# --wifi-off: does the firmware start better if the interface was closed? Open
# it between the rounds, so that each one starts from Wi-Fi in use.
wifi_close() { [ "$WIFIOFF" = 1 ] && ip link set "$WIFI" down; }
wifi_open() { [ "$WIFIOFF" = 1 ] && { ip link set "$WIFI" up 2>/dev/null; sleep 3; }; }
if [ "$WIFIOFF" = 1 ] && [ "$WIFI_WAS" = 0 ]; then echo 'Wi-Fi is not on: nothing to compare'; exit 1; fi

MEMWAS=$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$PWR/mem_sleep")
STOP=0 STOPPED=0 STALL=0
cleanup() {
    # Left on, pm_test would turn every later sleep into a practice round.
    echo none > "$PWR/pm_test"
    [ -n "$MEMWAS" ] && echo "$MEMWAS" > "$PWR/mem_sleep"
    [ -n "$PLAY" ] && kill "$PLAY" 2>/dev/null
    [ "$STALL" = 1 ] || { sink_fix; [ -z "$VOLWAS" ] || wp set-volume @DEFAULT_AUDIO_SINK@ "$VOLWAS"; }
    [ -n "$DELAYWAS" ] && echo "$DELAYWAS" > "$DELAY"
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
    SINKWAS=$(sink); VOLWAS=$(wp get-volume @DEFAULT_AUDIO_SINK@ | awk '{print $2}')
    # The slider is the amplifier's gain; they popped at 100 %.
    wp set-volume @DEFAULT_AUDIO_SINK@ 0.1
    echo 'the speakers are opened twice a round and may pop; volume at 10 % meanwhile'
    play || { unplay; echo 'the silent stream did not start; is something else playing?'; exit 1; }
    unplay
fi
[ -n "$DELAYWAS" ] && echo 1 > "$DELAY"
echo s2idle > "$PWR/mem_sleep"
echo 'Leave the laptop alone; the screen goes dark in every round.'

done_=0 refused=0 inrow=0 result=
for n in $(seq "$ROUNDS"); do
    [ "$STOP" = 0 ] || break
    if [ "$(cat $BAT/status 2>/dev/null)" = Discharging ] && [ "$(cat $BAT/capacity 2>/dev/null || echo 100)" -lt 20 ]; then
        echo 'battery below 20 %'; break
    fi
    [ "$SILENCE" = 1 ] && { play || echo "round $n: no silent stream"; }
    wifi_close
    before=$(streams); t0=$(date +%s)
    mark "round $n: suspending"
    echo platform > "$PWR/pm_test"
    if echo mem > "$PWR/state"; then rc=ok; inrow=0; else rc=refused; refused=$((refused + 1)); inrow=$((inrow + 1)); fi
    echo none > "$PWR/pm_test"
    mark "round $n: back"
    # Close the stream that was open in the suspend, then once more afresh.
    slow=
    if [ "$SILENCE" = 1 ]; then
        unplay || slow=1
        [ -n "$slow" ] || { sleep 0.3; play; unplay || slow=1; }
    fi
    # A missing answer is reported after 5 s; without a hint, a later round
    # or the wait at the end finds it.
    if [ -n "$slow" ]; then sleep 5; else sleep 0.5; fi
    done_=$n
    echo "$(date +%T) round $n $rc, $(cat $BAT/status 2>/dev/null); streams: ${before:-none}; close $CLOSE ms"
    [ "$n" = "$ROUNDS" ] && sleep 6
    if klog | grep -qE "$TIMEOUT"; then
        STALL=1; result="STALL in round $n"
        echo ">>> The audio DSP stopped answering in round $n. Do not use the laptop yet."
        mark "$result"; evidence "$t0"
        audio --no-block stop
        break
    fi
    wifi_open
    wifi_fix "$n"
    [ "$inrow" -lt 3 ] || { result="stopped: three rounds in a row refused"; klog | grep -E 'failed to (suspend|resume)' | tail -5; break; }
done
result=${result:-no stall in $done_ rounds}
# From -37 on a resume tries three times; count the rounds, and all failed starts.
result="$result; Wi-Fi first start failed in $(klog | grep 'failed to start mhi in resume' | grep -vc 'try [2-9]'), failed starts $(klog | grep -c 'no mission mode in resume'), full resets $(klog | grep -c 'failed to power up hif during resume')"
[ "$refused" -eq 0 ] || result="$result, $refused refused"
printf '%s  %-16s %s, battery %s, %s\n' "$(date '+%m-%d %H:%M')" "$MODE" "$(uname -r)" "$(cat $BAT/status 2>/dev/null)" "$result" | tee -a "$SUM"
echo "log: $OUT"
[ "$STALL" = 0 ] || echo '>>> Save your work if you can, then restart. If it is frozen, hold the power button: the log is on the disk.'
