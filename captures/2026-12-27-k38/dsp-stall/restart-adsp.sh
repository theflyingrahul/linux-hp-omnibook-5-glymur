#!/bin/bash
L=/var/log/glymur/adsp-restart; mkdir -p $L; chmod 700 $L; exec >> $L/steps.txt 2>&1
R=/sys/class/remoteproc/remoteproc1; D=/sys/kernel/debug/remoteproc/remoteproc1
s() { echo "$(cut -d' ' -f1 /proc/uptime) $*"; sync $L/steps.txt; }
[ "$(cat $R/name)" = adsp ] || { s 'not the adsp'; exit 1; }
fuser /dev/snd/pcm* 2>/dev/null && { s 'sound in use'; exit 1; }
journalctl -kf -o short-monotonic -n0 > $L/kernel.txt & J=$!
( while sleep 0.5; do sync $L/kernel.txt; done ) & K=$!
echo enabled > $D/coredump; s "coredump $(cat $D/coredump), recovery $(cat $D/recovery), state $(cat $R/state)"; sync
s 'crash request'; echo 1 > $D/crash; s 'request sent'
for i in $(seq 90); do
    st=$(cat $R/state); [ "$st" = "$o" ] || { s "state $st"; o=$st; }
    for c in /sys/class/devcoredump/devcd*; do [ -e "$c/data" ] && [ -z "$got" ] && { s "dump $c"; timeout 60 cat "$c/data" > $L/adsp.elf; got=1; s "saved $(stat -c %s $L/adsp.elf) bytes"; echo 1 > "$c/data"; }; done
    sleep 0.5
done
echo disabled > $D/coredump; s "end: state $(cat $R/state), dump ${got:-none}"; ls /sys/bus/aprbus/devices; cat /proc/asound/cards
kill $J $K; sync
