#!/usr/bin/env bash
set -u

# Opens the speakers again and again, each time after the SoundWire bus has
# suspended, and counts bus clashes, parity errors and lost amplifiers.
# Plays silence, then one quiet tone at the end. See README.md.
#   sudo bash check-speaker-cycle.sh [tries, default 20]

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
[ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from the desktop user' >&2; exit 1; }
TRIES="${1:-20}"
MASTER=/sys/bus/platform/devices/6c80000.soundwire
[ -d "$MASTER" ] || { echo "no speaker SoundWire controller ($MASTER)" >&2; exit 1; }
OUT="/var/log/glymur/speaker-cycle-$(date +%Y%m%dT%H%M%S).txt"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p /var/log/glymur
chmod 755 "$TMP"
exec > >(tee "$OUT") 2>&1

asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" "$@"; }
count() { journalctl -k -b -o cat | grep -cE "$1"; }
attached() {
    local d n=0
    for d in /sys/bus/soundwire/devices/sdw:*:0217:0204:*; do
        [ "$(cat "$d/status" 2>/dev/null)" = Attached ] && n=$((n + 1))
    done
    echo "$n"
}
CLASH='6c80000.*clsh detected'
PARITY='wsa884x.*[Pp]arity error'
OTHER='write overflow|link failed to (dis)?connect|wsa884x.*error \(-61\)'

# Without the speakers the desktop plays to a dummy, and every try looks good.
sink=$(asuser wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.name = "\(.*\)"/\1/p')
case "$sink" in
    *Speaker*) ;;
    *) echo "result: not run: the desktop's output is ${sink:-unknown}, not the speakers"; exit 1 ;;
esac
# The slider is the amplifier's gain: at most 25 % while this opens the speakers.
vol=$(asuser wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print $2}')
if awk -v v="$vol" 'BEGIN {exit !(v > 0.25)}'; then
    trap 'asuser wpctl set-volume @DEFAULT_AUDIO_SINK@ "$vol"; rm -rf "$TMP"' EXIT
    asuser wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.25
fi
echo "output: $sink, $(asuser wpctl get-volume @DEFAULT_AUDIO_SINK@), before: $vol"

python3 - "$TMP" <<'P'
import math, struct, sys, wave
for name, secs, amp in (("silence", 0.5, 0), ("tone", 1.5, 3000)):
    with wave.open(f"{sys.argv[1]}/{name}.wav", "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
        w.writeframes(b"".join(struct.pack("<hh", *(2 * [int(amp * math.sin(2 * math.pi * 440 * i / 48000))]))
                               for i in range(int(48000 * secs))))
P

echo "kernel $(uname -r), $(tr -d '\0' </sys/firmware/devicetree/base/model 2>/dev/null)"
echo "since boot: clashes $(count "$CLASH"), parity errors $(count "$PARITY"), other $(count "$OTHER"); amplifiers attached $(attached)"
bad=0; nosleep=0
for i in $(seq 1 "$TRIES"); do
    # PipeWire closes an idle sink after about 5 s, then the bus suspends.
    slept=no
    for _ in $(seq 1 60); do
        [ "$(cat "$MASTER/power/runtime_status")" = suspended ] && { slept=yes; break; }
        sleep 0.25
    done
    [ "$slept" = yes ] || nosleep=$((nosleep + 1))
    c=$(count "$CLASH"); p=$(count "$PARITY"); o=$(count "$OTHER")
    asuser timeout 10 pw-play "$TMP/silence.wav"; rc=$?
    sleep 0.5
    c=$(($(count "$CLASH") - c)); p=$(($(count "$PARITY") - p)); o=$(($(count "$OTHER") - o)); a=$(attached)
    r=ok
    if [ "$c$p$o" != 000 ] || [ "$rc" -ne 0 ] || [ "$a" -ne 2 ]; then r=BAD; bad=$((bad + 1)); fi
    printf '%2d/%d %-3s suspended before=%s clash=%d parity=%d other=%d attached=%d play=%d\n' \
        "$i" "$TRIES" "$r" "$slept" "$c" "$p" "$o" "$a" "$rc"
done
echo "result: $bad of $TRIES tries bad; $nosleep started without a bus suspend (those do not test it)"
echo 'one quiet tone now:'
asuser timeout 10 pw-play "$TMP/tone.wav"
echo "log: $OUT"
