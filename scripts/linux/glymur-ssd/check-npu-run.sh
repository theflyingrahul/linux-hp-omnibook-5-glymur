#!/usr/bin/env bash
set -u

# Run real work on the NPU: llama.cpp's Hexagon backend (v81), checked
# against the CPU. Offline, one to two minutes. See README.md.
#   sudo bash check-npu-run.sh [model.gguf]
#   sudo NPU_RPC=1 bash check-npu-run.sh   with the patched library in
#       glymur-npu/rpc, which llama.cpp needs (notes/docs/npu-first-work-2026-12-25.md)
#   NPU_RPC=new: the one built from newer source, in glymur-npu/rpc-new; add
#       GGML_HEXAGON_DMA64=1 to try models above 3.5 GB

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
KIT="${NPU_KIT:-$HERE/glymur-npu}"
MODEL="${1:-$(ls "$KIT"/*.gguf 2>/dev/null | head -1)}"
LOG=/var/log/glymur
mkdir -p "$LOG"
OUT="$LOG/npu-run-$(date +%Y%m%dT%H%M%S).txt"
exec > >(tee "$OUT") 2>&1
TMP=$(mktemp -d) || exit 1
trap 'rm -rf -- "${TMP:?}"' EXIT
START=$(date '+%Y-%m-%d %H:%M:%S')
bad=
works=0
sect() { printf '\n==== %s\n' "$*"; }
result() { echo "RESULT: $*"; echo "log: $OUT"; exit 0; }
cdsp() { local r; for r in /sys/class/remoteproc/remoteproc*; do [ "$(cat "$r/name")" = "$1" ] && cat "$r/state"; done; }
hot() {
    local z t m=0
    for z in /sys/class/thermal/thermal_zone*; do
        case "$(cat "$z/type" 2>/dev/null)" in nsp*) t=$(cat "$z/temp" 2>/dev/null || echo 0); [ "$t" -gt "$m" ] && m=$t ;; esac
    done
    echo "$((m / 1000)) °C"
}
# SIGTERM only: a killed client can leave its DSP mappings behind.
run() { local s=$1; shift; timeout -s TERM "$s" "$@"; }

sect 'what is there'
uname -r; tr -d '\0' < /sys/firmware/devicetree/base/model; echo
echo "cdsp: $(cdsp cdsp)  adsp: $(cdsp adsp)  hottest NPU sensor: $(hot)"
[ -x "$KIT/bin/test-backend-ops" ] || result "not run: no $KIT (run install-from-usb.sh again)"
cat "$KIT/VERSION"
[ "$(cdsp cdsp)" = running ] || result 'FAIL: the CDSP is not running'
[ -c /dev/fastrpc-cdsp ] || result 'FAIL: no /dev/fastrpc-cdsp'
SHELLS=$(find /usr/share/qcom/ -name fastrpc_shell_unsigned_3 2>/dev/null | head -1)
[ -n "$SHELLS" ] || result 'not run: no fastrpc_shell_unsigned_3 (run install-from-usb.sh again)'
echo "shell: $SHELLS"
grep -qrF 'HP OmniBook 5 Laptop 16-bf1xxx' /usr/share/hexagon-dsp/conf.d/ 2>/dev/null ||
    result 'not run: FastRPC does not know this laptop (run: sudo bash ~/setup-npu.sh --config)'
RPC=$(ldconfig -p | awk '/libcdsprpc\.so/ {print $NF; exit}')
[ -n "$RPC" ] || result 'not run: no libcdsprpc (run: sudo bash ~/setup-npu.sh)'
dpkg -l libfastrpc1 2>/dev/null | awk '/^ii/ {print $2, $3}'
# The backend opens "libcdsprpc.so", which only the -dev package links.
if [ "${NPU_RPC:-0}" != 0 ]; then
    RPC=$KIT/rpc/libcdsprpc.so.1.0.0
    [ "$NPU_RPC" = new ] && RPC=$KIT/rpc-new/libcdsprpc.so.1.0.0
    [ -f "$RPC" ] || result "not run: no $RPC"
    # That library cannot map into the extended address space, which 64-bit
    # DMA uses. Without it a session is limited to about 3.5 GB.
    export GGML_HEXAGON_DMA64="${GGML_HEXAGON_DMA64:-0}"
    # For the model: as accurate as the CPU, the default loses about 6% in
    # perplexity. The single operations run in the default mode, as this one
    # spreads small errors over every value and misses their tight limit.
    export GGML_HEXAGON_MM_FWHT="${GGML_HEXAGON_MM_FWHT:-2}"
    echo "64-bit DMA: $GGML_HEXAGON_DMA64, FWHT: $GGML_HEXAGON_MM_FWHT"
fi
export GGML_NO_BACKTRACE=1
echo "FastRPC library: $RPC"
ln -s "$RPC" "$TMP/libcdsprpc.so"
export LD_LIBRARY_PATH="$KIT/lib:$TMP"
export ADSP_LIBRARY_PATH="$KIT/lib"

sect '1. a session with our own unsigned module'
run 20 "$KIT/bin/llama-bench" --list-devices > "$TMP/dev" 2>&1; rc=$?
cat "$TMP/dev"; echo "exit $rc"
grep -q 'HTP0' "$TMP/dev" || bad="$bad no NPU session;"

if [ -z "$bad" ]; then
    sect '2. the same maths on the NPU and the CPU, compared'
    while read -r op params; do
        run 15 env GGML_HEXAGON_MM_FWHT=1 "$KIT/bin/test-backend-ops" test -b HTP0 -o "$op" ${params:+-p "$params"} > "$TMP/op" 2>&1; rc=$?
        sum=$(grep -oE '[0-9]+/[0-9]+ tests passed' "$TMP/op" | tail -1)
        ran=$(grep -c '(.*OK' "$TMP/op"); fail=$(grep -c '(.*FAIL' "$TMP/op"); skip=$(grep -c 'not supported' "$TMP/op")
        printf '%-10s ok %-5s fail %-4s not supported %-5s %s (exit %s)\n' "$op" "$ran" "$fail" "$skip" "${sum:-no summary}" "$rc"
        [ "$ran" -gt 0 ] && [ "$fail" = 0 ] && works=1
        if [ "$fail" -gt 0 ]; then grep '(.*FAIL' "$TMP/op" | head -5; bad="$bad $op gave wrong results;"
        elif [ "$rc" = 124 ]; then echo '  stopped after 15 s, as planned'; [ "$ran" -gt 0 ] || bad="$bad $op hung;"
        elif [ "$rc" != 0 ]; then tail -5 "$TMP/op"; bad="$bad $op stopped with an error;"
        elif [ "${sum%%/*}" = 0 ] || [ -z "$sum" ]; then bad="$bad $op ran nothing;"; fi
        [ "$(cdsp cdsp)" = running ] || { bad="$bad the CDSP stopped in $op;"; break; }
    done <<'OPS'
ADD
MUL_MAT type_a=q4_0,type_b=f32
SOFT_MAX
OPS
fi

# Also after an operation that failed, if another one gave right results.
if [ "$works" = 1 ] && [ "$(cdsp cdsp)" = running ] && [ -n "$MODEL" ]; then
    sect "3. a language model: ${MODEL##*/}"
    for d in none HTP0; do
        echo "--- device $d"
        run 60 "$KIT/bin/llama-bench" -m "$MODEL" -dev "$d" -ngl 99 -p 256 -n 32 -r 2 2>"$TMP/err" || { tail -5 "$TMP/err"; bad="$bad llama-bench on $d;"; }
        run 60 "$KIT/bin/llama-completion" -m "$MODEL" -dev "$d" -ngl 99 --temp 0 -n 40 -no-cnv \
            -p 'The capital of France is' < /dev/null 2>"$TMP/err" | tee "$TMP/text-$d"; echo
        [ -s "$TMP/text-$d" ] || { tail -5 "$TMP/err"; bad="$bad no text on $d;"; }
    done
    grep -q Paris "$TMP/text-HTP0" || bad="$bad the NPU text is wrong;"
fi

sect 'afterwards'
echo "cdsp: $(cdsp cdsp)  adsp: $(cdsp adsp)  hottest NPU sensor: $(hot)"
[ "$(cdsp adsp)" = running ] || bad="$bad the audio DSP stopped;"
journalctl -k --no-pager -o short --since "$START" | grep -iE 'fastrpc|cdsp|remoteproc|context fault' | tail -20 | tee "$TMP/k"
grep -qiE 'context fault|crash|fatal' "$TMP/k" && bad="$bad kernel errors;"

# Last, and with a verdict of its own: does the DSP refuse all unsigned
# modules, or only llama.cpp's?
probe='not in the kit'
if [ -x "$KIT/bin/npu-probe" ]; then
    sect '4. a tiny module of our own'
    if [ "$(cdsp cdsp)" = running ]; then
        START=$(date '+%Y-%m-%d %H:%M:%S')
        run 20 "$KIT/bin/npu-probe" 2>&1; rc=$?
        [ "$rc" = 0 ] && probe='all right' || probe="failed (exit $rc)"
        journalctl -k --no-pager -o short --since "$START" | grep -iE 'fastrpc|cdsp|remoteproc|context fault' | tail -10
        echo "cdsp: $(cdsp cdsp)  adsp: $(cdsp adsp)"
        [ "$(cdsp cdsp)" = running ] || probe="$probe, the CDSP stopped"
    else probe='not run, the CDSP had stopped'; fi
fi
[ -z "$bad" ] && result "PASS (probe: $probe)"
result "FAIL:$bad (probe: $probe)"
