#!/usr/bin/env bash
set -u

# RTC report (kernel -29 on): the PMK8850 RTC (rtc-pm8xxx) with its offset
# in Qualcomm's RTCInfo UEFI variable, as on HP's EliteBook X G2q. See
# README.md and notes/docs/rtc-2026-12-16.md.
#   sudo bash check-rtc.sh          read-only
#   sudo bash check-rtc.sh --set    once NTP is synchronised: write the
#                                   system time to rtc0, then RTCInfo again
# hwclock is in util-linux-extra, which Ubuntu 26.04 does not install, so
# --set falls back to the RTC_SET_TIME ioctl. The kernel also writes rtc0
# every 11 minutes while chrony's rtcsync is on (CONFIG_RTC_SYSTOHC).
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
grep -hs '^rtcsync' /etc/chrony/chrony.conf /etc/chrony/conf.d/*.conf \
    && echo '  chrony rtcsync on: the kernel writes rtc0 every 11 minutes once synchronised' \
    || echo '  chrony rtcsync not found'

if [ "$SET" = 1 ]; then
    sect "set the RTC from the system clock"
    if [ "$(timedatectl show -p NTPSynchronized --value)" != yes ]; then
        echo 'NTP is not synchronised: not setting the RTC'
    else
        if command -v hwclock >/dev/null; then
            hwclock --systohc --utc --rtc=/dev/rtc0 && hwclock --show --utc --rtc=/dev/rtc0
        else
            python3 - <<'PY'
import fcntl, os, struct, time
RTC_SET_TIME = 0x4024700a
t = time.time()
time.sleep(1 - (t % 1))
g = time.gmtime(time.time())
fd = os.open("/dev/rtc0", os.O_RDONLY)
fcntl.ioctl(fd, RTC_SET_TIME, struct.pack("9i", g.tm_sec, g.tm_min, g.tm_hour,
            g.tm_mday, g.tm_mon - 1, g.tm_year - 1900, 0, 0, 0))
os.close(fd)
print("rtc0 set to %s UTC (RTC_SET_TIME)" % time.strftime("%F %T", g))
PY
        fi
        echo "rtc0 - system = $(( $(cat /sys/class/rtc/rtc0/since_epoch) - $(date +%s) )) s"
        rtcinfo
        echo '(an offset change under 30 s is written at shutdown)'
    fi
fi
echo "log: $OUT"
