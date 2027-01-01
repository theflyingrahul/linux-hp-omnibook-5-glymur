#!/usr/bin/env bash
set -u

# Iris video decoder/encoder report, test device tree (kernel -15 on).
# Decodes a generated H.264 clip with the hardware decoder through
# ffmpeg's V4L2 stateful decoder, and the same clip in software for
# comparison. See README.md.
# --diag (kernel -17, glymur-bringup/0003): reloads qcom_iris with one video
# core powered for each trial and decodes a short clip with each pipe and
# core ID setting, logging what the firmware answers
# (notes/docs/video-iris-fuse-2026-10-23.md).
# --mahua (kernel -19, glymur-bringup/0004): the same with what Windows does
# on Mahua (notes/docs/video-iris-windows-2026-11-06.md): one core on vcodec 0's
# power domain, HFI core ID 2, hardware core 1's register bits, and the
# wrapper power control released; each trial leaves one of these out.
# From -26 the trial without the hardware core's bits is gone: on -26 the
# firmware failed to boot in it and the apps SMMU deadlocked until a
# reboot (2026-11-22). The trials also stop at the first boot failure or
# SMMU fault.
# --core-id N (qcom_iris.diag_core_id, glymur-bringup/0003): one short decode
# with N as the core number, compared with the software decode frame by
# frame, then one encode if that worked. For experiments only: on this chip the
# firmware most likely refuses every odd number, and 2 hangs
# (notes/docs/video-iris-firmware-2026-12-24.md). It can hang the video core: use a
# fresh boot with your work saved, and reboot if it fails.
# --late-core [N] (kernel -34, glymur-bringup/0010): two trials that
# hold core ID 2 only while a port starts and ID 4 otherwise, to get video
# core 0 past the firmware's check. If decoding works, also HEVC, VP9 and an
# encode. Stops when the core hangs; after a reboot, N starts at trial N.
#   sudo bash check-video.sh [--diag | --mahua | --core-id N | --late-core [N]]

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
OUT="/var/log/glymur/video-test-$(date +%Y%m%dT%H%M%S).txt"
TMP=/tmp/glymur-video
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p /var/log/glymur "$TMP"
exec > >(tee "$OUT") 2>&1
sect() { printf '\n==== %s\n' "$*"; }

sect system
uname -r
tr -d '\0' < /sys/firmware/devicetree/base/model 2>/dev/null; echo
FW=/usr/lib/firmware/updates/qcom/glymur/hp/omnibook-5-16-bf1xxx/qcvss8480.mbn
ls -l "$FW" 2>&1 && sha256sum "$FW"

sect "kernel log: iris, videocc"
journalctl -k -b --no-pager | grep -iE 'iris|videocc|video-codec|aa00000|venus|vpu' | tail -60
lsmod | grep -E 'iris|videocc' || true

sect "V4L2 devices"
command -v v4l2-ctl >/dev/null || { echo 'v4l2-ctl missing: sudo apt install v4l-utils'; }
v4l2-ctl --list-devices 2>&1
for d in /dev/video*; do
    drv=$(v4l2-ctl -d "$d" --info 2>/dev/null | awk -F': ' '/Driver name/ {print $2}')
    [ "$drv" = iris_driver ] || [ "$drv" = iris ] || continue
    echo "-- $d ($drv)"
    v4l2-ctl -d "$d" --info --list-formats --list-formats-out 2>&1 | head -40
done

if [ "${1:-}" = --diag ]; then
    sect "diagnostics: one core, pipe and core ID trials"
    command -v ffmpeg >/dev/null || { echo 'ffmpeg missing: sudo apt install ffmpeg'; exit 1; }
    modinfo -p qcom_iris 2>/dev/null | grep -q diag_cores || { echo 'qcom_iris has no diag parameters (needs kernel -17)'; exit 1; }
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=1920x1080:rate=30 \
        -t 2 -c:v libx264 -pix_fmt yuv420p "$TMP/short.mp4"
    # pipes core_id: 0 = platform value / driver choice for pipes, -1 = driver choice, 0 = not sent for the core
    for t in "0 -1" "2 -1" "1 -1" "0 2" "2 2" "0 0" "2 0"; do
        set -- $t
        echo; echo "-- trial: diag_pipes=$1 diag_core_id=$2"
        modprobe -r qcom_iris 2>&1
        sleep 1
        modprobe qcom_iris diag_cores=1 diag_pipes="$1" diag_core_id="$2" 2>&1
        sleep 2
        # a module still in use (a video app open) keeps the old settings
        echo "loaded with: $(grep -H . /sys/module/qcom_iris/parameters/diag_* 2>/dev/null | sed 's#.*/##' | tr '\n' ' ')"
        since=$(date '+%Y-%m-%d %H:%M:%S')
        timeout 30 ffmpeg -nostdin -hide_banner -loglevel warning -c:v h264_v4l2m2m \
            -i "$TMP/short.mp4" -f null - 2>&1 | tail -4
        echo "ffmpeg exit: ${PIPESTATUS[0]}"
        journalctl -k --no-pager --since "$since" | grep -E 'diag:|not supported|fatal|power on failed|Oops' | sed 's/^.*qcom-iris [^ ]* //' | sort | uniq -c | head -12
    done
    modprobe -r qcom_iris 2>&1
    modprobe qcom_iris 2>&1
    echo "Saved to $OUT"
    exit 0
fi

if [ "${1:-}" = --core-id ]; then
    ID="${2:-}"
    case "$ID" in ''|*[!0-9]*) echo 'usage: check-video.sh --core-id N'; exit 1 ;; esac
    [ "$ID" = 2 ] && { echo 'core ID 2 is the core without power: it hangs. Not running it.'; exit 1; }
    P=/sys/module/qcom_iris/parameters/diag_core_id
    sect "one decode with core ID $ID"
    command -v ffmpeg >/dev/null || { echo 'ffmpeg missing: sudo apt install ffmpeg'; exit 1; }
    [ -w "$P" ] || { echo "no $P (needs the Iris driver)"; exit 1; }
    if journalctl -k -b --no-pager | grep -qE 'qcom-iris.*(failed to suspend|error booting up)|SMMU may be deadlocked'; then
        echo 'the video core already failed in this boot: reboot first'; exit 1
    fi
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=1280x720:rate=30 \
        -t 2 -c:v libx264 -pix_fmt yuv420p "$TMP/short.mp4"
    ffmpeg -nostdin -hide_banner -loglevel error -y -i "$TMP/short.mp4" -pix_fmt yuv420p -f framemd5 "$TMP/sw.md5"
    rm -f "$TMP/hw.md5" "$TMP/hw.mp4"
    since=$(date '+%Y-%m-%d %H:%M:%S')
    logger -t check-video "core ID $ID: decode starts"; journalctl --sync 2>/dev/null; sync
    echo "$ID" > "$P"
    timeout -k 5 20 ffmpeg -nostdin -hide_banner -loglevel warning -y -c:v h264_v4l2m2m \
        -i "$TMP/short.mp4" -pix_fmt yuv420p -f framemd5 "$TMP/hw.md5" 2>&1 | tail -6
    echo "ffmpeg exit: ${PIPESTATUS[0]} (0: done, 124 or 137: hung)"
    sums() { grep -v '^#' "$1" 2>/dev/null | awk -F', *' '{print $NF}'; }
    n=$(sums "$TMP/sw.md5" | wc -l); h=$(sums "$TMP/hw.md5" | wc -l)
    same=$(paste <(sums "$TMP/sw.md5") <(sums "$TMP/hw.md5") | awk '$1 == $2 && $1 != ""' | wc -l)
    echo "frames: software $n, hardware $h, identical $same"
    if [ "$n" -gt 0 ] && [ "$same" -eq "$n" ]; then
        echo 'RESULT: hardware decoding works with this core ID'
        sect "one encode with core ID $ID"
        timeout -k 5 20 ffmpeg -nostdin -hide_banner -loglevel warning -y -i "$TMP/short.mp4" \
            -pix_fmt nv12 -c:v h264_v4l2m2m -b:v 4M "$TMP/hw.mp4" 2>&1 | tail -6
        echo "ffmpeg exit: ${PIPESTATUS[0]}"
        echo "encoded frames that decode: $(ffmpeg -nostdin -loglevel error -i "$TMP/hw.mp4" -f framemd5 - 2>/dev/null | grep -vc '^#')"
    else
        echo 'RESULT: no correct hardware decode with this core ID; reboot before anything else with video'
    fi
    echo -1 > "$P"
    sect "kernel log of the test"
    journalctl -k --no-pager --since "$since" | grep -iE 'iris|VFW_|video|smmu|Oops' | sed 's/^.*kernel: //' | sort | uniq -c | sort -rn | head -40
    sync; echo "Saved to $OUT"
    exit 0
fi

if [ "${1:-}" = --late-core ]; then
    FIRST="${2:-1}"
    case "$FIRST" in 1|2) ;; *) echo 'usage: check-video.sh --late-core [1|2]'; exit 1 ;; esac
    P=/sys/module/qcom_iris/parameters
    LVL=/sys/kernel/debug/iris/fw_level
    TROUBLE='failed to suspend|error booting up|SMMU may be deadlocked|Unhandled context fault|Internal error|Oops'
    command -v ffmpeg >/dev/null || { echo 'ffmpeg missing: sudo apt install ffmpeg'; exit 1; }
    [ -w "$P/diag_start_core_id" ] || { echo "no $P/diag_start_core_id (needs kernel -34 or later)"; exit 1; }
    if journalctl -k -b --no-pager | grep -E 'iris|smmu|Oops|Internal error' | grep -qE "$TROUBLE"; then
        echo 'the video core already failed in this boot: reboot first'; exit 1
    fi
    sums() { grep -v '^#' "$1" 2>/dev/null | awk -F', *' '{print $NF}'; }
    # decode CODEC FILE: 0 all frames right, 1 wrong or failed, 2 hung
    # v4l2-ctl, not ffmpeg: iris sends an end-of-stream event with a format
    # change, and ffmpeg may stop on it before the first frame
    # (notes/docs/video-late-core-2026-12-25.md).
    decode() {
        local n h same rc dev fmt
        dev=$(v4l2-ctl --list-devices 2>/dev/null | awk '/^Iris Decoder/ {getline; print $1; exit}')
        [ -n "$dev" ] || { echo 'no Iris decoder device'; return 1; }
        case "$1" in h264) fmt=H264 ;; hevc) fmt=HEVC ;; vp9) fmt=VP90 ;; esac
        rm -f "$TMP/hw.nv12" "$TMP/in.hdr"; : > "$TMP/hw.nv12"
        ffmpeg -nostdin -hide_banner -loglevel error -y -i "$2" -pix_fmt nv12 -f rawvideo "$TMP/sw.nv12"
        python3 "$HERE/video-frames.py" pack "$1" "$2" "$TMP/in.hdr" || return 1
        logger -t check-video "$1 decode starts"; journalctl --sync 2>/dev/null; sync
        timeout -k 5 20 v4l2-ctl -d "$dev" --set-fmt-video-out=width=1280,height=720,pixelformat="$fmt" \
            --set-fmt-video=pixelformat=NV12 --stream-mmap --stream-out-mmap \
            --stream-from-hdr "$TMP/in.hdr" --stream-to "$TMP/hw.nv12" > "$TMP/dec.log" 2>&1
        rc=$?; tail -5 "$TMP/dec.log"
        read -r n h same < <(python3 "$HERE/video-frames.py" compare "$TMP/sw.nv12" "$TMP/hw.nv12" 1280 720)
        echo "$1: v4l2-ctl exit $rc; frames: software ${n:-0}, hardware ${h:-0} ($(stat -c %s "$TMP/hw.nv12") bytes), identical ${same:-0}"
        [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] && return 2
        [ "${n:-0}" -gt 0 ] && [ "${same:-0}" -eq "$n" ] && [ "$h" -eq "$n" ]
    }
    klog() {
        journalctl -k --no-pager -o cat --since "$1" | grep -iE 'iris|VFW_|video|smmu|Oops' | grep -vE 'Current cmd|FTB cmd|HFI_PROP_|internal buffer|IMAGE_V|BUILD_TIME' |
            sed 's/^qcom-iris [^ ]* //; s/^\(<VFW_[^>]*>\)/\1/' | awk '!c[$0]++ {o[++k]=$0} END {for (i=1; i<=k; i++) print c[o[i]], o[i]}' | head -200
    }
    reset_params() {
        [ -w "$P/diag_enc_arp_size" ] && echo 0 > "$P/diag_enc_arp_size"
        echo 0 > "$P/diag_start_core_id"; echo -1 > "$P/diag_core_id"; echo N > "$P/diag_partial_av1_only"
        [ -n "$OLDLVL" ] && echo "$OLDLVL" > "$LVL"
        echo 'file iris_hfi_gen2_response.c -p' > "$DYN" 2>/dev/null
    }
    OLDLVL=$(cat "$LVL" 2>/dev/null)
    [ -n "$OLDLVL" ] && echo 0x1c > "$LVL"
    DYN=/sys/kernel/debug/dynamic_debug/control
    echo 'file iris_hfi_gen2_response.c +p' > "$DYN" 2>/dev/null
    src="testsrc2=size=1280x720:rate=30"
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "$src" -t 2 -c:v libx264 -pix_fmt yuv420p "$TMP/short.h264"
    works=0; hung=0; i=0
    # core ID, ID while a port starts, partial-data buffer for AV1 only
    for t in "4 2 N" "4 2 Y"; do
        i=$((i + 1)); [ "$i" -lt "$FIRST" ] && continue
        set -- $t
        sect "trial $i: core ID $1, while starting $2 (0: the same), partial buffer AV1 only $3"
        echo "$1" > "$P/diag_core_id"; echo "$2" > "$P/diag_start_core_id"; echo "$3" > "$P/diag_partial_av1_only"
        since=$(date '+%Y-%m-%d %H:%M:%S')
        decode h264 "$TMP/short.h264"; r=$?
        sleep 3
        echo "-- kernel log"; klog "$since"
        [ "$r" -eq 0 ] && { works=1; break; }
        if [ "$r" -eq 2 ] || journalctl -k --no-pager --since "$since" | grep -E 'iris|smmu|Oops|Internal error' | grep -qE "$TROUBLE"; then
            hung=1; break
        fi
    done
    if [ "$works" -eq 1 ]; then
        echo; echo "RESULT: hardware H.264 decoding WORKS (trial $i)"
        since=$(date '+%Y-%m-%d %H:%M:%S')
        sect "more codecs with the same setting"
        ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "$src" -t 2 -c:v libx265 -x265-params log-level=error -pix_fmt yuv420p "$TMP/short.hevc"
        ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "$src" -t 2 -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 4M -pix_fmt yuv420p "$TMP/short.ivf"
        for c in "hevc $TMP/short.hevc" "vp9 $TMP/short.ivf"; do
            decode $c; [ $? -eq 2 ] && { hung=1; break; }
        done
        if [ "$hung" -eq 0 ]; then
            sect "H.264 encode"
            # The firmware sets the encoder up twice and needs a larger ARP
            # buffer: the driver's own from -37 on, an option of -36 before.
            if [ -w "$P/diag_enc_arp_size" ]; then echo 360448 > "$P/diag_enc_arp_size"; echo "ARP buffer: $(cat "$P/diag_enc_arp_size") bytes"; fi
            # v4l2-ctl, not ffmpeg: ffmpeg reads past the end of a 720-line
            # frame here and crashes (notes/docs/video-encoder-works-2026-12-26.md).
            # It reads whole driver buffers, which iris pads to 736 lines.
            enc=$(v4l2-ctl --list-devices 2>/dev/null | awk '/^Iris Encoder/ {getline; print $1; exit}')
            rm -f "$TMP/hw.h264"; : > "$TMP/hw.h264"
            ffmpeg -nostdin -hide_banner -loglevel error -y -i "$TMP/short.h264" -vf pad=1280:736 -pix_fmt nv12 -f rawvideo "$TMP/enc.nv12"
            logger -t check-video 'h264 encode starts'; journalctl --sync 2>/dev/null; sync
            timeout -k 5 20 v4l2-ctl -d "${enc:-/dev/none}" --set-fmt-video-out=width=1280,height=720,pixelformat=NV12 \
                --set-fmt-video=width=1280,height=720,pixelformat=H264 --stream-mmap --stream-out-mmap \
                --stream-from "$TMP/enc.nv12" --stream-to "$TMP/hw.h264" > "$TMP/enc.log" 2>&1
            rc=$?; tail -5 "$TMP/enc.log"; echo "encode: v4l2-ctl exit $rc, $(stat -c %s "$TMP/hw.h264") bytes"
            [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ] && hung=1
            echo "encoded frames that decode: $(ffmpeg -nostdin -loglevel error -i "$TMP/hw.h264" -f framemd5 - 2>/dev/null | grep -vc '^#') of 60"
            # The two raw streams claim different frame rates: force one, or wrong frames are paired.
            ffmpeg -nostdin -hide_banner -r 30 -i "$TMP/hw.h264" -r 30 -i "$TMP/short.h264" -lavfi psnr -f null - 2>&1 | grep -oE 'average:[^ ]+' | sed 's/^/PSNR /'
        fi
        echo "-- kernel log"; klog "$since"
    else
        echo; echo 'RESULT: no trial decoded the clip'
    fi
    [ "$hung" -eq 1 ] && echo "The video core hung in or after trial $i. Reboot before anything else with video; if trials are left, go on with: --late-core $((i + 1))"
    reset_params
    sync; echo "Saved to $OUT"
    exit 0
fi

if [ "${1:-}" = --mahua ]; then
    sect "Mahua trials: one core, core ID 2, hardware core and power release"
    command -v ffmpeg >/dev/null || { echo 'ffmpeg missing: sudo apt install ffmpeg'; exit 1; }
    modinfo -p qcom_iris 2>/dev/null | grep -q diag_pwr_ctl || { echo 'qcom_iris has no diag_pwr_ctl (needs kernel -19)'; exit 1; }
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=1920x1080:rate=30 \
        -t 2 -c:v libx264 -pix_fmt yuv420p "$TMP/short.mp4"
    # hw_core pwr_ctl pipes partial_av1_only: the Windows-like set with the
    # partial-data buffer kept to AV1 (glymur-bringup/0005, from -21) first,
    # since -20's firmware rejected it on H.264; then one change each.
    for t in "1 1 0 1" "1 1 0 0" "1 1 2 0" "1 0 0 0"; do
        set -- $t
        echo; echo "-- trial: diag_hw_core=$1 diag_pwr_ctl=$2 diag_pipes=$3 diag_partial_av1_only=$4 (diag_cores=1 diag_core_id=2)"
        if ! modprobe -r qcom_iris 2>&1; then
            echo 'qcom_iris is still in use (a stuck decoder?); stopping the trials'
            break
        fi
        sleep 1
        loaded=$(date '+%Y-%m-%d %H:%M:%S')
        modprobe qcom_iris diag_cores=1 diag_core_id=2 diag_hw_core="$1" diag_pwr_ctl="$2" diag_pipes="$3" \
            diag_partial_av1_only="$4" 2>&1
        sleep 2
        echo "loaded with: $(grep -H . /sys/module/qcom_iris/parameters/diag_* 2>/dev/null | sed 's#.*/##' | tr '\n' ' ')"
        since=$(date '+%Y-%m-%d %H:%M:%S')
        timeout -k 5 30 ffmpeg -nostdin -hide_banner -loglevel warning -c:v h264_v4l2m2m \
            -i "$TMP/short.mp4" -f null - 2>&1 | tail -4
        echo "ffmpeg exit: ${PIPESTATUS[0]} (124: timed out, 137: killed)"
        journalctl -k --no-pager --since "$since" |
            grep -E 'diag:|not supported|fatal|power on failed|stuck|failed to suspend|Oops|timeout|Buffer type' |
            sed 's/^.*qcom-iris [^ ]* //' | sort | uniq -c | head -16
        if journalctl -k --no-pager --since "$loaded" |
                grep -qE 'error booting up iris firmware|Unhandled context fault|SMMU may be deadlocked'; then
            echo 'firmware boot failure or SMMU fault: stopping the trials (reboot before more video tests)'
            journalctl -k --no-pager --since "$loaded" | grep -E 'iris firmware|arm-smmu' | head -8
            sync; echo "Saved to $OUT"
            exit 1
        fi
    done
    modprobe -r qcom_iris 2>&1
    modprobe qcom_iris 2>&1
    echo "Saved to $OUT"
    exit 0
fi

sect "decode test (H.264, 1080p, 10 s)"
if ! command -v ffmpeg >/dev/null; then
    echo 'ffmpeg missing: sudo apt install ffmpeg'
else
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=1920x1080:rate=30 \
        -t 10 -c:v libx264 -pix_fmt yuv420p "$TMP/test.mp4"
    TIMEFORMAT='  %R s elapsed, %U s user CPU'
    echo "software:"
    time ffmpeg -nostdin -hide_banner -loglevel error -i "$TMP/test.mp4" -f null - 2>&1
    echo "hardware (h264_v4l2m2m):"
    time ffmpeg -nostdin -hide_banner -loglevel warning -c:v h264_v4l2m2m \
        -i "$TMP/test.mp4" -f null - 2>&1 | tail -15
fi

sect "kernel log after the test"
journalctl -k -b --no-pager --since '-5 min' | grep -iE 'iris|video|smmu|Oops|error' | tail -40
echo "Saved to $OUT"
