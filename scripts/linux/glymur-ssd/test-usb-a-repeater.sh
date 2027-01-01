#!/usr/bin/env bash
# The USB-A port with its repeater in the device tree. 3 minutes, in "Ubuntu on SSD".
#   sudo bash ~/test-usb-a-repeater.sh    needs the mouse with the USB receiver
# notes/docs/usb-a-repeater-test-2026-12-29.md
set -u
[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }

A=0x6f                     # the USB-A port's repeater in HP's BIOS
HP="01:02 03:80 04:10 05:20 06:40 07:01 0b:80 0f:00" # what HP's BIOS writes to it
U=/sys/bus/platform/devices/a000000.usb
mkdir -p /var/log/glymur; L=/var/log/glymur/usb-a-repeater-$(date +%Y%m%dT%H%M%S).txt
since=$(date '+%F %T')
say() { echo "$*" | tee -a "$L"; }
stop() { say "RESULT: STOPPED: $*"; exit 1; }
finish() {
    { echo '== kernel'; journalctl -k -b --no-pager -o short-precise --since "$since" | sed -E 's/(SerialNumber: ).*/\1<serial>/'; } >> "$L"
    chmod 644 "$L"; echo "Log: $L"
}
regs() { # address: "reg:value ..." for 00 to 16 (14 revision, 15 and 16 device ID)
    local r v
    for r in $(seq 0 22); do
        r=$(printf '%02x' "$r")
        v=$(i2cget -f -y "$bus" "$1" "0x$r" 2>/dev/null) || { echo "$r:--"; continue; }
        echo "$r:${v#0x}"
    done | xargs
}
val() { tr ' ' '\n' <<< "$2" | sed -n "s/^$1://p"; } # register, dump
same() { local p; for p in $HP; do [ "$(val "${p%:*}" "$1")" = "${p#*:}" ] || return 1; done; }
tune() { local p; for p in $HP; do i2cset -f -y "$bus" $A "0x${p%:*}" "0x${p#*:}" || return 1; done; }
receiver() { # the device with an input device in the USB-A port
    local d p
    for d in /sys/bus/usb/devices/*-*; do
        case "${d##*/}" in *:*) continue ;; esac
        p=$(readlink -f "$d"); case "$p" in */a000000.usb/*) ;; *) continue ;; esac
        find "$p" -path '*/input/input*/event*' -name 'event*' 2>/dev/null | grep -q . && { echo "$p"; return; }
    done
}
errors() { # since the last unplug
    journalctl -k -b --no-pager -o cat --since "$1" | awk '/usb [0-9]+-1: USB disconnect/ { n = 0 }
        /usb [0-9]+-1.*(error -|not accepting|reset full-speed|unable to)|usbhid.*error -/ { n++ } END { print n + 0 }'
}
plug() { # name; 0 if the receiver came up without an error and the mouse sent something
    local t r= n e
    t=$(date '+%F %T')
    read -r -p "$1: receiver out, wait 3 seconds, back into the USB-A port. [Enter] when it is in " _
    sleep 3
    for _ in $(seq 8); do r=$(receiver); [ -n "$r" ] && break; sleep 1; done
    if [ -n "$r" ]; then
        echo '>>> Move the mouse in circles for 8 seconds, now'
        n=$(for e in $(find "$r" -path '*/input/input*/event*' -name 'event*' -printf '%f\n' | sort -u); do
            timeout 8 cat "/dev/input/$e" 2>/dev/null | wc -c &
        done | awk '{ n += $1 } END { print n + 0 }')
    else n=0; fi
    e=$(errors "$t")
    say "$1: receiver $([ -n "$r" ] && echo "at $(cat "$r/speed" 2>/dev/null)M" || echo missing), mouse sent $n bytes, $e USB errors"
    [ "$n" -gt 0 ] && [ "$e" -eq 0 ]
}
round() { local n; good=0; for n in 1 2 3; do plug "$1 $n of 3" && good=$((good + 1)); done; say "$1: $good of 3 good"; }

# 1. The chip and its reset pin, read only
grep -qs 'nxp,ptn3222' /proc/device-tree/soc@0/geniqup@bc0000/i2c@b94000/redriver@6f/compatible || stop 'this start has no repeater in its device tree; install the newest tree and use "Ubuntu on SSD"'
command -v i2cget >/dev/null || stop 'i2c-tools is missing'
[ -e "$U/driver" ] || stop 'the USB-A controller did not start'
bus=$(ls -d /sys/bus/platform/devices/b94000.i2c/i2c-* 2>/dev/null | sed 's/.*i2c-//' | head -1)
[ -n "$bus" ] || stop 'no I2C bus at b94000'
mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug
trap finish EXIT
say "$(uname -r), up $(cut -d. -f1 /proc/uptime) s, driver $(basename "$(readlink "/sys/bus/i2c/devices/$bus-006f/driver")")"
now=$(regs $A); say "chip $A: $now"
say "revision $(val 14 "$now"), device ID $(val 16 "$now")$(val 15 "$now")"
say "reset pin: $(awk '/f100000.pinctrl/ { t = 1; next } /^gpiochip/ { t = 0 } t && $1 == "gpio8"' /sys/kernel/debug/gpio | xargs)"
say "rail: $(awk '$1 == "vreg_l7b_e0_3p07" { print $2 " users"; exit }' /sys/kernel/debug/regulator/regulator_summary)"

# 2. The mouse, with the chip's own settings, then with HP's if that is not enough
round "own settings"; own=$good; hp=
if [ "$own" -lt 3 ]; then
    if tune && same "$(regs $A)"; then round "HP's settings"; hp=$good; else say "HP's settings could not be written"; fi
fi

# 3. The fast side still works?
read -r -p 'Receiver out, the boot stick into the USB-A port. [Enter] when it is in ' _
sleep 5; fast=
for d in "$U"/xhci-hcd.*/usb*/*-1; do [ -r "$d/speed" ] && fast=$(cat "$d/speed"); done
say "stick: ${fast:-missing} Mb/s"

if [ "$own" = 3 ]; then v='PASS: works with the repeater described'
elif [ "$hp" = 3 ]; then v="PASS with HP's settings: the driver has to write them"
else v="FAIL: $own of 3, with HP's settings ${hp:-not tried}"; fi
say "RESULT: $v; stick at ${fast:-0}"
