#!/usr/bin/env bash
set -euo pipefail

# adrenotop, a GPU monitor for the Adreno (our changed nvtop, GPL-3.0-or-later):
# only the msm backend, for the kit. Runs on arm64 Linux, needs the network and:
# git cmake build-essential libncurses-dev libdrm-dev. Installs nothing.
#   build-adrenotop.sh [output directory]
# Result: adrenotop.tar.gz, which install-from-usb.sh unpacks into /usr/local.

OUT="$(realpath -m "${1:-./adrenotop-build}")"
REF=c80825e
URL=https://github.com/theflyingrahul/adrenotop

[ "$(uname -m)" = aarch64 ] || { echo 'build this on arm64' >&2; exit 1; }
[ ! -e "$OUT/src" ] || { echo "$OUT/src exists already" >&2; exit 1; }
mkdir -p "$OUT"
git clone -q "$URL" "$OUT/src"
cd "$OUT/src"
git checkout -q "$REF"
off=()
for o in $(sed -n 's/^ *option(\([A-Z0-9_]*_SUPPORT\) .*/\1/p' CMakeLists.txt); do
    [ "$o" = MSM_SUPPORT ] || off+=("-D$o=OFF")
done
cmake -S . -B ../build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
    -DMSM_SUPPORT=ON "${off[@]}" -DNVTOP_BUILD_AGGREGATOR=OFF -DBUILD_TESTING="${TESTS:-OFF}" >../cmake.log
cmake --build ../build -j"$(nproc)" >../build.log 2>&1 || { tail -30 ../build.log; exit 1; }
rm -rf ../pkg
install -D -m 755 ../build/src/adrenotop ../pkg/bin/adrenotop
strip ../pkg/bin/adrenotop
install -D -m 644 -t ../pkg/share/doc/adrenotop COPYING
printf 'Source: %s, commit %s\n' "$URL" "$(git rev-parse HEAD)" >../pkg/share/doc/adrenotop/SOURCE
# Files only: unpacked as root, directory entries would change /usr/local's.
(cd ../pkg && find . -type f -printf '%P\n' | LC_ALL=C sort) |
    tar --owner=0 --group=0 --numeric-owner --mtime="@$(git log -1 --format=%ct)" \
        -C ../pkg -T - -cf - | gzip -n >../adrenotop.tar.gz
sha256sum "$OUT/adrenotop.tar.gz"
