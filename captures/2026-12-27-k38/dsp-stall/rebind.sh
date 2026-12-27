#!/bin/bash
# It resets the laptop: kept as a record only.
exit 1
exec > /var/log/glymur/adsp-restart/rebind.txt 2>&1
P=/sys/bus/platform; s() { echo "$(cut -d' ' -f1 /proc/uptime) $*"; sync; }
declare -A V; L="sound 6c80000.soundwire 6a80000.soundwire 7630000.soundwire 6c90000.codec 6cb0000.codec 6a90000.codec 6a70000.codec 7660000.codec 7760000.pinctrl"
for d in $L; do [ -e $P/devices/$d/driver ] && V[$d]=$(basename $(readlink $P/devices/$d/driver)); done
for d in $L; do [ -e $P/devices/$d/driver ] || continue; s "unbind $d (${V[$d]})"; echo $d > $P/drivers/${V[$d]}/unbind; done; sleep 1
for d in 7760000.pinctrl 7660000.codec 6c90000.codec 6cb0000.codec 6a90000.codec 6a70000.codec 6c80000.soundwire 6a80000.soundwire 7630000.soundwire sound; do [ -n "${V[$d]}" ] && [ ! -e $P/devices/$d/driver ] && { s "bind $d"; echo $d > $P/drivers/${V[$d]}/bind; }; done
sleep 6; s end; cat /proc/asound/cards; cat /sys/kernel/debug/devices_deferred
