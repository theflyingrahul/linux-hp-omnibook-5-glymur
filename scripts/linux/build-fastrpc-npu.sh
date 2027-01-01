#!/usr/bin/env bash
set -euo pipefail

# Private FastRPC library for llama.cpp on the NPU: Qualcomm's newest source
# plus Nicola Nicodemo's Queue Monitor patch, which HP's DSP firmware needs
# (notes/docs/npu-first-work-2026-12-25.md). Runs on arm64 Linux, needs the network
# and: git build-essential autoconf automake libtool pkg-config libyaml-dev
# libbsd-dev. Installs nothing.
#   build-fastrpc-npu.sh [output directory]
# Use: copy libcdsprpc.so.1.0.0 to ~/glymur-npu/rpc-new, then
#   sudo NPU_RPC=new bash check-npu-run.sh

OUT="$(realpath -m "${1:-./fastrpc-npu}")"
REF=cee3789f0d
PATCH=0002-dspqueue-add-Queue-Monitor-support-for-newer-CDSP-fi.patch
PATCH_URL=https://raw.githubusercontent.com/n1c0la84/book4-edge-linux/6242942ade/packages/fastrpc-book4/$PATCH
PATCH_SHA=e011bb693fd0ad0aef9436e044263a2ebeb93938005172272200f0093a820691

[ "$(uname -m)" = aarch64 ] || { echo 'build this on arm64' >&2; exit 1; }
[ ! -e "$OUT/src" ] || { echo "$OUT/src exists already" >&2; exit 1; }
mkdir -p "$OUT"
curl -fsSL -o "$OUT/$PATCH" "$PATCH_URL"
echo "$PATCH_SHA  $OUT/$PATCH" | sha256sum -c -
git clone -q https://github.com/qualcomm/fastrpc "$OUT/src"
cd "$OUT/src"
git checkout -q "$REF"
git apply "$OUT/$PATCH"
autoreconf -fi
./configure --with-config-base-dir=/usr/share/hexagon-dsp
make -j"$(nproc)"
strip -o "$OUT/libcdsprpc.so.1.0.0" src/.libs/libcdsprpc.so.1.0.0
sha256sum "$OUT/libcdsprpc.so.1.0.0"
