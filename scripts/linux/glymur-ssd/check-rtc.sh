#!/usr/bin/env bash
set -u

# RTC report (kernel -29 on): the PMK8850 RTC (rtc-pm8xxx) with its offset
# in Qualcomm's RTCInfo UEFI variable, as on HP's EliteBook X G2q. See
# README.md and docs/rtc-2026-12-16.md.
#   sudo bash check-rtc.sh          read-only
#   sudo bash check-rtc.sh --set    once NTP is synchronised: hwclock
#                                   --systohc, then RTCInfo again
# rtc-pm8xxx never writes the PMIC counter here: setting the time changes
# only the offset in RTCInfo (at once if it moves by 30 s or more, else at
# shutdown, to spare the flash).

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
SET=0
[ "${1:-}" = --set ] && SET=1
OUT="/var/log/glymur/rtc-test-$(date +%Y%m%dT%H%M%S).txt"
mkdir -p /var/log/glymur
exec > >(tee "$OUT") 2>&1
sect() { printf '\n==== %s\n' "$*"; }
V=/sys/firmware/efi/efivars/RTCInfo-882f8c2b-9646-435f-8de5-f208ff80c1bd
GPS=315964800

rtcinfo() {
    if [ ! -e "$V" ]; then
        echo 'RTCInfo: missing (install-from-usb.sh creates it)'
        return
    fi
    local hex
    hex=$(od -An -tx1 -v "$V" | tr -d ' \n')
    echo "RTCInfo: $(od -An -tx1 -v "$V" | tr -s ' ') (attributes, then 12 bytes)"
    python3 - "$hex" "$GPS" <<'PY'
import sys, datetime as dt
b = bytes.fromhex(sys.argv[1])[4:]
gps = int.from_bytes(b[0:4], "little")
unix = gps + int(sys.argv[2])
print("  offset %d s GPS = %d s Unix (counter 0 = %s UTC); last 8 bytes %s"
      % (gps, unix, dt.datetime.fromtimestamp(unix, dt.timezone.utc)
         .strftime("%F %T"), b[4:].hex()))
PY
}

sect "devices"
for r in /sys/class/rtc/rtc*; do
    [ -e "$r" ] || { echo 'no RTC device'; break; }
    drv=$(basename "$(readlink -f "$r/device/driver")" 2>/dev/null)
    printf '%s: name=%s driver=%s hctosys=%s\n' "${r##*/}" "$(cat "$r/name")" \
        "$drv" "$(cat "$r/hctosys" 2>/dev/null)"
done
journalctl -k -b --no-pager | grep -iE 'rtc|pm8xxx' | grep -viE 'pcie' | tail -15
systemctl status 'glymur-rtc-hctosys@*' --no-pager 2>&1 | grep -vE '^\s*$' | tail -8

sect "RTCInfo"
rtcinfo

sect "time"
R=/sys/class/rtc/rtc0
if [ -r "$R/since_epoch" ]; then
    rtc_s=$(cat "$R/since_epoch")
    now=$(date +%s)
    echo "rtc0    $(cat "$R/date") $(cat "$R/time") UTC (since_epoch $rtc_s)"
    echo "system  $(date -u '+%F %T') UTC, $(date '+%F %T %Z')"
    echo "rtc0 - system = $(( rtc_s - now )) s"
else
    echo 'rtc0 cannot be read'
fi
timedatectl 2>&1 | sed 's/^/  /'

if [ "$SET" = 1 ]; then
    sect "set the RTC from the system clock"
    if [ "$(timedatectl show -p NTPSynchronized --value)" != yes ]; then
        echo 'NTP is not synchronised: not setting the RTC'
    else
        hwclock --systohc --utc --rtc=/dev/rtc0 && hwclock --show --utc --rtc=/dev/rtc0
        rtcinfo
        echo '(an offset change under 30 s is written at shutdown)'
    fi
fi
echo "log: $OUT"
