#!/usr/bin/env bash
set -euo pipefail

# Userspace for the NPU test (issue #20): Ubuntu's FastRPC runtime and
# daemons, plus fastrpc_test and fastrpc-healthcheck built from Qualcomm's
# source (Ubuntu has no package for the tests). Needs the network. Installs
# nothing from hexagon-dsp-binaries-*: those are other boards' DSP files.
#   sudo bash setup-npu.sh
# then: sudo bash check-npu.sh

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
# --config: only the configuration below, no packages, no build.
REF=8f59273
SRC="${SRC:-/var/tmp/fastrpc-src}"

if [ "${1:-}" != --config ]; then
apt-get install -y --no-install-recommends fastrpc-support libfastrpc1 libfastrpc-dev \
    git build-essential autoconf automake libtool pkg-config libyaml-dev libbsd-dev

if [ ! -d "$SRC/.git" ]; then
    git clone https://github.com/qualcomm/fastrpc "$SRC"
fi
git -C "$SRC" fetch -q origin "$REF" 2>/dev/null || true
git -C "$SRC" checkout -q "$REF"
cd "$SRC"
[ -f configure ] || bash ./autogen.sh
./configure --prefix=/usr/local
make -j2 -C test
install -m 755 test/fastrpc_test test/fastrpc-healthcheck /usr/local/bin/
command -v fastrpc_test fastrpc-healthcheck
fi

# FastRPC finds the DSP files by the device-tree model name, and its
# healthcheck looks for firmware under /lib/firmware, not .../updates.
# Ubuntu's library reads /usr/share/hexagon-dsp, the self-built healthcheck
# /usr/share/qcom. The library skips a conf file that is a link.
D=glymur/HP/omnibook-5-16-bf1xxx/dsp
for base in qcom hexagon-dsp; do
    B=/usr/share/$base
    install -d "$B/conf.d"
    [ "$base" = qcom ] || [ -e "$B/glymur" ] || ln -s ../qcom/glymur "$B/glymur"
    {
        echo 'machines:'
        for tree in '' ' (test)' ' (test, A/V)'; do
            echo "  HP OmniBook 5 Laptop 16-bf1xxx$tree:"
            echo "    DSP_LIBRARY_PATH: $D;$B/$D/cdsp"
        done
    } > "$B/conf.d/hp-omnibook-5-16-bf1xxx.yaml"
done
systemctl try-restart cdsprpcd.service || true
[ "${1:-}" != --config ] || exit 0
FW=qcom/glymur/HP
[ -e "/lib/firmware/$FW" ] || [ ! -d "/lib/firmware/updates/$FW" ] ||
    ln -s "../../updates/$FW" "/lib/firmware/$FW"
