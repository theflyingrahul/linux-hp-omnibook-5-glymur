#!/usr/bin/env bash
set -u

# Everything kernel -34 needs tested, with one command on every boot:
#   sudo bash test-34.sh            do what is left on this boot
#   sudo bash test-34.sh --status   what is done and what is left
#   sudo bash test-34.sh --again STEP
# Only what changed since -33: display, Wi-Fi, EC driver, suspend, hardware
# video, and the new wrapped-key, TPM and NPU tests, plus a read-only list of
# devices without a driver. Steps that can hang the
# laptop are marked before they start and are not repeated by themselves.
# docs/linux-runbook-34-2026-12-24.md

[ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] || { echo 'run with sudo from your desktop user' >&2; exit 1; }
KREL=7.4.0-glymur-34
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
S=/var/lib/glymur-test-34
LOG=/var/log/glymur
SUM=$LOG/test-34-summary.txt
STEPS="basics devices ec suspend keys hwkey hwkey-restart hwkey-poweroff video tpm npu"
mkdir -p "$S" "$LOG"
BOOT=$(cat /proc/sys/kernel/random/boot_id)
done_() { [ -e "$S/$1.done" ]; }
unstart() { rm -f -- "${S:?}/${1:?}.started"; }
finish() { echo "${2:-no result}" > "$S/$1.done"; unstart "$1"; printf '%s  %-15s %s\n' "$(date '+%m-%d %H:%M')" "$1" "${2:-no result}" >> "$SUM"; sync; }
start() { echo "$BOOT" > "$S/$1.started"; logger -t test-34 "$1 starts"; journalctl --sync 2>/dev/null; sync; }
title() { printf '\n######## %s\n' "$*"; }
status() {
    local s
    for s in $STEPS; do printf '  %-15s %s\n' "$s" "$(cat "$S/$s.done" 2>/dev/null || echo 'to do')"; done
}
case "${1:-}" in
    --status) status; exit 0 ;;
    --again)
        case " $STEPS " in *" ${2:-?} "*) ;; *) echo "steps: $STEPS"; exit 1 ;; esac
        rm -f -- "${S:?}/${2:?}.done"; unstart "$2" ;;
    '') ;;
    *) echo 'usage: test-34.sh [--status | --again STEP]'; exit 1 ;;
esac
[ "$(uname -r)" = "$KREL" ] || { echo "this is $(uname -r); boot $KREL first"; exit 1; }
case "$(tr -d '\0' < /sys/firmware/devicetree/base/model)" in
    *'(test)') TREE=test ;;
    *'16-bf1xxx') TREE=daily ;;
    *) echo 'boot the daily or the test device tree'; exit 1 ;;
esac
echo "kernel $KREL, $TREE device tree"

# A step that was started in an earlier boot and never finished: it hung.
for f in "$S"/*.started; do
    [ -e "$f" ] || continue
    s=$(basename "$f" .started)
    [ "$(cat "$f")" = "$BOOT" ] && continue
    journalctl -k -b -1 --no-pager > "$LOG/test-34-hang-$s.txt" 2>/dev/null
    if [ "$s" = video ]; then
        n=$(( $(cat "$S/video.trial" 2>/dev/null || echo 1) + 1 )); echo "$n" > "$S/video.trial"; unstart video
        [ "$n" -gt 2 ] && finish video 'HUNG in the last trial'
        continue
    fi
    finish "$s" 'HUNG: the laptop was restarted during it'
done
# Before December 25 the key step was not marked: its log just stops.
if ! done_ hwkey && [ "${1:-}" != --again ] && [ ! -s /var/lib/glymur-hwkey/lt.bin ]; then
    f=$(find "$LOG" -name 'hwkey-*-first.txt' | sort | tail -1)
    [ -n "$f" ] && ! grep -qE '^RESULT|^==== kernel log' "$f" && finish hwkey "HUNG: $(basename "$f") stops in the middle"
fi

TMPOUT=$(mktemp) || exit 1
trap 'rm -f -- "${TMPOUT:?}"' EXIT
ran() { grep -h '^RESULT' "$TMPOUT" | tail -1 | sed 's/^RESULT: //'; }
part() { bash "$HERE/$1" "${@:2}" 2>&1 | tee "$TMPOUT"; }

basics() {
    local bad= dev gw b d lost f v
    asuser() { sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" "$@"; }
    panel() { cat /sys/kernel/debug/dri/*/eDP-1/dp_debug 2>/dev/null; }
    power() { asuser busctl --user set-property org.gnome.Mutter.DisplayConfig /org/gnome/Mutter/DisplayConfig org.gnome.Mutter.DisplayConfig PowerSaveMode i "$1"; }
    check() { printf '%-34s %s\n' "$1" "$2"; case "$2" in FAIL*) bad="$bad $1;" ;; esac; }
    good() { panel | grep -qE 'bpp *= *24'; }
    good && check 'panel at 24 bpp' PASS || check 'panel at 24 bpp' "FAIL ($(panel | grep -m1 bpp))"
    echo 'The screen goes dark for 5 s now.'; sleep 1
    if power 3; then sleep 5; power 0; sleep 3; good && check 'panel after a blank' PASS || check 'panel after a blank' "FAIL ($(panel | grep -m1 bpp))"
    else power 0; check 'panel after a blank' 'not run (GNOME did not answer)'; fi
    dev=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" {print $1; exit}')
    gw=$(ip route show default dev "${dev:-none}" 2>/dev/null | awk '{print $3; exit}')
    if [ -z "$gw" ]; then check 'Wi-Fi' 'FAIL (not connected)'
    else
        lost=$(ping -q -c 100 -i 0.1 -I "$dev" "$gw" | grep -oE '[0-9.]+% packet loss' | cut -d% -f1)
        awk -v l="${lost:-100}" 'BEGIN {exit !(l < 3)}' && check 'Wi-Fi, 100 pings' "PASS (${lost}% lost)" || check 'Wi-Fi, 100 pings' "FAIL (${lost:-100}% lost)"
        iw dev "$dev" link | grep -E 'freq|signal|bitrate'
    fi
    b=/sys/class/power_supply/qcom-battmgr-bat
    [ "$(cat $b/present 2>/dev/null)" = 1 ] && check 'battery' "PASS ($(cat $b/capacity)%, $(cat $b/status))" || check 'battery' FAIL
    # Errors of this write were hidden before -34: write the same value back.
    f=$b/charge_control_end_threshold; v=$(cat "$f" 2>/dev/null)
    if [ "${v:-0}" -ge 50 ] 2>/dev/null; then echo "$v" > "$f" 2>/dev/null && check 'charge limit write' PASS || check 'charge limit write' "note: refused ($v%)"; fi
    for d in /sys/class/drm/card*-DP-*; do
        [ "$(cat "$d/status" 2>/dev/null)" = connected ] || continue
        case "$d" in *eDP*) continue ;; esac
        [ "$(cat "$d/enabled")" = enabled ] && check "monitor ${d##*/}" PASS || check "monitor ${d##*/}" FAIL
    done
    d=$(journalctl -k -b --no-pager -o cat | grep -E 'UBSAN|Oops|BUG:|WARNING:|vblank timeout|frame done timeout' | sort | uniq -c | head -5)
    [ -z "$d" ] && check 'kernel log' PASS || { echo "$d"; check 'kernel log' 'FAIL (above)'; }
    d=$(cat /sys/kernel/debug/devices_deferred 2>/dev/null); [ -z "$d" ] && check 'deferred devices' PASS || check 'deferred devices' "FAIL ($d)"
    [ -z "$bad" ] && echo 'RESULT: PASS' || echo "RESULT: FAIL:$bad"
}

# --- this boot's steps, the ones that can hang last
if [ "$TREE" = daily ] && ! done_ basics; then title 'display, Wi-Fi, battery, kernel log'; basics 2>&1 | tee "$LOG/test-34-basics.txt" "$TMPOUT"; finish basics "$(ran)"; fi
if [ "$TREE" = daily ] && ! done_ devices && [ -f "$HERE/check-devices.sh" ]; then title 'devices, read-only'; part check-devices.sh; finish devices "$(ran)"; fi
if [ "$TREE" = daily ] && ! done_ ec; then title 'EC driver'; part check-ec.sh --auto; finish ec "$(ran)"; fi
if ! done_ hwkey; then
    title 'hardware-wrapped keys'
    if [ -s /var/lib/glymur-hwkey/lt.bin ]; then finish hwkey 'done in an earlier run'
    else start hwkey; part check-hwkey.sh; finish hwkey "$(ran)"; fi
fi
KEYBOOT=$(cat /var/lib/glymur-hwkey/boot 2>/dev/null)
if [ -z "$KEYBOOT" ]; then
    for s in hwkey-restart hwkey-poweroff; do done_ $s || finish $s 'not possible: no key'; done
elif [ "$KEYBOOT" != "$BOOT" ]; then
    if [ -s "$S/powered-off" ] && [ "$(cat "$S/powered-off")" != "$BOOT" ]; then
        done_ hwkey-poweroff || { title 'the key after a power-off'; start hwkey-poweroff; part check-hwkey.sh poweroff; finish hwkey-poweroff "$(ran)"; }
        : > "$S/powered-off"
    elif ! done_ hwkey-restart; then title 'the key after a restart'; start hwkey-restart; part check-hwkey.sh restart; finish hwkey-restart "$(ran)"; fi
fi
# The TPM last of all, in a boot without a risky step before it.
if [ "$TREE" = daily ] && ! done_ tpm && done_ suspend && done_ keys && done_ video && done_ hwkey-poweroff && [ "$(cat "$S/risky" 2>/dev/null)" != "$BOOT" ]; then
    title 'the TPM, read-only'
    start tpm; bash "$HERE/check-tpm-read.sh"
    new=$(find "$LOG" -name 'tpm-read-*.txt' -newer "$S/tpm.started" | tail -1)
    if [ -n "$new" ]; then finish tpm "$(grep -h '^RESULT' "$new" | tail -1 | sed 's/^RESULT: //')"; else unstart tpm; fi
fi
# The NPU after everything else: a crash of its DSP spoils no other result.
if [ "$TREE" = daily ] && ! done_ npu && done_ suspend && done_ keys && done_ video && done_ hwkey-poweroff; then
    title 'the NPU, one to two minutes'
    echo "$BOOT" > "$S/risky"
    # llama.cpp hangs with Ubuntu's FastRPC library: use the patched one if it is there.
    [ -f "$HERE/glymur-npu/rpc/libcdsprpc.so.1.0.0" ] && export NPU_RPC=1
    start npu; part check-npu-run.sh; finish npu "$(ran)"
fi
if [ "$TREE" = daily ] && ! done_ suspend; then
    title 'suspend (save your work; unplug an external monitor)'
    read -r -p 'Enter to start, or Ctrl+C and run this again later. ' _
    echo "$BOOT" > "$S/risky"
    start suspend; part check-suspend.sh; finish suspend "$(ran)"
fi
if [ "$TREE" = daily ] && ! done_ keys; then title 'three keys'; part check-ec.sh --keys; finish keys "$(ran)"; fi
if [ "$TREE" = test ] && ! done_ video; then
    n=$(cat "$S/video.trial" 2>/dev/null || echo 1); echo "$n" > "$S/video.trial"
    title "hardware video, from trial $n (save your work)"
    read -r -p 'Enter to start, or Ctrl+C and run this again later. ' _
    echo "$BOOT" > "$S/risky"
    start video; part check-video.sh --late-core "$n"
    next=$(grep -oE 'go on with: --late-core [0-9]+' "$TMPOUT" | grep -oE '[0-9]+$')
    if [ -n "$next" ] && [ "$next" -le 2 ] && ! grep -q 'WORKS' "$TMPOUT"; then echo "$next" > "$S/video.trial"; unstart video
    else finish video "$(ran)"; fi
fi

title 'so far'; status
left() { ! done_ "$1"; }
if [ "$TREE" = daily ] && left video; then how=reboot; say='restart into "Ubuntu on SSD: test device tree"'
elif left video || { [ "$TREE" = test ] && left hwkey-restart; }; then how=reboot; say='restart into "Ubuntu on SSD: test device tree" again'
elif left hwkey-poweroff; then how=poweroff; say='power off, wait 30 s, then start "Ubuntu on SSD"'
elif left basics || left ec || left suspend || left keys || left tpm || left npu || left devices || left hwkey-restart; then how=reboot; say='restart into "Ubuntu on SSD"'
else
    echo; echo 'All done. Last thing: start Windows once and see whether it asks for the BitLocker'
    echo "recovery key. The results: $SUM and the logs in $LOG."
    exit 0
fi
echo; echo "Next: $say, and run the same command."
read -r -p "Enter to do that now, Ctrl+C for later. " _
[ "$how" = poweroff ] && echo "$BOOT" > "$S/powered-off"
sync; systemctl "$how"
