#!/usr/bin/env bash
# Build libnpu_probe.so and run it on the Hexagon simulator. Inside the
# toolchain image that llama.cpp pins (README.md).
set -euo pipefail
cd "$(dirname "$0")"
OUT="${1:-out}"
S="${HEXAGON_SDK_ROOT:-/opt/hexagon/6.7.0.0}"
T="${HEXAGON_TOOLS_ROOT:-$S/tools/HEXAGON_Tools/21.0.04}/Tools/bin"
I="-I. -I$S/incs -I$S/incs/stddef -I$S/rtos/qurt/computev81/include/qurt -I$S/rtos/qurt/computev81/include/posix"
F="-mv81 -mhvx -mhvx-length=128B -mhvx-ieee-fp -O2 -Wall -Wextra -Werror=implicit-function-declaration $I"
mkdir -p "$OUT"
"$T/hexagon-clang" $F -G0 -fPIC -shared -nostdlib -Wl,-Bsymbolic -Wl,-soname=libnpu_probe.so -o "$OUT/libnpu_probe.so" npu_probe_dsp.c
"$T/hexagon-readelf" -hdW "$OUT/libnpu_probe.so" | grep -E 'Flags|NEEDED|TEXTREL|SONAME' || true
echo 'needs from the shell:'
"$T/hexagon-nm" -D -u "$OUT/libnpu_probe.so"
"$T/hexagon-clang" $F -DPROBE_WAIT_US=20u -o "$OUT/sim_test" sim_test.c npu_probe_dsp.c -lhexagon 2>&1 | grep -v 'Undefined weak symbol' || true
timeout 30 "$T/hexagon-sim" --mv81 --simulated_returnval --quiet "$OUT/sim_test"
