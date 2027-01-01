#!/usr/bin/env bash
set -u

# HP embedded controller (kernel -9 on). See README.md.
#   sudo bash check-ec.sh [--auto | --keys | --full]
# Without an option: what the script can judge by itself, then one press each
# of F5, F9 and F11. --auto leaves the keys out, --keys does only them.
# --full is the long report with questions, for a new driver or new firmware.

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
OUT="/var/log/glymur/ec-test-$(date +%Y%m%dT%H%M%S).txt"
mkdir -p /var/log/glymur
exec > >(tee "$OUT") 2>&1
MODE="${1:-quick}"; MODE=${MODE#--}
sect() { printf '\n==== %s\n' "$*"; }

sect system
uname -r
tr -d '\0' < /sys/firmware/devicetree/base/model 2>/dev/null; echo

# From -20 the driver logs every EC event at debug level.
DD=/sys/kernel/debug/dynamic_debug/control
START=$(date '+%Y-%m-%d %H:%M:%S')
if [ -w "$DD" ] && echo 'module hp_omnibook_5_ec +p' > "$DD" 2>/dev/null; then
    echo "EC event logging on"
else
    echo "EC event logging not available"
fi

sect "kernel log: EC bus and driver"
journalctl -k -b --no-pager |
    grep -iE 'a84000|i2c9|gpi|geni|hp-omnibook|hp_omnibook|embedded-controller|0-0076|-0076' | tail -60

sect "kernel warnings and errors, in full"
journalctl -k -b --no-pager -o short-monotonic |
    awk '/-+\[ cut here \]-+|WARNING:|BUG:|Oops|Unable to handle/ { n = 45 }
         n > 0 { print; n-- }' | tail -400

sect "EC device and driver"
BUS=
for a in /sys/bus/i2c/devices/i2c-*; do
    readlink -f "$a" | grep -q 'a84000' && BUS=${a##*i2c-}
done
echo "i2c bus for a84000: ${BUS:-none}"
EC=/sys/bus/i2c/devices/${BUS}-0076
if [ -n "$BUS" ] && [ -e "$EC" ]; then
    echo "client: $EC"
    echo "driver: $(basename "$(readlink -f "$EC/driver" 2>/dev/null)" 2>/dev/null)"
fi
lsmod | grep -E 'hp_omnibook_5_ec|i2c_qcom_geni|gpi' || true

sect "hwmon (5 samples, 2 s apart)"
HW=
for h in /sys/class/hwmon/hwmon*; do
    [ "$(cat "$h/name" 2>/dev/null)" = hp_omnibook_ec ] && HW=$h
done
if [ -n "$HW" ]; then
    for i in $([ "$MODE" = full ] && echo 1 2 3 4 5 || echo 1); do
        line="fan1 $(cat "$HW/fan1_input" 2>&1) rpm"
        for t in "$HW"/temp*_input; do
            line+=" | $(cat "${t%_input}_label" 2>/dev/null): $(cat "$t" 2>&1)"
        done
        echo "$line"
        sleep 2
    done
else
    echo "no hp_omnibook_ec hwmon device"
fi

if [ "$MODE" != full ]; then
    fail=0
    ok() { printf '%-34s %s\n' "$1" "$2"; case "$2" in PASS*) ;; *) fail=1 ;; esac; }
    E=/sys/bus/i2c/devices/${BUS:-x}-0076
    KL=/sys/class/leds/platform::kbd_backlight
    if [ "$MODE" != keys ]; then
        sect "checks"
        t=$(cat "$HW/temp1_input" 2>/dev/null || echo 0)
        [ "$t" -gt 5000 ] && [ "$t" -lt 110000 ] && [ -n "$(cat "$HW/fan1_input" 2>/dev/null)" ] &&
            ok "fan and temperatures" PASS || ok "fan and temperatures" "FAIL ($t)"
        # LED reads return their errors from v3 on
        for n in mute micmute; do
            L=/sys/class/leds/platform::$n
            [ -e "$L" ] || { ok "LED $n" "FAIL (missing)"; continue; }
            was=$(cat "$L/brightness"); trig=$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$L/trigger"); got=
            for v in 0 1 0; do echo $v > "$L/brightness"; sleep 0.3; got="$got$(cat "$L/brightness" 2>&1)"; done
            echo "$was" > "$L/brightness"; [ -n "$trig" ] && echo "$trig" > "$L/trigger"
            [ "$got" = 010 ] && ok "LED $n written and read back" PASS || ok "LED $n written and read back" "FAIL ($got)"
        done
        T=$E/kbd_backlight_timeout; was=$(cat "$T" 2>&1); got=
        for v in 30s always; do echo $v > "$T" 2>/dev/null; got="$got $(cat "$T" 2>&1)"; done
        echo "$was" > "$T" 2>/dev/null
        [ "$got" = " 30s always" ] && ok "backlight timeout" PASS || ok "backlight timeout" "FAIL ($was:$got)"
        echo nonsense > "$T" 2>/dev/null && ok "a wrong timeout is refused" FAIL || ok "a wrong timeout is refused" PASS
        a=$(cat "$KL/brightness" 2>&1); { echo 0 > "$KL/brightness"; } 2>/dev/null; b=$(cat "$KL/brightness" 2>&1)
        case "$a$b" in [012][012]) [ "$a" = "$b" ] && ok "backlight level readable, read-only" PASS || ok "backlight level" "FAIL ($a then $b)" ;; *) ok "backlight level" "FAIL ($a, $b)" ;; esac
    fi
    if [ "$MODE" != auto ]; then
        sect "keys"
        python3 - "$KL" <<'PY' || fail=1
import os, re, select, struct, sys, time
fds = {}
for block in open("/proc/bus/input/devices").read().split("\n\n"):
    name = re.search(r'N: Name="([^"]*)"', block); ev = re.search(r"H: Handlers=.*?(event\d+)", block)
    if name and ev and any(w in name[1] for w in ("Keyboard", "EC hotkeys")):
        fds[os.open("/dev/input/" + ev[1], os.O_RDONLY)] = name[1]
level = lambda: open(sys.argv[1] + "/brightness").read().strip()
seen = {"F5": level(), "F9": False, "F11": False}; first = seen["F5"]; ec = set()
print("Press F5, F9 and F11 once each (30 s).", flush=True)
fmt = "llHHi"; size = struct.calcsize(fmt); end = time.time() + 30; f5 = False
while time.time() < end and not (f5 and seen["F9"] and seen["F11"]):
    for fd in select.select(list(fds), [], [], 0.3)[0]:
        data = os.read(fd, size * 16)
        for i in range(0, len(data) - size + 1, size):
            _, _, typ, code, val = struct.unpack(fmt, data[i:i + size])
            if typ != 1 or val != 1: continue
            if "EC hotkeys" in fds[fd]:
                ec.add(code)
                if code == 248: seen["F9"] = True
            elif code == 187: seen["F11"] = True
    f5 = f5 or level() != first
bad = False
for key, good, what in (("F5", f5, "backlight level changes"), ("F9", seen["F9"], "KEY_MICMUTE from the EC"),
                        ("F11", seen["F11"], "F17 from the keyboard")):
    print(f"{key + ': ' + what:<34} {'PASS' if good else 'FAIL (or not pressed)'}"); bad |= not good
if ec - {248}: print("unexpected EC keys:", sorted(ec - {248})); bad = True
sys.exit(bad)
PY
    fi
    journalctl -k -b --no-pager | grep -E 'unknown EC event|cannot (read|clear) EC|cannot tell the EC' | tail -5 |
        grep . && ok "EC messages in the log" "FAIL (above)" || ok "EC messages in the log" "PASS (none)"
    echo
    [ "$fail" = 0 ] && echo "RESULT: EC $MODE PASS" || echo "RESULT: EC $MODE FAIL (above)"
    echo "saved to $OUT"
    exit "$fail"
fi

ask() { local a; while read -r -t 0.05 -n 4096 _ </dev/tty 2>/dev/null; do :; done; read -r -p "$1 " a </dev/tty; a=$(printf '%s' "$a" | sed -E 's/\x1b\[[0-9;]*[~A-Za-z]//g; s/\[[0-9]+~//g'); echo "answer: $a"; }

# The EC runs the keyboard backlight (F5); the driver sets only its timeout.
sect "keyboard backlight timeout"
T=
[ -n "$BUS" ] && T=/sys/bus/i2c/devices/${BUS}-0076/kbd_backlight_timeout
if [ -n "$T" ] && [ -e "$T" ]; then
    old=$(cat "$T")
    echo "timeout now: $old (Windows: 30 sec, 3 min, Always)"
    for v in 30s always; do
        echo "$v" > "$T"
        echo "set $v, reads back $(cat "$T")"
        echo "Turn the backlight on with F5, then keep off the keyboard and touchpad for 45 s."
        sleep 50
        ask "After 45 s untouched with '$v': is the backlight on or off?"
    done
    echo "$old" > "$T"
    echo "restored: $(cat "$T")"
else
    echo "no kbd_backlight_timeout attribute"
fi

# Read-only: only F5 changes the level, inside the EC. From -20 (the
# upstream v2 driver) it is the platform::kbd_backlight LED, with
# brightness_hw_changed notified on the EC's backlight events; before, a
# kbd_backlight_level attribute.
sect "keyboard backlight level"
KL=/sys/class/leds/platform::kbd_backlight
L=
if [ -d "$KL" ]; then
    L=$KL/brightness
    echo "LED: $KL, max_brightness $(cat "$KL/max_brightness")"
elif [ -n "$BUS" ] && [ -e "/sys/bus/i2c/devices/${BUS}-0076/kbd_backlight_level" ]; then
    L=/sys/bus/i2c/devices/${BUS}-0076/kbd_backlight_level
fi
if [ -n "$L" ]; then
    echo "level now: $(cat "$L")"
    for i in 1 2 3; do
        ask "Press F5 once (press $i of 3), then Enter. Is the backlight off, dim or bright? Did GNOME show a keyboard-brightness OSD?"
        echo "level reads: $(cat "$L")"
        [ -e "$KL/brightness_hw_changed" ] && echo "brightness_hw_changed: $(cat "$KL/brightness_hw_changed" 2>&1)"
    done
    echo "UPower keyboard backlight: $(busctl --system call org.freedesktop.UPower /org/freedesktop/UPower/KbdBacklight org.freedesktop.UPower.KbdBacklight GetBrightness 2>&1) of $(busctl --system call org.freedesktop.UPower /org/freedesktop/UPower/KbdBacklight org.freedesktop.UPower.KbdBacklight GetMaxBrightness 2>&1)"
    if [ -d "$KL" ]; then
        before=$(cat "$L")
        echo 0 > "$L" 2>&1
        echo "after writing 0 (must be ignored): $(cat "$L") (was $before)"
        journalctl -k --no-pager --since '-10 s' | grep -i "brightness failed" || echo "no LED core error"
    fi
else
    echo "no keyboard backlight level (LED or attribute)"
fi

# In action-keys mode F7 sends VOLUMEDOWN (114), with the Fn lock F7 (65).
f7() {
    python3 - <<'PY'
import os, re, select, struct, time
fds = []
for block in open("/proc/bus/input/devices").read().split(chr(10) * 2):
    name = re.search(r'N: Name="([^"]*)"', block)
    ev = re.search(r"H: Handlers=.*?(event\d+)", block)
    if name and ev and "Keyboard" in name.group(1):
        fds.append(os.open("/dev/input/" + ev.group(1), os.O_RDONLY))
print("Press F7 (without Fn) within 10 s.", flush=True)
fmt = "llHHi"; size = struct.calcsize(fmt); end = time.time() + 10; keys = []
while time.time() < end and not keys:
    for fd in select.select(fds, [], [], 1.0)[0]:
        data = os.read(fd, size * 16)
        for i in range(0, len(data) - size + 1, size):
            _, _, typ, code, val = struct.unpack(fmt, data[i:i + size])
            if typ == 1 and val == 1:
                keys.append(code)
names = {114: "VOLUMEDOWN (action keys)", 65: "F7 (Fn lock)"}
print("F7 sent:", ", ".join(f"{k} {names.get(k, '')}" for k in keys) or "nothing")
PY
}
# Wait for a sysfs notification on $1 (poll POLLPRI), up to $2 seconds.
waitnotify() {
    python3 - "$1" "$2" <<'PY'
import select, sys, time
f = open(sys.argv[1]); f.read()
p = select.poll(); p.register(f, select.POLLPRI | select.POLLERR)
t = time.time(); r = p.poll(int(sys.argv[2]) * 1000)
print(f"notified after {time.time() - t:.1f} s" if r else f"no notification in {sys.argv[2]} s")
PY
}
# Read only, from -20's corrected v2 (2026-11-10): 1 = function keys first.
# Writing the mode is not done: on -20 a write put the EC's reported state
# out of step with the keys (notes/docs/runbook-results-20-2026-11-10.md).
sect "function-key lock"
FL=
[ -n "$BUS" ] && FL=/sys/bus/i2c/devices/${BUS}-0076/fn_lock
if [ -n "$FL" ] && [ -e "$FL" ]; then
    ls -l "$FL"
    for n in 1 2; do
        echo "fn_lock reads: $(cat "$FL") (1 = F-keys first, 0 = media keys first)"
        f7
        echo "Now press Left Shift+Fn once ($n of 2)."
        waitnotify "$FL" 20
    done
    echo "fn_lock reads: $(cat "$FL") (back where it started)"
    f7
else
    echo "no fn_lock attribute"
fi

# Holding the backlight key changes the timeout and notifies it (-33).
sect "keyboard backlight timeout from the keyboard"
if [ -n "$T" ] && [ -e "$T" ]; then
    echo "timeout now: $(cat "$T")"
    echo "Hold the backlight key (F5) for 3 s, then let go (waiting 20 s for a notification)."
    waitnotify "$T" 20
    echo "timeout reads: $(cat "$T")"
    ask "Did the backlight or its timeout change when you held F5? Anything on screen?"
    journalctl -k --no-pager --since "-2 min" | grep -E 'EC event' | tail -10 || true
fi

# EC LED 8 is taken as F6 (speaker mute) and 9 as F9 (mic mute). Start
# from a known state: the EC may already have an LED on.
sect "mute LEDs"
declare -A was trig
for n in mute micmute; do
    L=/sys/class/leds/platform::$n
    [ -e "$L" ] || { echo "no platform::$n LED"; continue; }
    was[$n]=$(cat $L/brightness)
    trig[$n]=$(sed -n 's/.*\[\(.*\)\].*/\1/p' $L/trigger)
    echo "platform::$n reads ${was[$n]}, trigger ${trig[$n]:-none}"
done
if [ ${#was[@]} -eq 2 ]; then
    ask "In the last Windows session, were the speakers or the microphone muted (speaker, mic, both, none, unsure)? Was this boot a restart from Windows, or from power off?"
    ask "Before any change, which key LEDs are lit: F6, F9, both or none?"
    for n in mute micmute; do echo 0 > /sys/class/leds/platform::$n/brightness; done
    sleep 0.5
    echo "both off, read back: mute $(cat /sys/class/leds/platform::mute/brightness), micmute $(cat /sys/class/leds/platform::micmute/brightness)"
    ask "Both set off. Which are lit now: F6, F9, both or none?"
    for n in mute micmute; do
        L=/sys/class/leds/platform::$n
        echo 1 > $L/brightness
        sleep 0.5
        echo "platform::$n on, read back: mute $(cat /sys/class/leds/platform::mute/brightness), micmute $(cat /sys/class/leds/platform::micmute/brightness)"
        ask "Only platform::$n set on. Which are lit now: F6, F9, both or none?"
        echo 0 > $L/brightness
    done
    for n in mute micmute; do echo "${was[$n]}" > /sys/class/leds/platform::$n/brightness; done
    # Writing brightness detaches the audio LED triggers; put them back.
    for n in mute micmute; do [ -n "${trig[$n]}" ] && echo "${trig[$n]}" > /sys/class/leds/platform::$n/trigger; done
    sleep 0.5
    echo "restored: mute $(cat /sys/class/leds/platform::mute/brightness), micmute $(cat /sys/class/leds/platform::micmute/brightness); triggers $(cat /sys/class/leds/platform::mute/trigger | sed -n 's/.*\[\(.*\)\].*/\1/p'), $(cat /sys/class/leds/platform::micmute/trigger | sed -n 's/.*\[\(.*\)\].*/\1/p')"
fi

# F9 sends a HID Mute as well as its EC event; the timestamps show the order.
sect "EC event line before the capture"
grep -E 'hp-omnibook-5-ec' /proc/interrupts || echo "no hp-omnibook-5-ec interrupt"
D=/sys/kernel/debug
grep -E 'gpio66[^0-9]|pin 66 ' "$D"/gpio "$D"/pinctrl/*/pinconf-pins 2>/dev/null
sect "hotkeys (30 s capture)"
# The event bytes the driver reads from EC register 0x00 (0x05 before -17).
TR=/sys/kernel/tracing
EV=$TR/events/smbus/smbus_reply
if [ -n "$BUS" ] && [ -d "$EV" ]; then
    echo 0 > $TR/tracing_on; : > $TR/trace
    echo "adapter_nr == $BUS && command == 0" > $EV/filter
    echo 1 > $EV/enable; echo 1 > $TR/tracing_on
fi
echo "Press, slowly and in order: F6, F9, F11, F5, then Left Shift+Fn twice (Fn lock)."
python3 - <<'PY'
import os, re, select, struct, time
want = ("Keyboard", "Consumer Control", "EC hotkeys", "gpio-keys")
fds = {}
for block in open("/proc/bus/input/devices").read().split(chr(10) * 2):
    name = re.search(r'N: Name="([^"]*)"', block)
    ev = re.search(r"H: Handlers=.*?(event\d+)", block)
    if name and ev and any(w in name.group(1) for w in want):
        try:
            fds[os.open("/dev/input/" + ev.group(1), os.O_RDONLY)] = name.group(1)
        except OSError as e:
            print("cannot open", ev.group(1), e)
print("devices:", sorted(set(fds.values())), flush=True)
fmt = "llHHi"; size = struct.calcsize(fmt)
end = time.time() + 30
while time.time() < end:
    for fd in select.select(list(fds), [], [], 1.0)[0]:
        data = os.read(fd, size * 16)
        for i in range(0, len(data) - size + 1, size):
            sec, usec, typ, code, val = struct.unpack(fmt, data[i:i + size])
            if typ in (1, 4):
                print(f"{sec}.{usec:06d} {fds[fd]}: {'KEY' if typ == 1 else 'MSC'} code={code} value={val}", flush=True)
print("capture done", flush=True)
PY
journalctl -k -b --no-pager | grep -i 'hp-omnibook-5-ec' | tail -20
echo "interrupts after: $(grep -E 'hp-omnibook-5-ec' /proc/interrupts || echo none)"
if [ -d "${EV:-/nonexistent}" ]; then
    echo 0 > $TR/tracing_on; echo 0 > $EV/enable; echo 0 > $EV/filter
    echo "EC event bytes read during the capture (count, byte):"
    grep smbus_reply $TR/trace | grep -o '\[[0-9a-f-]*\]$' | sort | uniq -c
    echo "first and last reads, with times:"
    grep smbus_reply $TR/trace | sed -n '1,5p;$p'
    : > $TR/trace
fi
sect "EC events logged by the driver since the start"
journalctl -k --no-pager --since "$START" | grep -E 'EC event' || echo "none"
# Event logging stays on until reboot, so later watches still see events.
echo "EC event logging stays on until the next boot"

# Read only. Its vendor collection (usage page 0xff85, usage 0x68 on
# Windows) is a candidate for a backlight level control.
sect "keyboard HID report descriptor"
for h in /sys/bus/hid/devices/*:0416:C300.*; do
    [ -e "$h/report_descriptor" ] || continue
    echo "$h"
    od -An -tx1 -v "$h/report_descriptor"
done

# Only when the driver did not bind: HP's own read commands, by hand.
sect "manual mailbox probe (only without the driver)"
if [ -n "$HW" ]; then
    echo "skipped: the driver is bound"
elif [ -z "$BUS" ]; then
    echo "skipped: no i2c bus for a84000"
elif ! command -v i2ctransfer >/dev/null; then
    echo "skipped: i2ctransfer missing (apt install i2c-tools)"
else
    status() { i2ctransfer -y "$BUS" w1@0x76 0xef r1@0x76; }
    wait_for() {
        for _ in $(seq 20); do
            s=$(status 2>&1) || { echo "status read failed: $s"; return 1; }
            [ "$s" = "$1" ] && return 0
            sleep 0.005
        done
        echo "status stayed $s, wanted $1"; return 1
    }
    mailbox() {
        echo "-- command $1 $2"
        wait_for 0x00 || return
        i2ctransfer -y "$BUS" w3@0x76 0xed "$1" "$2" || return
        wait_for 0xe0 || return
        i2ctransfer -y "$BUS" w1@0x76 0xee r32@0x76
    }
    echo "status: $(status 2>&1)"
    mailbox 0xbc 0x03
    for s in 0x00 0x07 0x04 0x0a; do mailbox 0x26 "$s"; done
    mailbox 0x05 0xff
    mailbox 0x06 0xff
    echo "-- who am I (0x43): $(i2ctransfer -y "$BUS" w1@0x76 0x43 r1@0x76 2>&1)"
    echo "-- capabilities (0x44): $(i2ctransfer -y "$BUS" w1@0x76 0x44 r6@0x76 2>&1)"
fi

echo
echo "saved to $OUT"
