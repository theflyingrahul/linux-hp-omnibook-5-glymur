#!/bin/bash
# practice sleeps with a pause of about 5 s, one sound profile after the other
D=/var/tmp/glymur-ab; T=/usr/share/alsa/ucm2/HP/OmniBook-5-16-bf1xxx/HiFi.conf; P=/sys/power; Q=/sys/module/suspend/parameters/pm_test_delay
exec > >(tee -a /var/log/glymur/profile-ab-$(date +%Y%m%dT%H%M%S).txt) 2>&1
u() { timeout 15 sudo -u user XDG_RUNTIME_DIR=/run/user/1000 "$@"; }
stall() { journalctl -k -b --no-pager -o cat | grep -qE 'qcom-(apm|prm) .*CMD timeout'; }
wifi() { local i; for i in $(seq 40); do [ "$(nmcli -g GENERAL.STATE device show wlo1 | cut -d' ' -f1)" = 100 ] && ping -c1 -W2 -q "$(ip route show default dev wlo1 | awk '{print $3; exit}')" >/dev/null 2>&1 && return; sleep .5; done; return 1; }
end() { echo none > $P/pm_test; echo "$W" > $Q; echo "$M" > $P/mem_sleep; install -m 644 $D/full.conf $T; sync; }
W=$(cat $Q); M=$(sed -n 's/.*\[\(.*\)\].*/\1/p' $P/mem_sleep); trap end EXIT; trap 'exit 1' INT TERM
stall && { echo 'DSP already dead'; exit 1; }
echo 1 > $Q; echo s2idle > $P/mem_sleep
for arm in "$@"; do
    install -m 644 $D/$arm.conf $T; u wpctl set-mute @DEFAULT_AUDIO_SINK@ 1; u systemctl --user restart wireplumber; sleep 8
    u wpctl set-mute @DEFAULT_AUDIO_SINK@ 1
    echo "== $arm: $(u wpctl status | sed -n '/Sinks:/,/Filters/p' | grep -c 'vol:') devices, $(u wpctl get-volume @DEFAULT_AUDIO_SINK@)"
    b=$(date +%s); n=0
    for r in 1 2 3 4; do for gap in 4.6 4.9 5.0 5.1 5.2 5.4; do
        n=$((n+1)); wifi || { echo "round $n: no Wi-Fi, stopped"; exit 1; }
        logger -t profile-ab "$arm $n, gap $gap"; sync
        echo platform > $P/pm_test; echo mem > $P/state; rc=$?; echo none > $P/pm_test; t=$(date +%s%N)
        [ $rc = 0 ] || echo "round $n refused"
        wifi; w=$(awk -v g=$gap -v a=$t -v b=$(date +%s%N) 'BEGIN {x = g - (b - a) / 1e9; if (x < 0) x = 0; print x}'); sleep "$w"
        stall && { echo "$arm: STALL at round $n (gap $gap)"; journalctl -k -b --no-pager -o short-monotonic | grep -m3 'CMD timeout'; exit 2; }
    done; done
    sleep 6; stall && { echo "$arm: STALL after the last round"; exit 2; }
    echo "$arm: no stall in $n rounds; lost sink $(journalctl -b --since @$b --no-pager | grep -c 'Unable to get default sink'), headset bus stops $(journalctl -k -b --since @$b --no-pager | grep -c '7630000.soundwire: link failed'), refused $(journalctl -k -b --since @$b --no-pager | grep -c 'refusing to freeze')"
done
