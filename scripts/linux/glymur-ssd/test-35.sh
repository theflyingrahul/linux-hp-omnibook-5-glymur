#!/usr/bin/env bash
set -u

# What kernel -35 changed, with one command on every boot of the daily tree:
#   sudo bash test-35.sh [--keep-ram]   do what is left
#   sudo bash test-35.sh --status       what is done and what is left
#   sudo bash test-35.sh --again STEP
# Steps: panel (its controller may now suspend while the screen is blank),
# monitor (the interrupt storm after unplugging), suspend (Wi-Fi's retry), and
# ramlog, which looks for the kernel log a reset should leave in RAM.
# --keep-ram is passed on to check-suspend.sh; see there what it gives up.
# docs/linux-runbook-35-2026-12-25.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=7.4.0-glymur-35
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-35
LOG=/var/log/glymur
SUM=$LOG/test-35-summary.txt
STEPS="panel monitor suspend ramlog"
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
KEEP=
done_() { [ -e "$S/$1.done" ]; }
finish() { echo "${2:-no result}" > "$S/$1.done"; rm -f -- "${S:?}/$1.started"; printf '%s  %-8s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" | tee -a "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-35 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() { local s; for s in $STEPS; do printf '  %-8s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done; }
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/$2.done" "${S:?}/$2.started" ;;
    --keep-ram) KEEP=--keep-ram ;;
    '') ;;
    *) echo 'usage: test-35.sh [--keep-ram | --status | --again STEP]'; exit 1 ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first"; exit 1; }
case "$(tr -d '\0' < /sys/firmware/devicetree/base/model)" in
    *'(test)') echo 'boot the daily device tree'; exit 1 ;;
esac

ramlogs() { find /var/lib/systemd/pstore /sys/fs/pstore -type f -name '*ramoops*' 2>/dev/null; }
backend=$(cat /sys/module/pstore/parameters/backend 2>/dev/null)
echo "kernel $KREL; kernel log in RAM: ${backend:-none}"
[ "$backend" = ramoops ] || journalctl -k -b --no-pager -o cat | grep -iE 'ramoops|ram_core|failed to reserve'

# A step started in an earlier boot and never finished: it hung.
for f in "$S"/*.started; do
    [ -e "$f" ] || continue
    s=$(basename "$f" .started)
    [ "$(cat "$f")" = "$BOOT" ] && continue
    journalctl -k -b -1 --no-pager > "$LOG/test-35-hang-$s.txt" 2>/dev/null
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
run() { local s=$1; shift; start "$s"; "$@" 2>&1 | tee "$LOG/test-35-$s.txt"; finish "$s" "$(grep -h '^RESULT' "$LOG/test-35-$s.txt" | tail -1 | sed 's/^RESULT: //')"; }

if ! done_ ramlog && [ -s "$S/reset" ]; then
    title 'the kernel log of the last boot, from RAM'
    how=$(cat "$S/reset")
    n=$(ramlogs | wc -l); ramlogs
    [ "$n" -gt 0 ] && finish ramlog "found $n files after: $how" || finish ramlog "nothing left after: $how"
    rm -f -- "${S:?}/reset"
fi
done_ panel || { title 'the panel after a blank'; run panel panel; }
done_ monitor || { title 'unplugging a monitor'; run monitor monitor; }
if ! done_ suspend; then
    title 'suspend (save your work; no monitor, no phone on USB-C)'
    read -r -p 'Enter to start, or Ctrl+C and run this again later. ' _
    run suspend bash "$HERE/check-suspend.sh" $KEEP
fi

title 'so far'; status
if ! done_ ramlog; then
    echo; echo 'Left: does the kernel log in RAM outlive a restart? Restart into "Ubuntu on SSD" and run this again.'
    read -r -p 'Enter to restart now, Ctrl+C for later. ' _
    echo restart > "$S/reset"; sync; systemctl reboot
else
    echo; echo "All done. Results: $SUM and the logs in $LOG."
fi
