#!/usr/bin/env bash
set -u

# Do the chip's hardware-wrapped keys work, and do they survive a restart?
# Uses glymur_hwkey.ko (scripts/linux/glymur-hwkey/), which must lie next to
# this script and fit the running kernel. A throwaway key; only SHA-256
# fingerprints are printed or logged. Nothing is sent to the TPM.
#   sudo bash check-hwkey.sh status       read the key manager's status; HUNG the laptop on -36
#   sudo bash check-hwkey.sh              first run: make a key and test it; HUNG the laptop on -34
#   sudo bash check-hwkey.sh restart      after a warm restart: same secret?
#   sudo bash check-hwkey.sh poweroff     after a full power-off: same secret?
#   sudo bash check-hwkey.sh --unpowered  last of all, work saved: may hang
#   sudo bash check-hwkey.sh --new        first run again, with a new key

# Making a key hung the laptop on -34, reading the status on -36.
[ "${GLYMUR_HWKEY_HANGS:-}" = yes ] || { echo 'not run: every mode of this test hangs the laptop (docs/runbook-results-36-2026-12-26.md)'; exit 1; }
[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MODE="${1:-first}"
case "$MODE" in first|status|restart|poweroff|--unpowered|--new) ;; *) echo 'usage: check-hwkey.sh [status | restart | poweroff | --unpowered | --new]'; exit 1 ;; esac
S=/var/lib/glymur-hwkey
D=/sys/kernel/debug/glymur-hwkey
OUT="/var/log/glymur/hwkey-$(date +%Y%m%dT%H%M%S)-${MODE#--}.txt"
umask 077
mkdir -p /var/log/glymur "$S"
exec > >(tee "$OUT") 2>&1
T=$(mktemp -d)
cleanup() { rmmod glymur_hwkey 2>/dev/null; rm -rf "$T"; sync; }
trap cleanup EXIT
sect() { printf '\n==== %s\n' "$*"; }
val() { awk -v k="$2" '$1 == k {print $2}' "$1"; }
# generate FILE / derive BLOB RESULT
generate() { cat "$D/generate" > "$1" 2>"$T/err"; local r=$?; echo "generate: exit $r, $(stat -c %s "$1") bytes $(cat "$T/err")"; return "$r"; }
derive() {
    cat "$1" > "$D/derive" && cat "$D/derive" > "$2" || { echo "derive file failed"; return 1; }
    sed 's/^/    /' "$2"
    [ "$(val "$2" derive)" = 0 ] && [ "$(val "$2" secret_zero)" = 0 ]
}
klog() { sect "kernel log"; journalctl -k -b --no-pager -o short-monotonic | grep -iE 'hwkey|qcom-ice|qcom_scm|SHM Bridge|SError|Internal error' | tail -40; }

sect "system"
uname -r; date; echo "boot $(cut -c1-8 /proc/sys/kernel/random/boot_id), up $(cut -d. -f1 /proc/uptime) s"
K="$HERE/glymur_hwkey.ko"
[ -f "$K" ] || { echo "no $K"; exit 1; }
[ "$(modinfo -F vermagic "$K" | cut -d' ' -f1)" = "$(uname -r)" ] || { echo "$K is for another kernel"; exit 1; }
rmmod glymur_hwkey 2>/dev/null
if [ "$MODE" = --unpowered ]; then insmod "$K" allow_unpowered=1; else insmod "$K"; fi || { echo 'module did not load'; klog; exit 1; }
cat "$D/power"
grep -E 'gcc_ufs_phy|1d88000' /sys/kernel/debug/pm_genpd/pm_genpd_summary 2>/dev/null
if [ "$MODE" = status ]; then
    sect "key manager status"
    [ -e "$D/status" ] || { echo "$K is too old for this"; exit 1; }
    echo 'if this is the last line, reading the registers hung the laptop'; sync; sleep 2
    cat "$D/status" | tee "$T/st"
    v=$(val "$T/st" hwkm_status)
    [ -n "$v" ] || { echo 'RESULT: no status'; klog; exit 1; }
    miss=''
    # Bits as in the kernel's drivers/soc/qcom/ice.c, HWKM version 2
    for b in 0:key-table-cleared 1:boot-list-0 2:boot-list-1 7:crypto-self-test 9:self-test; do
        if [ $(( (v >> ${b%%:*}) & 1 )) = 1 ]; then echo "  done:     ${b#*:}"; else echo "  NOT done: ${b#*:}"; miss=1; fi
    done
    if [ "$v" = 0xffffffff ]; then echo 'RESULT: the block does not answer (all ones)'
    elif [ -n "$miss" ]; then echo 'RESULT: the key manager never finished starting: "generate" cannot work'
    else echo 'RESULT: the key manager has started; the hang has another cause'; fi
    klog; echo; echo "Saved to $OUT"; exit 0
fi
if grep -q 'hwkm_mode 1' "$D/power"; then echo 'HWKM mode: setting ICE up first'; echo enable > "$D/power"; fi

if [ "$MODE" = first ] && [ -s "$S/lt.bin" ]; then
    echo "There is a key from an earlier run ($S). Use restart, poweroff or --new."; exit 1
fi

case "$MODE" in
first|--new)
    rm -f "$S/lt.bin" "$S/secret.sha256" "$S/boot"
    sect "1. generate a key"
    if ! generate "$T/lt1"; then
        echo '-- again after the ICE setup a storage driver does'
        echo enable > "$D/power"
        generate "$T/lt1" || { echo 'RESULT: no key could be generated in this mode'; klog; exit 1; }
    fi
    sect "2. prepare and derive"
    derive "$T/lt1" "$T/r1" || { echo 'RESULT: generate works, prepare or derive does not'; klog; exit 1; }
    sect "3. the same again from the same long-term blob"
    derive "$T/lt1" "$T/r2"
    a=$(val "$T/r1" secret_sha256); b=$(val "$T/r2" secret_sha256)
    [ "$a" = "$b" ] && echo 'PASS: same secret' || { echo 'FAIL: another secret'; bad=1; }
    [ "$(val "$T/r1" ephemeral_sha256)" = "$(val "$T/r2" ephemeral_sha256)" ] && echo 'note: the ephemeral blob is the same too' || echo 'note: the ephemeral blob differs'
    sect "4. a second key"
    generate "$T/lt2" && derive "$T/lt2" "$T/r3"
    c=$(val "$T/r3" secret_sha256 2>/dev/null)
    [ -n "$c" ] && [ "$c" != "$a" ] && ! cmp -s "$T/lt1" "$T/lt2" && echo 'PASS: another blob and another secret' || { echo 'FAIL: not a different key'; bad=1; }
    sect "5. a blob with one bit flipped"
    n=$(stat -c %s "$T/lt1")
    for i in 0 $((n / 2)) $((n - 1)); do
        python3 -c 'import sys; b=bytearray(open(sys.argv[1],"rb").read()); b[int(sys.argv[3])]^=1; open(sys.argv[2],"wb").write(b)' "$T/lt1" "$T/flip" "$i"
        echo "byte $i:"
        if derive "$T/flip" "$T/r4"; then echo 'FAIL: accepted'; bad=1; else echo 'PASS: refused'; fi
    done
    cp "$T/lt1" "$S/lt.bin"; echo "$a" > "$S/secret.sha256"; cat /proc/sys/kernel/random/boot_id > "$S/boot"; sync
    echo; [ "${bad:-0}" = 0 ] && echo 'RESULT: hardware-wrapped keys work in this boot' || echo 'RESULT: the calls answer, but not as expected (above)'
    echo 'Next: restart, then run: sudo bash check-hwkey.sh restart'
    ;;
restart|poweroff)
    [ -s "$S/lt.bin" ] && [ -s "$S/secret.sha256" ] || { echo 'no key from a first run'; exit 1; }
    [ "$(cat "$S/boot")" != "$(cat /proc/sys/kernel/random/boot_id)" ] || { echo 'still the boot of the first run: restart or power off first'; exit 1; }
    sect "the saved key after a $MODE"
    derive "$S/lt.bin" "$T/r1"; ok=$?
    if [ "$ok" -eq 0 ] && [ "$(val "$T/r1" secret_sha256)" = "$(cat "$S/secret.sha256")" ]; then
        echo "RESULT: same secret after a $MODE"
    elif [ "$ok" -eq 0 ]; then echo "RESULT: ANOTHER secret after a $MODE"
    else echo "RESULT: the saved key is refused after a $MODE"; fi
    [ "$MODE" = restart ] && echo 'Next: shut down, wait 30 s, start, then run: sudo bash check-hwkey.sh poweroff'
    ;;
--unpowered)
    [ -s "$S/lt.bin" ] || { echo 'no key from a first run'; exit 1; }
    want=$(cat "$S/secret.sha256")
    for step in clocks-off domain-off; do
        sect "$step"
        echo "about to turn ICE's $step and call the firmware; if this is the last line, the machine hung here"; sync; sleep 2
        echo "$step" > "$D/power" || { echo "could not switch"; break; }
        cat "$D/power"; grep -E 'gcc_ufs_phy|1d88000' /sys/kernel/debug/pm_genpd/pm_genpd_summary 2>/dev/null; sync; sleep 1
        generate "$T/lt3"; sync
        if derive "$S/lt.bin" "$T/r1" && [ "$(val "$T/r1" secret_sha256)" = "$want" ]; then
            echo "RESULT: works with $step, same secret"
        else echo "RESULT: does not work with $step"; fi
        sync
    done
    echo on > "$D/power"; cat "$D/power"
    ;;
esac
klog
echo; echo "Saved to $OUT"
