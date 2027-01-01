#!/usr/bin/env bash
# Sends single SCMI commands through the kernel's SCMI raw mode (debugfs) to
# find out why the test device tree, without arm,no-completion-irq, times out
# on the performance protocol (notes/docs/runbook-results-27-2026-12-15.md, B2).
# Each command goes once with the mailbox interrupt and once polled, with the
# CPUCP mailbox interrupt counts before and after. Read-only commands only
# (PROTOCOL_VERSION, PROTOCOL_ATTRIBUTES).
#   bash check-scmi-raw.sh          best on the test tree ("Ubuntu on SSD: test device tree")
# Writes ~/scmi-raw-<time>.txt.
set -u
OUT="$HOME/scmi-raw-$(date +%Y%m%dT%H%M%S).txt"
exec > >(tee "$OUT") 2>&1
[ "$(id -u)" -ne 0 ] || { echo 'run as your normal user' >&2; exit 1; }
sudo -v || exit 1
step() { printf '\n=== %s\n' "$*"; }
D=/sys/kernel/debug/scmi
klog_mark() { sudo journalctl -k -b --no-pager -o short-monotonic | wc -l; }
klog_since() { sudo journalctl -k -b --no-pager -o short-monotonic | tail -n +"$(( $1 + 1 ))"; }
irqs() { grep cpucp /proc/interrupts | awk '{s=0; for (i=2;i<=NF;i++) if ($i ~ /^[0-9]+$/) s+=$i; else break; printf "irq%s%d ", $1, s}'; }

# send <file> <header> [payload hex]: write one SCMI message, wait 1 s for the reply.
send() {
    sudo python3 - "$@" <<'PY'
import os, select, struct, sys, time
path, hdr = sys.argv[1], int(sys.argv[2], 0)
payload = bytes.fromhex(sys.argv[3]) if len(sys.argv) > 3 else b''
fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
t0 = time.monotonic()
try:
    os.write(fd, struct.pack('<I', hdr) + payload)
except OSError as e:
    print(f'write failed: {e}')
    sys.exit(2)
p = select.poll()
p.register(fd, select.POLLIN)
if not p.poll(1000):
    print('no reply within 1000 ms')
    sys.exit(1)
ms = (time.monotonic() - t0) * 1000
data = b''
while True:
    try:
        chunk = os.read(fd, 256)
    except BlockingIOError:
        break
    if not chunk:
        break
    data += chunk
n = len(data) // 4
w = struct.unpack('<%dI' % n, data[:n * 4])
status = struct.unpack('<i', struct.pack('<I', w[1]))[0] if n > 1 else None
print(f'reply after {ms:.1f} ms, status {status}: ' + ' '.join(f'{x:08x}' for x in w))
PY
}

# test <instance> <label> <protocol> <msg id> <token>
test_msg() {
    local n=$1 label=$2 proto=$3 msg=$4 tok=$5 mode before after
    for mode in message message_poll; do
        sudo test -e "$D/$n/raw/$mode" || { echo "$label $mode: no such file"; continue; }
        before=$(irqs)
        printf '%-28s %-13s ' "$label" "$mode"
        send "$D/$n/raw/$mode" $(( (tok << 18) | (proto << 10) | msg ))
        after=$(irqs)
        echo "    cpucp irqs before: $before"
        echo "    cpucp irqs after:  $after"
        tok=$(( tok + 1 ))
    done
}

errors() {
    sudo python3 - "$D/$1/raw/errors" <<'PY'
import os, struct, sys
fd = os.open(sys.argv[1], os.O_RDONLY | os.O_NONBLOCK)
k = 0
while True:
    try:
        data = os.read(fd, 256)
    except BlockingIOError:
        break
    if not data:
        continue
    k += 1
    n = len(data) // 4
    print('  late/unexpected: ' + ' '.join(f'{x:08x}' for x in struct.unpack('<%dI' % n, data[:n * 4])))
print(f'  {k} message(s) in errors')
PY
}

step "kernel and device tree"
uname -r
tr -d '\0' </proc/device-tree/model; echo
printf 'arm,no-completion-irq: %s\n' "$( [ -e /proc/device-tree/firmware/scmi/arm,no-completion-irq ] && echo set || echo absent)"
ls /sys/devices/system/cpu/cpufreq/ 2>/dev/null | tr '\n' ' '; echo
lsmod | grep -E '^(qcom_cpucp_mbox|scmi_cpufreq|scmi_perf_domain) ' || true
printf 'irqbalance: %s\n' "$(systemctl is-active irqbalance 2>/dev/null)"

step "SCMI instances"
sudo test -d "$D" || { echo "no $D: debugfs or SCMI raw mode missing"; exit 1; }
for i in $(sudo ls "$D"); do
    printf '%s name=%s type=%s timeout_ms=%s raw: %s\n' "$i" \
        "$(sudo cat "$D/$i/instance_name" 2>/dev/null)" \
        "$(sudo cat "$D/$i/transport/type" 2>/dev/null)" \
        "$(sudo cat "$D/$i/transport/max_rx_timeout_ms" 2>/dev/null)" \
        "$(sudo ls "$D/$i/raw" 2>/dev/null | tr '\n' ' ')"
    if sudo test -d "$D/$i/transport/counters"; then
        for c in $(sudo ls "$D/$i/transport/counters"); do
            v=$(sudo cat "$D/$i/transport/counters/$c" 2>/dev/null)
            [ "$v" != 0 ] && printf '    %s=%s\n' "$c" "$v"
        done
    fi
done

step "CPUCP mailbox interrupts"
grep -E 'CPU0|cpucp' /proc/interrupts | cut -c1-200
for n in $(awk '/cpucp/ {sub(":", "", $1); print $1}' /proc/interrupts); do
    printf 'irq %s affinity=%s effective=%s\n' "$n" "$(cat /proc/irq/$n/smp_affinity_list)" \
        "$(cat /proc/irq/$n/effective_affinity_list 2>/dev/null)"
done

m=$(klog_mark)
step "single commands (reply within 30 ms = the interrupt or the poll worked)"
for i in $(sudo ls "$D"); do
    sudo sh -c "echo 1 > $D/$i/raw/reset" 2>/dev/null
    echo "-- instance $i"
    test_msg "$i" "base PROTOCOL_VERSION" 0x10 0 $(( 100 + i * 100 ))
    test_msg "$i" "perf PROTOCOL_VERSION" 0x13 0 $(( 110 + i * 100 ))
    test_msg "$i" "perf PROTOCOL_ATTRIBUTES" 0x13 1 $(( 120 + i * 100 ))
    sleep 0.2
    errors "$i"
done

irq0=$(awk '/cpucp/ {sub(":", "", $1); print $1; exit}' /proc/interrupts)
if [ -n "$irq0" ]; then
    step "again with the first mailbox interrupt ($irq0) pinned to CPU 0"
    old=$(cat /proc/irq/$irq0/smp_affinity_list)
    echo 0 | sudo tee /proc/irq/$irq0/smp_affinity_list >/dev/null
    echo "effective now: $(cat /proc/irq/$irq0/effective_affinity_list 2>/dev/null)"
    test_msg 0 "base PROTOCOL_VERSION" 0x10 0 300
    test_msg 0 "perf PROTOCOL_VERSION" 0x13 0 310
    sleep 0.2
    errors 0
    echo "$old" | sudo tee /proc/irq/$irq0/smp_affinity_list >/dev/null
fi

if ! ls -d /sys/devices/system/cpu/cpufreq/policy* >/dev/null 2>&1; then
    step "reload scmi_perf_domain and scmi_cpufreq (no cpufreq policy yet)"
    sudo modprobe -r scmi_cpufreq scmi_perf_domain
    sudo modprobe scmi_perf_domain
    sudo modprobe scmi_cpufreq
    sleep 1
    ls /sys/devices/system/cpu/cpufreq/ | tr '\n' ' '; echo
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        [ -e "$p" ] && printf '%s driver=%s cur=%s max=%s\n' "${p##*/}" "$(cat "$p/scaling_driver")" \
            "$(cat "$p/scaling_cur_freq")" "$(cat "$p/cpuinfo_max_freq")"
    done
fi

step "kernel log during this run"
klog_since "$m" | grep -iE 'scmi|cpucp|mbox|timed out' | head -40
echo "(no lines above = nothing logged)"

step "done"
echo "saved $OUT"
