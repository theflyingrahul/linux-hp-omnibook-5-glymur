#!/usr/bin/env bash
set -u

# What kernels -35 and -36 changed, with one command on every boot:
#   sudo bash test-36.sh [--keep-ram]   do what is left for this device tree
#   sudo bash test-36.sh --status       what is done and what is left
#   sudo bash test-36.sh --again STEP [--keep-ram]
# Daily tree: panel (its controller may now suspend while the screen is blank),
# monitor (the interrupt storm after unplugging), ramlog (does the kernel log
# in RAM outlive a restart).
# Test tree: speakers (with the amplifiers' feedback running), jack (headset
# plug detection), suspend (lid trigger, Wi-Fi), video (the encoder), hwkey
# (reads the key manager's status; HUNG the laptop on -36, do not repeat).
# Pin-test tree: pins (does the short list of reserved GPIOs boot).
# --keep-ram is passed on to check-suspend.sh; see there what it gives up.
# docs/linux-runbook-36-2026-12-25.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=7.4.0-glymur-36
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-36
LOG=/var/log/glymur
SUM=$LOG/test-36-summary.txt
STEPS="panel monitor ramlog speakers jack suspend video hwkey pins"
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
KEEP=
done_() { [ -e "$S/$1.done" ]; }
finish() { echo "${2:-no result}" > "$S/$1.done"; rm -f -- "${S:?}/$1.started"; printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" | tee -a "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-36 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started"
        [ "${3:-}" = --keep-ram ] && KEEP=--keep-ram ;;
    --keep-ram) KEEP=--keep-ram ;;
    '') ;;
    *) echo 'usage: test-36.sh [--keep-ram | --status | --again STEP [--keep-ram]]'; exit 1 ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first"; exit 1; }
case "$(tr -d '\0' < /sys/firmware/devicetree/base/model)" in
    *'(test)') TREE=test ;;
    *'(pin test)') TREE=pins ;;
    *) TREE=daily ;;
esac

# As in check-suspend.sh: withdraw the firmware's request to clear the RAM.
keepram() {
    local m=/sys/firmware/efi/efivars/MemoryOverwriteRequestControl-e20939be-32d4-41be-a150-897f85d49829
    [ -e "$m" ] || { echo 'the firmware has no request to clear the RAM'; return; }
    chattr -i "$m" 2>/dev/null
    { head -c 4 "$m"; printf '\0'; } > /run/glymur-mor && cat /run/glymur-mor > "$m"
    rm -f /run/glymur-mor
    echo "request to clear the RAM: $(od -An -tu1 "$m" | awk '{print $5}') (0: kept until the next boot)"
}
ramlogs() { find /var/lib/systemd/pstore /sys/fs/pstore -type f -name '*ramoops*' 2>/dev/null; }
backend=$(cat /sys/module/pstore/parameters/backend 2>/dev/null)
echo "kernel $KREL, $TREE device tree; kernel log in RAM: ${backend:-none}"
[ "$backend" = ramoops ] || journalctl -k -b --no-pager -o cat | grep -iE 'ramoops|ram_core|failed to reserve'

# A step started in an earlier boot and never finished: it hung.
for f in "$S"/*.started; do
    [ -e "$f" ] || continue
    s=$(basename "$f" .started)
    [ "$(cat "$f")" = "$BOOT" ] && continue
    old=$(tr -d '-' < "$f")
    # A clean shutdown is no hang: the step was interrupted and runs again.
    if journalctl -b "$old" -t systemd-shutdown -q -o cat --no-pager 2>/dev/null | grep -q .; then
        echo "$s was interrupted, not hung (boot ${old:0:8} shut down cleanly)"
        rm -f -- "${f:?}"; continue
    fi
    journalctl -k -b "$old" --no-pager > "$LOG/test-36-hang-$s.txt" 2>/dev/null
    finish "$s" 'HUNG: the laptop was restarted during it'
    echo hang > "$S/reset"
done

power() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" busctl --user set-property org.gnome.Mutter.DisplayConfig /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig PowerSaveMode i "$1"; }
pm() { cat /sys/bus/platform/devices/"$1".displayport-controller/power/"$2" 2>/dev/null; }
irqs() { awk '/dp_display_isr/ {for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/ && i < 15) n += $i} END {print n + 0}' /proc/interrupts; }

panel() {
    local n bad= st
    echo 'The screen goes dark three times, 5 s each.'; sleep 2
    for n in 1 2 3; do
        power 3 || { power 0; echo 'RESULT: not run (GNOME did not answer)'; return; }
        sleep 5; st=$(pm af6c000 runtime_status); power 0; sleep 4
        grep -qE 'bpp *= *24' /sys/kernel/debug/dri/*/eDP-1/dp_debug 2>/dev/null || bad="$bad blank $n: not 24 bpp;"
        echo "blank $n: controller ${st:-unknown} while dark, $(pm af6c000 runtime_status) after"
    done
    journalctl -k -b --no-pager -o cat | grep -E 'eDP|vblank timeout|frame done timeout|link training' | grep -iE 'fail|timeout|error' | tail -5 | grep . && bad="$bad errors above;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
monitor() {
    local c a b bad= n on=
    echo 'Plug in the USB-C hub with the monitor and wait for its picture.'
    read -r -p 'Enter when you see it, or s and Enter to skip. ' n
    [ "$n" = s ] && { echo 'RESULT: skipped'; return; }
    for c in af54000 af5c000; do
        [ "$(pm $c runtime_status)" = active ] && on="$on $c" && echo "$c: usage $(pm $c runtime_usage)"
    done
    [ -n "$on" ] || { echo 'RESULT: FAIL: no active DisplayPort controller'; return; }
    for n in 1 2 3 4 5; do for c in /sys/class/drm/card*-DP-*/status; do echo detect > "$c"; done; sleep 1; done
    for c in $on; do echo "$c after 5 more checks: usage $(pm "$c" runtime_usage)"; done
    read -r -p 'Now unplug the hub, wait for the desktop to settle, Enter. ' _
    sleep 5; a=$(irqs); sleep 5; b=$(irqs)
    for c in $on; do
        echo "$c: $(pm "$c" runtime_status), usage $(pm "$c" runtime_usage)"
        [ "$(pm "$c" runtime_status)" = suspended ] || bad="$bad $c still on;"
    done
    echo "DisplayPort interrupts in 5 s: $((b - a))"
    [ $((b - a)) -lt 1500 ] || bad="$bad interrupt storm, restart now;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" "$@"; }
klog() { journalctl -k -b --no-pager -o cat; }
speakers() {
    local bad= n o dai
    dai=$(grep -c '^VI$' /sys/kernel/debug/asoc/dais 2>/dev/null)
    echo "amplifier feedback inputs: ${dai:-0} (2 expected)"; [ "${dai:-0}" -ge 2 ] || bad="$bad no feedback inputs;"
    for n in /sys/class/thermal/thermal_zone*; do
        case "$(cat "$n/type")" in wsa-*) echo "$(cat "$n/type"): $(cat "$n/temp" 2>&1)" ;; esac
    done
    n=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
    for o in SpkrLeft SpkrRight; do
        amixer -D "hw:${n:-0}" cget "name=$o PA Volume" 2>/dev/null | grep -q 'max=6' || bad="$bad $o volume cap missing;"
    done
    case "$bad" in *cap*) echo "RESULT: FAIL:$bad nothing was played"; return ;; esac
    bash "$HERE/check-speaker-cycle.sh" 10 | tee "$S/cycle.txt"
    grep -q '^result: 0 of 10' "$S/cycle.txt" || bad="$bad bad tries;"
    klog | grep -iE 'CMD timeout|6c80000.*(clsh|overflow|fail)|wsa.*(fail|error)|audioreach.*(fail|error)|ASoC.*error' | sort | uniq -c | tail -8 | grep . && bad="$bad errors above;"
    read -r -p 'Did you hear the short tone at the end, clean, on both sides? y/n ' n
    echo; [ "$n" = y ] || bad="$bad tone not right;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
}
jackval() { amixer -D "hw:$1" contents 2>/dev/null | awk -v k="$2" 'index($0, "name=") {on = index($0, k)} on && /: values=/ {sub(/.*values=/, ""); print; exit}'; }
jack() {
    local n bad= c a b was st
    c=$(awk '/OmniBook/ {print $1; exit}' /proc/asound/cards)
    [ -n "$c" ] || { echo 'RESULT: FAIL: no sound card'; return; }
    read -r -p 'Unplug any headset, then Enter (s and Enter to skip). ' n
    [ "$n" = s ] && { echo 'RESULT: skipped'; return; }
    was=$(klog | grep -c 'MAX_RETRY on alert read'); sleep 1
    echo "unplugged: detected mode $(jackval "$c" 'GE 35 Detected Mode'), headphone jack $(jackval "$c" 'Headphone Jack')"
    for n in 1 2 3; do
        for st in in out; do
            read -r -p "Round $n of 3: plug the headset $st, then Enter. " _
            sleep 2; a=$(jackval "$c" 'GE 35 Detected Mode'); b=$(jackval "$c" 'Headphone Jack')
            echo "$st: detected mode ${a:-?}, headphone jack ${b:-?}"
            case "$st$b" in inon|outoff) ;; *) bad="$bad round $n $st: jack ${b:-?};" ;; esac
        done
    done
    b=$(($(klog | grep -c 'MAX_RETRY on alert read') - was)); echo "alert read retries: $b"
    [ "$b" -eq 0 ] || bad="$bad $b alert retries;"
    echo "RESULT: ${bad:+FAIL:}${bad:-PASS}"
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
encoder() {
    bash "$HERE/check-video.sh" --late-core | tee "$S/video.txt"
    if grep -qE 'encoded frames that decode: [1-9]' "$S/video.txt"; then echo "RESULT: encoder: $(grep -hE '^encoded frames|^PSNR' "$S/video.txt" | tr '\n' ' ')"
    else echo "RESULT: FAIL: no encoded frames ($(grep -h '^RESULT' "$S/video.txt" | tail -1 | sed 's/^RESULT: //'))"; fi
}
run() { local s=$1; shift; start "$s"; "$@" 2>&1 | tee "$LOG/test-36-$s.txt"; finish "$s" "$(grep -h '^RESULT' "$LOG/test-36-$s.txt" | tail -1 | sed 's/^RESULT: //')"; }

if ! done_ ramlog && [ -s "$S/reset" ]; then
    title 'the kernel log of the last boot, from RAM'
    how=$(cat "$S/reset")
    n=$(ramlogs | wc -l); ramlogs
    [ "$n" -gt 0 ] && finish ramlog "found $n files after: $how" || finish ramlog "nothing left after: $how"
    rm -f -- "${S:?}/reset"
fi
if [ "$TREE" = daily ]; then
    done_ panel || { title 'the panel after a blank'; run panel panel; }
    done_ monitor || { title 'unplugging a monitor'; run monitor monitor; }
elif [ "$TREE" = test ]; then
    done_ speakers || { title 'the speakers, with feedback'; run speakers speakers; }
    done_ jack || { title 'the headset jack'; run jack jack; }
    if ! done_ suspend; then
        title 'suspend (save your work; no monitor, no phone on USB-C)'
        read -r -p 'Enter to start, or Ctrl+C and run this again later. ' _
        run suspend bash "$HERE/check-suspend.sh" $KEEP
        klog | grep -E 'no event from the boot loader|Late event for SBL|boot status: pbl|(pbl|sbl) log at|no mission mode|failed to start mhi' | tee "$LOG/test-36-wifi.txt"
    fi
    done_ video || { title 'the video encoder'; run video encoder; }
    if ! done_ hwkey; then
        title 'the key manager, read-only (this HUNG the laptop on -36: skip it)'
        read -r -p 'Enter to start, or Ctrl+C and run this again later. ' _
        run hwkey bash "$HERE/check-hwkey.sh" status
    fi
else
    done_ pins || { title 'the short list of reserved pins'; run pins pins; }
fi

title 'so far'; status
if [ "$TREE" = daily ] && ! done_ ramlog; then
    echo; echo 'Left on this tree: does the kernel log in RAM outlive a restart?'
    echo 'Restart, choose "Ubuntu on SSD" again and run this once more.'
    read -r -p 'Enter to restart now, Ctrl+C for later. ' _
    [ -n "$KEEP" ] && keepram
    echo restart > "$S/reset"; sync; systemctl reboot; exit 0
fi
left() { local s; for s in $1; do done_ "$s" || return 0; done; return 1; }
echo
if left 'panel monitor ramlog'; then echo 'Next: "Ubuntu on SSD", then this command.'
elif left 'speakers jack suspend video hwkey'; then echo 'Next: "Ubuntu on SSD: test device tree", then this command.'
elif left pins; then echo 'Next: "Ubuntu on SSD: pin test", then this command. If it does not start, go back to "Ubuntu on SSD".'
else echo "All done. Results: $SUM and the logs in $LOG."; fi
