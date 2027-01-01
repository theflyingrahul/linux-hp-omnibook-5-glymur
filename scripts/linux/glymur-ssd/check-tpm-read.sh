#!/usr/bin/env bash
set -u

# A read-only look at the firmware TPM, one stage at a time, with
# glymur_tpm_read.ko (scripts/linux/glymur-tpm-read/) next to this script.
# It can only send GetCapability and PCR_Read. No clear, no NV write, no key,
# no authorization, and no TPM device for other programs to use.
# Asks one question, before anything is sent. notes/docs/tpm-2026-12-24.md. Have the BitLocker recovery key at hand, not only on
# this laptop, and start Windows afterwards.
#   sudo bash check-tpm-read.sh

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
K="$HERE/glymur_tpm_read.ko"
[ -f "$K" ] || { echo "no $K"; exit 1; }
[ "$(modinfo -F vermagic "$K" | cut -d' ' -f1)" = "$(uname -r)" ] || { echo "$K is for another kernel"; exit 1; }
[ -t 0 ] || { echo 'run it in a terminal: it asks before it sends anything'; exit 1; }
if [ -e /dev/tpm0 ]; then echo 'a TPM device exists already; this test is not meant for that'; exit 1; fi
if journalctl -k -b --no-pager | grep -q 'glymur_tpm_read: .*FAILED'; then
    echo 'a stage already failed in this boot. Send the log; do not try again before a restart.'; exit 1
fi

echo 'This sends five read-only commands (capabilities, PCRs 0 to 7) to the TPM that'
echo 'BitLocker uses, after three checks. It stops by itself at the first surprise.'
read -r -p 'Do you have the BitLocker recovery key somewhere other than this laptop? [yes/no] ' a
[ "$a" = yes ] || { echo 'Stopped. Nothing was sent.'; exit 1; }

OUT="/var/log/glymur/tpm-read-$(date +%Y%m%dT%H%M%S).txt"
umask 077
mkdir -p /var/log/glymur
say() { echo "$*" | tee -a "$OUT"; }
say "$(uname -r), $(date), up $(cut -d. -f1 /proc/uptime) s"
grep -i '81d[0-9a-f]*-' /proc/iomem | tee -a "$OUT"

stage() {
    local mark="stage $1 starts $$" log
    say ""; say "==== stage $1: $2"
    echo "check-tpm-read: $mark" > /dev/kmsg; journalctl --sync 2>/dev/null; sync
    insmod "$K" stage="$1" 2>/dev/null
    sleep 1; journalctl --sync 2>/dev/null
    # From the kernel itself: on 2026-12-25 the journal did not have the lines
    # yet, and a stage that had passed was taken for a failure.
    log=$(dmesg | sed -n "/$mark/,\$p" | grep -vF "$mark")
    echo "$log" | tee -a "$OUT"; sync
    echo "$log" | grep -qE 'WARNING:|Internal error|SError' && { say 'The kernel reported a fault.'; return 1; }
    echo "$log" | grep -q "glymur_tpm_read: stage $1: done"
}
stop() { say ""; say "RESULT: stopped at stage $1. Nothing after it was sent. Restart before anything else, then start Windows once."; say "Saved to $OUT"; exit 1; }

stage 1 'is the app there' || stop 1
stage 2 'its version and the address of its window' || stop 2
stage 3 'the header of the window' || stop 3

stage 4 'read-only TPM commands' || stop 4

# The variable properties were read first and last: did the lockout state move?
for p in 0x200:owner,endorsement,lockout_auth_state 0x20e:lockout_counter; do
    v=$(grep -oE "property ${p%%:*} = 0x[0-9a-f]+" "$OUT" | awk '{print $4}' | tr '\n' ' ')
    set -- $v
    if [ $# -eq 2 ] && [ "$1" = "$2" ]; then say "${p#*:}: $1, unchanged"; else say "${p#*:}: ${v:-not read} CHECK THIS"; fi
done
say ""; say 'RESULT: the TPM answers read-only commands from Linux'
say 'Now restart, start Windows once, and note whether it asks for the recovery key.'
say "Saved to $OUT"
