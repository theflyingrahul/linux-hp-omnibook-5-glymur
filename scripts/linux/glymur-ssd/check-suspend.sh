#!/usr/bin/env bash
set -u

# s2idle test (kernel -20 on; without questions from -34). See README.md.
#   sudo bash check-suspend.sh [--drain] [--blockers] [--sync-state] [--deep] [--console] [--keep-ram] [--no-audio]
# First five rounds that need nobody: pm_test "platform" runs every driver's
# suspend and resume, the Wi-Fi firmware's restart included, without
# sleeping. Then three short sleeps woken by a key and one of 2 minutes with
# the lid closed. The script judges each: time to resume, Wi-Fi, USB, errors.
# It also tells a sleep that ended by itself from one ended by the key: from
# -26 on, every sleep with the lid open ended after 1 to 2 s on the lid's
# interrupt, with nobody at the lid. When that happens, the next sleeps run
# with the lid's wake-up off, which shows whether the lid line is the cause.
# Suspend stays enabled only when all passed with --drain, and is masked
# otherwise. If a resume hangs and the laptop is powered off, a one-shot unit masks it at the next
# boot. Not repeated here: unplugging the charger while asleep, the LEDs.
# Wi-Fi firmware that starts only at a later try is a note, not a failure.
# --drain: also 10 minutes on battery (froze on -21, -26 and -31).
# --no-audio: stop the desktop's audio services for the test. On -36 the audio
# DSP stopped answering in a practice round on battery, and the laptop froze.
# In every mode the test ends when the DSP stops answering.
# --blockers: what keeps the SoC awake. --console: messages on the console.
# --sync-state first releases the providers still waiting for sync_state
# (the clocks held by the unbound GPU management unit), whose boot votes
# otherwise keep DDR and the SoC rails up in suspend.
# --times: the kernel prints every driver's time; that alone adds 0.5 s to
# each wake.
# --deep: PSCI system suspend, which the firmware refuses (-95).
# From -35 the kernel log also goes to RAM that may outlive a reset (ramoops);
# the next boot moves it to /var/lib/systemd/pstore. --keep-ram: until the
# next boot, do not ask the firmware to clear the RAM after a reset. That
# request protects what is in RAM from someone who has the laptop.

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
SYNC=0
DEEP=0
DRAIN=0
BLOCKERS=0
CONSOLE=0
KEEPRAM=0
NOAUDIO=0
TIMES=0
STALL=0
for a in "$@"; do
    [ "$a" = --sync-state ] && SYNC=1
    [ "$a" = --deep ] && DEEP=1
    [ "$a" = --drain ] && DRAIN=1
    [ "$a" = --blockers ] && BLOCKERS=1
    [ "$a" = --console ] && CONSOLE=1
    [ "$a" = --keep-ram ] && KEEPRAM=1
    [ "$a" = --no-audio ] && NOAUDIO=1
    [ "$a" = --times ] && TIMES=1
done
OUT="/var/log/glymur/suspend-test-$(date +%Y%m%dT%H%M%S).txt"
mkdir -p /var/log/glymur
redact() {
    sed -u -E -e 's/\b([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b/xx:xx:xx:xx:xx:xx/g' \
        -e 's/\b[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\b/<uuid>/g' \
        -e 's/(SSID|ssid)[ :=]+.*/\1 <ssid>/'
}
exec > >(redact | tee "$OUT") 2>&1
sect() { printf '\n==== %s\n' "$*"; }
# A marker in the persistent journal, synced, so that after a hang the
# previous boot's journal shows the last step reached.
mark() { logger -t check-suspend "$*"; journalctl --sync 2>/dev/null; sync; }
TARGETS="sleep.target suspend.target"

if journalctl -k -b --no-pager | grep -qE 'qcom-(apm|prm) .*CMD timeout'; then
    echo 'RESULT: not run: the audio DSP stopped answering before the test. Restart first.'
    exit 1
fi

sect system
uname -r
tr -d '\0' < /sys/firmware/devicetree/base/model 2>/dev/null; echo
sed 's/root=[^ ]*/root=…/' /proc/cmdline
# From -20 the EC driver tells the EC about standby; its events and any
# "cannot tell the EC" warning land in each cycle's kernel log.
echo 'module hp_omnibook_5_ec +p' > /sys/kernel/debug/dynamic_debug/control 2>/dev/null &&
    echo "EC event logging on" || echo "EC event logging not available"
# On -33 the Wi-Fi firmware once did not start on resume: log MHI's steps.
echo 'module mhi +p' > /sys/kernel/debug/dynamic_debug/control 2>/dev/null &&
    echo "MHI logging on" || echo "MHI logging not available"
# From -38: why the Wi-Fi firmware woke the laptop (WMI messages, 0x2).
WDBG=/sys/module/ath12k/parameters/debug_mask
WDBG0=$(cat "$WDBG" 2>/dev/null)
[ -n "$WDBG0" ] && echo $((WDBG0 | 2)) > "$WDBG" 2>/dev/null
echo "wake-over-wireless: $(iw phy 2>/dev/null | awk '/Wiphy/ {print $2; exit}' | xargs -r -I{} iw phy {} wowlan show 2>/dev/null | tr '\n' ' ')"
echo "mem_sleep: $(cat /sys/power/mem_sleep)   state: $(cat /sys/power/state)"
systemctl is-enabled $TARGETS 2>&1 | paste -sd' ' | sed 's/^/targets: /'

modprobe qcom_stats 2>/dev/null
stats() {
    local d=/sys/kernel/debug/qcom_stats f
    [ -d "$d" ] || { echo "no $d"; return; }
    for f in "$d"/*; do
        printf '%s: ' "${f##*/}"
        tr '\n' ' ' < "$f"
        echo
    done
}
snapshot() {
    sect "sleep counters ($1)"
    stats
    grep -H . /sys/power/suspend_stats/* 2>/dev/null | sed 's#/sys/power/suspend_stats/##'
}
# "Count Accumulated" of one AOP sleep state: cxsd (CX collapse), aosd
# (AOSS sleep, XO off), ddr (DDR low power). On -20 all three stayed 0.
aop() {
    local f=/sys/kernel/debug/qcom_stats/$1
    [ -r "$f" ] || { echo "0 0"; return; }
    awk -F': *' '/^Count/ {c=$2} /^Accumulated Duration/ {a=$2} END {print c+0, a+0}' "$f"
}
# Battery energy in µWh: energy_now, or charge_now x voltage_now.
energy() {
    local p e c v
    for p in /sys/class/power_supply/*; do
        [ "$(cat "$p/type" 2>/dev/null)" = Battery ] || continue
        e=$(cat "$p/energy_now" 2>/dev/null)
        if [ -n "$e" ]; then echo "$e"; return; fi
        c=$(cat "$p/charge_now" 2>/dev/null); v=$(cat "$p/voltage_now" 2>/dev/null)
        [ -n "$c" ] && [ -n "$v" ] && { echo $(( c / 1000 * (v / 1000) / 1000 )); return; }
    done
    echo ""
}
# What keeps the SoC up: the crystal and RPMh clock users, non-zero
# interconnect votes, enabled regulators, the DSPs, PCIe link power states.
blockers() {
    sect "possible sleep blockers ($1)"
    local D=/sys/kernel/debug
    # Software counters only: clk_summary reads every clock's hardware and
    # can hang on a block whose power domain is off.
    echo "-- clocks: crystal and RPMh (enable/prepare counts, consumers)"
    for c in "$D"/clk/*; do
        case "${c##*/}" in *xo*|*cxo*|*rpmh*) ;; *) continue ;; esac
        [ -r "$c/clk_prepare_count" ] || continue
        printf '%-28s prepared %s enabled %s  %s\n' "${c##*/}" \
            "$(cat "$c/clk_prepare_count" 2>/dev/null)" "$(cat "$c/clk_enable_count" 2>/dev/null)" \
            "$([ -r "$c/clk_consumers" ] && tr '\n' ' ' < "$c/clk_consumers" | tr -s ' ' | cut -c1-150)"
    done | head -24
    echo "-- interconnect paths with a non-zero vote"
    awk 'NF >= 3 && ($(NF-1) + 0 > 0 || $NF + 0 > 0)' "$D/interconnect/interconnect_summary" 2>/dev/null | head -40
    echo "-- regulators enabled"
    awk '$2 + 0 > 0 || $3 + 0 > 0' "$D/regulator/regulator_summary" 2>/dev/null | head -40
    echo "-- remote processors"
    for r in /sys/class/remoteproc/remoteproc*; do
        printf '%s %s %s\n' "${r##*/}" "$(cat "$r/name" 2>/dev/null)" "$(cat "$r/state" 2>/dev/null)"
    done
    echo "-- PCIe link power management"
    lspci -vv 2>/dev/null | grep -E '^[0-9a-f]|LnkCtl:|L1SubCtl1:' | head -20
}
devices() {
    sect "devices ($1)"
    lsusb -t 2>&1
    ip -br link 2>&1 | grep -v '^lo'
    iw dev 2>/dev/null | grep -E 'Interface|type|channel'
    echo "network: $(nmcli -t -f STATE,CONNECTIVITY general 2>&1)"
    aplay -l 2>&1 | grep -E '^card'
    for p in /sys/class/power_supply/*; do
        printf '%s: %s %s\n' "${p##*/}" "$(cat "$p/status" 2>/dev/null)" "$(cat "$p/capacity" 2>/dev/null)"
    done
    for c in /sys/class/drm/card*-*; do
        printf '%s: %s %s\n' "${c##*/}" "$(cat "$c/status" 2>/dev/null)" "$(cat "$c/enabled" 2>/dev/null)"
    done
    for h in /sys/class/hwmon/hwmon*; do
        [ "$(cat "$h/name" 2>/dev/null)" = hp_omnibook_ec ] || continue
        printf 'EC fan %s rpm, temp1 %s\n' "$(cat "$h/fan1_input" 2>/dev/null)" "$(cat "$h/temp1_input" 2>/dev/null)"
    done
    ls /dev/rtc* 2>/dev/null
}

sect "sync_state still pending at boot"
journalctl -k -b --no-pager | grep -E 'sync_state\(\) pending' | sed 's/^.*kernel: //' | sort -u
if [ "$SYNC" = 1 ]; then
    sect "releasing the waiting providers (state_synced)"
    journalctl -k -b --no-pager | grep -E 'sync_state\(\) pending' |
        sed -E 's/^.*kernel: [^ ]+ ([^:]+): sync_state.*$/\1/' | sort -u |
        while read -r dev; do
            f="/sys/bus/platform/devices/$dev/state_synced"
            if [ -w "$f" ]; then
                echo 1 > "$f" 2>&1 && echo "$dev: released" || echo "$dev: write failed"
            else
                echo "$dev: no writable state_synced"
            fi
        done
fi

sect "power domains still on"
grep -E '^\S+\s+on' /sys/kernel/debug/pm_genpd/pm_genpd_summary 2>/dev/null | head -60

sect "wakeup sources enabled"
for w in /sys/bus/*/devices/*/power/wakeup; do
    [ "$(cat "$w" 2>/dev/null)" = enabled ] && echo "${w%/power/wakeup}" | sed 's#/sys/bus/##'
done | sort

devices before
snapshot before
if [ "$BLOCKERS" = 1 ]; then
    mark "blocker snapshot: start"
    blockers before
    mark "blocker snapshot: done"
fi

MEM_SLEEP_WAS=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/power/mem_sleep)
if [ "$DEEP" = 0 ] && grep -q s2idle /sys/power/mem_sleep; then
    echo s2idle > /sys/power/mem_sleep
    echo "mem_sleep set to s2idle (was $MEM_SLEEP_WAS): $(cat /sys/power/mem_sleep)"
fi
# Log every device's suspend and resume step, so a hang names its device.
PMDBG=$(cat /sys/power/pm_debug_messages 2>/dev/null)
PMPT=$(cat /sys/power/pm_print_times 2>/dev/null)
# --console: keep the text console alive during suspend and print every
# message, so a freeze leaves its last line on the screen (switch to a VT
# with Ctrl+Alt+F3 before the cycle).
CSUSP=$(cat /sys/module/printk/parameters/console_suspend 2>/dev/null)
PRK=$(cat /proc/sys/kernel/printk 2>/dev/null)
# The RAM log is a console too: muted in suspend unless told otherwise.
RAMLOG=0
[ "$(cat /sys/module/pstore/parameters/backend 2>/dev/null)" = ramoops ] && RAMLOG=1
if [ "$RAMLOG" = 1 ]; then
    sect "kernel log in RAM"
    echo "earlier logs: $(ls /var/lib/systemd/pstore 2>/dev/null | wc -l) entries in /var/lib/systemd/pstore"
    # Four bytes of attributes, then the value: 1 clears the RAM.
    MOR=/sys/firmware/efi/efivars/MemoryOverwriteRequestControl-e20939be-32d4-41be-a150-897f85d49829
    # efivarfs cannot seek: read and write the five bytes in one go.
    mor() { cat "$MOR" 2>/dev/null | od -An -tu1 | awk '{print $5}'; }
    if [ ! -e "$MOR" ]; then
        echo "the firmware has no request to clear the RAM"
    else
        if [ "$KEEPRAM" = 1 ]; then
            chattr -i "$MOR" 2>/dev/null
            { head -c 4 "$MOR"; printf '\0'; } > /run/glymur-mor &&
                cat /run/glymur-mor > "$MOR"
            rm -f /run/glymur-mor
        fi
        case "$(mor)" in
            '') echo "cannot read the firmware's request to clear the RAM" ;;
            0) echo "RAM is kept over a reset (until the next boot)" ;;
            *) echo "the firmware clears the RAM after a reset (request $(mor)): the log is lost; see --keep-ram" ;;
        esac
    fi
fi
# Not for the RAM log alone: without console_suspend the kernel goes to a text
# console at every sleep, and the desktop loses its sound card on the way in and
# opens it again after. The audio DSP stopped in two such runs (-36, -38).
if [ "$CONSOLE" = 1 ] || [ "$KEEPRAM" = 1 ]; then
    echo N > /sys/module/printk/parameters/console_suspend
    echo 8 > /proc/sys/kernel/printk
fi
echo 1 > /sys/power/pm_debug_messages 2>/dev/null
[ "$TIMES" = 1 ] && echo 1 > /sys/power/pm_print_times 2>/dev/null
# If a resume hangs and the laptop is powered off, the next boot masks
# suspend again before anyone can close the lid.
GUARD=/etc/systemd/system/glymur-suspend-guard.service
cat > "$GUARD" <<UNIT
[Unit]
Description=Mask suspend again after an unfinished check-suspend.sh
DefaultDependencies=no
Before=systemd-logind.service

[Service]
Type=oneshot
ExecStart=/bin/systemctl mask $TARGETS
ExecStart=/bin/rm -f $GUARD /etc/systemd/system/sysinit.target.wants/glymur-suspend-guard.service

[Install]
WantedBy=sysinit.target
UNIT
systemctl daemon-reload
systemctl enable glymur-suspend-guard.service 2>&1 | tail -1
systemctl unmask $TARGETS

WIFI=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: '$2 == "wifi" {print $1; exit}')
GW=$(ip route show default dev "${WIFI:-none}" 2>/dev/null | awk '{print $3; exit}')
reach() { ping -c 1 -W 2 -I "$WIFI" "$GW" >/dev/null 2>&1; }
PING=no; [ -n "$GW" ] && reach && PING=yes
# Connected, and the router answers if it did before the test.
wifi_up() {
    [ "$(nmcli -g GENERAL.STATE device show "$WIFI" 2>/dev/null | cut -d' ' -f1)" = 100 ] || return 1
    [ "$PING" = no ] || reach
}
WIFI_WAS=no; [ -n "$WIFI" ] && wifi_up && WIFI_WAS=yes
echo "Wi-Fi: ${WIFI:-none}, connected before the test: $WIFI_WAS"
# Milliseconds spent asleep since boot
asleep() { python3 -c 'import time; print(int((time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)) * 1000))' 2>/dev/null || echo 0; }
LIDWAKE=/sys/devices/platform/gpio-keys/power/wakeup
LIDOFF=0
usbcount() { ls /sys/bus/usb/devices | grep -c -- '-'; }
declare -A RES
PATIENCE=90
# judge NAME T0 USB-BEFORE: time the drivers took, Wi-Fi, USB, errors
judge() {
    local name=$1 t0=$2 usb0=$3 log ms w=0 bad=
    sleep 5
    if [ "$WIFI_WAS" = yes ]; then
        while ! wifi_up && [ "$w" -lt "$PATIENCE" ]; do sleep 1; w=$((w + 1)); done
        # A round without sleep bypasses NetworkManager, so after a late
        # recovery of the firmware nobody opens the interface again.
        if ! wifi_up && journalctl -k -b --no-pager --since "@$t0" | grep -q 'recovered from the failed resume'; then
            nmcli radio wifi off; sleep 2; nmcli radio wifi on
            for _ in $(seq 1 30); do wifi_up && break; sleep 1; done
            wifi_up && echo "$name: Wi-Fi works again after turning it off and on"
        fi
        # Once it stayed away, later rounds need not wait as long again.
        wifi_up || { bad="$bad Wi-Fi not back after $w s;"; PATIENCE=15; }
    else
        bad="$bad Wi-Fi was not connected before the test;"
    fi
    log=$(journalctl -k -b --no-pager --since "@$t0" -o short-monotonic)
    ms=$(echo "$log" | grep -oE '(noirq |early )?resume of devices complete after [0-9.]+ msecs' |
        awk '{s += $(NF-1)} END {printf "%d", s}')
    for _ in $(seq 1 15); do [ "$(usbcount)" -ge "$usb0" ] && break; sleep 1; done
    [ "$ms" -gt 0 ] || echo "note: no resume times in the kernel log"
    [ "$ms" -gt 8000 ] && bad="$bad drivers took $ms ms to resume;"
    [ "$(usbcount)" -lt "$usb0" ] && bad="$bad USB devices $usb0 -> $(usbcount);"
    echo "$log" | grep -qE 'error -71|Device offlined' && bad="$bad USB errors;"
    echo "$log" | grep -E 'no mission mode|failed to start mhi|failed to power up hif|recovered from the failed resume' &&
        { wifi_up && echo "$name: note: Wi-Fi's firmware failed to start at first (above), and came back" ||
            bad="$bad Wi-Fi firmware start failed (above);"; }
    # mac80211 warns when the firmware needs a full reset; Wi-Fi is judged above.
    echo "$log" | grep -vE 'WARNING: net/mac80211/(util|driver-ops)\.c' | grep -qE 'Oops|BUG:|WARNING:|DP display prepare failed|vblank timeout' && bad="$bad kernel or display errors;"
    RES[$name]=${bad:-pass}
    echo "$name: ${RES[$name]} (drivers resumed in $ms ms, Wi-Fi back after $w s)"
}
STATS=/sys/power/suspend_stats
failcount() { cat "$STATS/fail" 2>/dev/null || echo 0; }
failsteps() { grep -H . "$STATS"/failed_* 2>/dev/null | sed 's#.*/failed_##' | sort; }
# What refused, given failsteps from before: the steps that failed since, and
# a device only if one of them runs drivers (last_failed_dev is never cleared).
lastfail() {
    local st d=
    st=$(comm -13 <(echo "$1") <(failsteps) | cut -d: -f1 | paste -sd' ')
    case "$st" in *suspend*|*resume*) d=$(cat "$STATS/last_failed_dev" 2>/dev/null) ;; esac
    echo "at step: ${st:-not recorded}${d:+, last device $d} (error $(cat "$STATS/last_failed_errno" 2>/dev/null))"
}
# systemd tries a refused sleep again by itself (seen on -34).
sleepjob() { case "$(systemctl is-active systemd-suspend.service 2>/dev/null)" in activ*|deactivating|reloading) return 0 ;; esac; return 1; }
# The sockets go first, or a client starts the daemons again.
AUDIO="pipewire.socket pipewire-pulse.socket wireplumber.service pipewire-pulse.service filter-chain.service pipewire.service"
audio() {
    [ -n "${SUDO_USER:-}" ] || { echo 'audio services: no desktop user known'; return 1; }
    timeout 30 sudo -u "$SUDO_USER" XDG_RUNTIME_DIR="/run/user/$(id -u "$SUDO_USER")" systemctl --user "$@" $AUDIO
}
# Everything that needs the audio DSP's clocks blocks once it stops answering,
# input and GPU included (notes/docs/runbook-results-17-2026-10-23.md). Stop audio
# to end the retries, and the test with it.
dspcheck() {
    local l
    [ "$STALL" = 0 ] || return
    l=$(journalctl -k -b --no-pager --since "@$BEGAN" -o short-precise | grep -m1 -E 'qcom-(apm|prm) .*CMD timeout') || return
    STALL=1; RES[$1]="the audio DSP stopped answering"
    mark "the audio DSP stopped answering"
    echo "$1: ${RES[$1]}: $l"
    echo '>>> The test ends here. Save your work and restart: the laptop may freeze.'
    audio --no-block stop
    sync
}
BEGAN=$(date +%s)
if [ "$NOAUDIO" = 1 ]; then
    sect "audio services off for the test"
    audio stop && echo "stopped; programs that still have a sound device open: $(fuser /dev/snd/pcm* 2>/dev/null | wc -w)"
    sleep 6; dspcheck audio-stop
fi
# Every driver's suspend and resume without sleeping; back after 5 s.
pmtest() {
    local n=$1 t0 usb0 rc st0
    [ "$STALL" = 0 ] || return
    sect "round $n without sleep (pm_test platform)"
    grep -qw platform /sys/power/pm_test 2>/dev/null || { echo "pm_test has no platform level"; RES[round$n]="not run"; return; }
    usb0=$(usbcount); st0=$(failsteps)
    echo platform > /sys/power/pm_test
    mark "pm_test platform $n: suspending"
    t0=$(date +%s)
    echo mem > /sys/power/state 2>&1; rc=$?; echo "rc=$rc"
    echo none > /sys/power/pm_test
    mark "pm_test platform $n: back"
    judge "round$n" "$t0" "$usb0"
    if [ "$rc" != 0 ]; then
        [ "${RES[round$n]}" = pass ] && RES[round$n]=
        RES[round$n]="${RES[round$n]} suspend refused $(lastfail "$st0");"
        echo "round$n:${RES[round$n]}"
    fi
}
# qcom-next's adaptive NVMe link-rate switching retrains the link from a
# timer with no suspend hook, and failed every few seconds on -21; the
# drain cycle froze right after a run of them. Off for the test (and from
# install-from-usb.sh's udev rule for daily use).
sect "NVMe adaptive link-rate switching"
for f in /sys/class/nvme/nvme*/speed/enable; do
    [ -e "$f" ] || { echo "not in this kernel"; break; }
    echo "$f was $(cat "$f")"
    echo 0 > "$f" && echo "$f now $(cat "$f")"
done
for n in 1 2 3 4 5; do pmtest "$n"; dspcheck "round$n"; done

cycle() {
    local name=$1 maxwait=$2 fail0 st0 t0 before after s c a el e0 e1 w usb0 z0 z min=5 self=
    local -A c0 a0
    sect "sleep: $name"
    before=$(cat /sys/power/suspend_stats/success 2>/dev/null || echo 0)
    for s in cxsd aosd ddr; do read -r c0[$s] a0[$s] < <(aop $s); done
    e0=$(energy); usb0=$(usbcount); z0=$(asleep)
    t0=$(date +%s); fail0=$(failcount); st0=$(failsteps)
    mark "cycle $name: suspending now"
    case "$name" in key*) sleep 4; systemctl suspend ;; esac
    after=$before
    for _ in $(seq 1 "$maxwait"); do
        after=$(cat /sys/power/suspend_stats/success 2>/dev/null || echo 0)
        [ "$after" -gt "$before" ] && break
        [ "$(failcount)" -gt "$fail0" ] && ! sleepjob && break
        sleep 1
    done
    after=$(cat /sys/power/suspend_stats/success 2>/dev/null || echo 0)
    el=$(( $(date +%s) - t0 ))
    mark "cycle $name: resumed after $el s"
    if [ "$after" -le "$before" ]; then
        RES[$name]="did not sleep"
        [ "$(failcount)" -gt "$fail0" ] && RES[$name]="did not sleep: refused $(lastfail "$st0")"
        echo "$name: ${RES[$name]}"
        return
    fi
    [ "$(failcount)" -gt "$fail0" ] && echo "$name: a first try was refused $(lastfail "$st0"); a later one slept"
    z=$(( $(asleep) - z0 ))
    echo "resumed after $el s, $(( z / 1000 )).$(( z % 1000 / 100 )) s of them asleep"
    # AOP counters: how deep the SoC went (19.2 MHz ticks).
    for s in cxsd aosd ddr; do
        read -r c a < <(aop $s)
        printf 'residency %-4s: entries +%d, %d s of %d s\n' "$s" \
            $(( c - ${c0[$s]} )) $(( (a - ${a0[$s]}) / 19200000 )) "$el"
    done
    e1=$(energy)
    if [ -n "$e0" ] && [ -n "$e1" ] && [ "$el" -gt 0 ]; then
        echo "battery: $e0 -> $e1 uWh, $(( (e0 - e1) * 3600 / el / 1000 )) mW average (on battery only)"
    fi
    w=$(cat /sys/power/pm_wakeup_irq 2>/dev/null)
    w="${w:-none}${w:+ ($(awk -v i="$w:" '$1 == i {$1 = ""; print}' /proc/interrupts | tr -s ' ' | cut -c1-120))}"
    echo "wake IRQ: $w"
    dmesg | grep -iE 'wow wakeup|wakeup reason|wow.*reason' | tail -2
    # The kernel's own times: the journal's are those of the thaw.
    echo "from the wake-up to running programs: $(dmesg | awk -F'[][]' '
        /PM: resume from suspend-to-idle/ {a = $2} /PM: suspend exit/ {b = $2}
        END {if (b > a && a) printf "%.1f s", b - a; else print "not in the kernel log"}'); the lock screen comes after that"
    case "$name" in lid) min=60 ;; drain) min=300 ;; esac
    [ "$z" -lt $(( min * 1000 )) ] && self=" woke by itself after $(( z / 1000 )) s;"
    case "$name:$w" in key*lid*) self=" woke by itself on the lid line after $(( z / 1000 )) s;" ;; esac
    case "$name:$w" in key*"msmgpio 3 "*) self=" woken by the touchpad, not the keyboard;" ;; esac
    judge "$name" "$t0" "$usb0"
    if [ -n "$self" ]; then
        [ "${RES[$name]}" = pass ] && RES[$name]=
        RES[$name]="${RES[$name]}$self"
        echo "$name:$self"
    fi
    {
        sect "kernel log of $name"
        journalctl -k --no-pager --since "@$t0" -o short-monotonic | tail -250
        devices "after $name"
        snapshot "after $name"
    } | redact >> "$OUT.log"
}

CYCLES="key1 key2 key3 lid"
echo; echo "power: $(cat /sys/class/power_supply/qcom-battmgr-bat/status 2>/dev/null)"
for n in 1 2 3; do
    [ "$STALL" = 0 ] || break
    echo; echo ">>> Sleep $n of 3 in 4 s. Wait until the power LED breathes, count to 10, then HOLD one key for half a second."
    echo "    The EC ignores a quick tap in standby. No reaction after 10 s? Use the touchpad. The log tells the two apart."
    cycle "key$n" 240; dspcheck "key$n"
    case "${RES[key$n]:-}" in *"lid line"*)
        [ "$LIDOFF" = 0 ] && [ -w "$LIDWAKE" ] && echo disabled > "$LIDWAKE" && LIDOFF=1 &&
            echo "The next sleeps run with the lid's wake-up off." ;;
    esac
done
[ "$LIDOFF" = 1 ] && echo enabled > "$LIDWAKE"
if [ "$STALL" = 0 ]; then
    echo; echo ">>> Now close the lid, wait 2 minutes, open it."
    cycle lid 600; dspcheck lid
fi
if [ "$DRAIN" = 1 ] && [ "$STALL" = 0 ]; then
    echo; echo ">>> Unplug the charger, close the lid, wait 10 minutes, open it, plug the charger in."
    cycle drain 1200; dspcheck drain
fi
[ "$DRAIN" = 1 ] && CYCLES="$CYCLES drain"

sect result
ok=1
[ -n "${RES[audio-stop]:-}" ] && { ok=0; echo "audio-stop ${RES[audio-stop]}"; }
[ "$NOAUDIO" = 1 ] && [ "$STALL" = 0 ] && audio start && echo 'audio services on again'
for c in round1 round2 round3 round4 round5 $CYCLES; do
    printf '%-7s %s\n' "$c" "${RES[$c]:-not run}"
    [ "${RES[$c]:-}" = pass ] || ok=0
done
systemctl disable glymur-suspend-guard.service >/dev/null 2>&1
rm -f "$GUARD"
systemctl daemon-reload
[ -n "$PMDBG" ] && echo "$PMDBG" > /sys/power/pm_debug_messages
[ -n "$WDBG0" ] && echo "$WDBG0" > "$WDBG" 2>/dev/null
[ -n "$PMPT" ] && echo "$PMPT" > /sys/power/pm_print_times
[ -n "$CSUSP" ] && echo "$CSUSP" > /sys/module/printk/parameters/console_suspend; [ -n "$PRK" ] && echo "$PRK" > /proc/sys/kernel/printk
[ -n "${MEM_SLEEP_WAS:-}" ] && echo "$MEM_SLEEP_WAS" > /sys/power/mem_sleep 2>/dev/null
if [ "$LIDOFF" = 1 ]; then
    echo "The lid's wake-up was off from the sleep after the first self-wake on; it is on again."
fi
if [ "$ok" = 1 ] && [ "$NOAUDIO" = 1 ]; then
    systemctl mask $TARGETS
    echo 'RESULT: suspend PASS without audio; masked again, since daily use has audio'
elif [ "$ok" = 1 ] && [ "$DRAIN" = 1 ]; then
    echo "RESULT: suspend PASS; it stays enabled (off again: sudo systemctl mask $TARGETS)"
elif [ "$ok" = 1 ]; then
    systemctl mask $TARGETS
    echo 'RESULT: suspend PASS; masked again until 10 minutes on battery pass too (--drain)'
else
    systemctl mask $TARGETS
    echo "RESULT: suspend FAIL (above); masked again: the lid no longer puts the laptop to sleep (on again: sudo systemctl unmask $TARGETS)"
fi
echo "log: $OUT and $OUT.log"
