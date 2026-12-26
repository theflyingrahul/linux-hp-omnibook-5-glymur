#!/usr/bin/env bash
set -u

# Battery power by what is plugged in. No root. On battery:
#   bash check-power-devices.sh [SECONDS]     default 180
# Plug in one device, wait 30 s, plug in the next. The battery's reading lags,
# so the first 14 s after each change are left out. Keeps the screen from
# dimming meanwhile. Ctrl+C ends it early, with the table.

SECS=${1:-180}
case "$SECS" in ''|*[!0-9]*) echo 'usage: check-power-devices.sh [SECONDS]' >&2; exit 1 ;; esac
BAT=/sys/class/power_supply/qcom-battmgr-bat
[ "$(cat $BAT/status)" = Discharging ] || { echo 'unplug the charger first'; exit 1; }
if [ -z "${POWER_INHIBITED:-}" ] && command -v gnome-session-inhibit >/dev/null; then
    export POWER_INHIBITED=1
    exec gnome-session-inhibit --inhibit idle --reason 'power measurement' bash "${BASH_SOURCE[0]}" "$SECS"
fi
devices() { lsusb | grep -v 'root hub\|HP True Vision' | cut -d' ' -f7- | sort | paste -sd+ | sed 's/^$/nothing/'; }
OUT=~/power-devices-$(date +%Y%m%dT%H%M%S).txt
exec > >(trap "" INT; tee -i "$OUT") 2>&1
T=$(mktemp); trap 'rm -f "$T"' EXIT
STOP=0; trap 'STOP=1' INT
last='' since=0 end=$((SECONDS + SECS))
while [ "$STOP" = 0 ] && [ "$SECONDS" -lt "$end" ]; do
    now="$(devices), brightness $(cat /sys/class/backlight/*/brightness | head -1)"
    if [ "$now" != "$last" ]; then echo "$(date +%T) $now"; last=$now since=$SECONDS; fi
    [ $((SECONDS - since)) -ge 14 ] && printf '%s\t%s\n' "$(cat $BAT/power_now)" "$now" >> "$T"
    sleep 2
done
echo; echo "saved to $OUT"; echo '  mean    min    max  readings'
awk -F'\t' '{v = -$1 / 1e6; if (!($2 in n)) {o[++k] = $2; lo[$2] = v; hi[$2] = v}
    n[$2]++; s[$2] += v; if (v < lo[$2]) lo[$2] = v; if (v > hi[$2]) hi[$2] = v}
    END {for (i = 1; i <= k; i++) printf "%5.1f W %5.1f  %5.1f  %4d  %s\n", s[o[i]] / n[o[i]], lo[o[i]], hi[o[i]], n[o[i]], o[i]}' "$T"
