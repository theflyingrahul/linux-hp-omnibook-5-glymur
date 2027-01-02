#!/usr/bin/env bash
set -uo pipefail

# Runs on the build machine, started by build-kernel.sh. Writes state, mem.log and result/.

SUFFIX="$1"
MESA="${2:-0}"
cd "$HOME/build" || exit 1
step() { printf '%s %s\n' "$(date +%T)" "$*" | tee state; }

job() {
    set -euo pipefail
    systemctl is-active purge-timer.timer && test -e /run/systemd/shutdown/scheduled ||
        { echo 'the self-delete timers are not set'; exit 3; }
    step 'installing the build tools'
    export DEBIAN_FRONTEND=noninteractive
    sudo -E apt-get -qq -o DPkg::Lock::Timeout=300 update
    sudo -E apt-get -qq -y -o DPkg::Lock::Timeout=300 install build-essential bc bison flex libssl-dev \
        libelf-dev git rsync kmod cpio python3-libfdt dwarves >/dev/null
    gcc --version | head -1

    step 'fetching the kernel'
    base="$(sed -n 's/^BASE=//p' repo/scripts/linux/prepare-qcom-next-glymur.sh)"
    git init -q clone
    git -C clone remote add origin https://github.com/qualcomm-linux/kernel.git
    git -C clone fetch -q --depth 1 origin "$base"
    step 'applying the patches'
    bash repo/scripts/linux/prepare-qcom-next-glymur.sh "$PWD/clone" "$PWD/tree" "$PWD/repo" >patches.txt
    echo "patches applied: $(wc -l <patches.txt)"

    step 'building'
    UBUNTU_CONFIG="$PWD/ubuntu.config" GLYMUR_SUFFIX="$SUFFIX" \
        bash repo/scripts/linux/build-qcom-next-glymur.sh tree out "$(nproc)"
    step 'packing'
    mkdir -p result
    cp out/glymur-kernel-*.tar.gz out/.config patches.txt result/
    mv result/.config result/config
    (cd result && sha256sum -- * >SHA256SUMS)
    if [ "$MESA" = 1 ]; then
        # The kernel is packed: a failure here must not lose it.
        step 'building Mesa'
        if sudo -E apt-get -qq -y -o DPkg::Lock::Timeout=300 install cmake ninja-build pkg-config zlib1g-dev \
            libzstd-dev libffi-dev libxml2-dev libelf-dev python3-yaml >/dev/null &&
            bash repo/scripts/linux/build-mesa-glymur.sh mesa "$(nproc)" >mesa.log 2>&1; then
            cp mesa/mesa-glymur-*.tar.gz result/
            (cd result && sha256sum -- mesa-glymur-*.tar.gz >>SHA256SUMS)
        else
            echo 'MESA FAILED'
            tail -30 mesa.log
        fi
        cp mesa.log result/ 2>/dev/null || true
    fi
    du -sh clone tree out | tr '\n' ' '
}

while sleep 1; do
    awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{if (t && a) printf "%.1f\n", (t-a)/1048576}' /proc/meminfo
done >mem.log &
sampler=$!
start=$SECONDS
( job )
rc=$?
kill "$sampler"
step "ended with $rc after $(((SECONDS - start) / 60)) min, peak memory $(sort -n mem.log | tail -1) GB of $(awk '/^MemTotal/{printf "%.0f", $2/1048576}' /proc/meminfo)"
