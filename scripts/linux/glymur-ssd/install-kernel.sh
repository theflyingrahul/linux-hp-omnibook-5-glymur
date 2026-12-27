#!/usr/bin/env bash
set -euo pipefail

# Install a glymur kernel build and make it the newest. See README.md.
#   sudo bash install-kernel.sh <glymur-kernel-*.tar.gz | build-output-dir>
#   sudo bash install-kernel.sh --next <tarball>   linux-next test slot only
# --next installs beside the others and points only /boot/vmlinuz-next and
# /boot/glymur-dtb-next at it; the daily and previous kernels stay as they are.

NEXT=0
if [ "${1:-}" = --next ]; then NEXT=1; shift; fi
SRC="${1:?usage: install-kernel.sh [--next] <kernel tarball | build output dir>}"
BOOT=/boot
MODS=/usr/lib/modules

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
[ "$(findmnt -n -o LABEL /)" = glymur-root ] || { echo '/ is not glymur-root; refusing' >&2; exit 1; }

work="$(mktemp -d /var/tmp/glymur-kernel.XXXXXX)"
trap 'rm -rf "$work"' EXIT
if [ -f "$SRC" ]; then
    tar -xzf "$SRC" -C "$work"
    stage="$work"
elif [ -d "$SRC/stage" ]; then
    stage="$SRC/stage"
else
    echo "$SRC is neither a kernel tarball nor a build output directory" >&2
    exit 1
fi
krel="$(ls "$stage/lib/modules" | grep -- '-glymur' | head -n 1 || true)"
[ -n "$krel" ] && [ -f "$stage/Image" ] || { echo 'no Image or glymur modules found' >&2; exit 1; }
if [ "$krel" = "$(uname -r)" ]; then
    echo "$krel is the running kernel; rebuild with GLYMUR_SUFFIX=-N" >&2
    exit 1
fi

echo "Installing $krel"
rm -rf "${MODS:?}/$krel"
cp -a "$stage/lib/modules/$krel" "$MODS/"
rm -f "$MODS/$krel/build" "$MODS/$krel/source"
install -m 644 "$stage/Image" "$BOOT/vmlinuz-$krel"
[ -f "$stage/.config" ] && install -m 644 "$stage/.config" "$BOOT/config-$krel"
[ -f "$stage/System.map" ] && install -m 644 "$stage/System.map" "$BOOT/System.map-$krel"
depmod -a "$krel"
if [ -d "$stage/dtbs" ]; then
    rm -rf "$BOOT/dtbs/$krel"
    mkdir -p "$BOOT/dtbs/$krel"
    cp -a "$stage/dtbs/." "$BOOT/dtbs/$krel/"
fi

if [ "$NEXT" = 1 ]; then
    [ -d "$BOOT/dtbs/$krel/qcom" ] || { echo 'no device tree in the package' >&2; exit 1; }
    ln -sfn "vmlinuz-$krel" "$BOOT/vmlinuz-next"
    ln -sfn "dtbs/$krel/qcom" "$BOOT/glymur-dtb-next"
    sync
    ls -l "$BOOT/vmlinuz-next" "$BOOT/glymur-dtb-next/"
    echo "Reboot and choose \"Ubuntu on SSD: linux-next, upstream device tree\" to boot $krel."
    exit 0
fi

running="$(uname -r)"
# The linux-next test kernel is never the previous kernel: keep the daily one.
case "$running" in *-next-*) running="$(basename "$(readlink "$BOOT/vmlinuz-glymur")")"; running="${running#vmlinuz-}" ;; esac
[ "$running" != "$krel" ] || { echo "$krel was already the newest; previous kernel unchanged"; running=none; }
[ -f "$BOOT/vmlinuz-$running" ] && ln -sfn "vmlinuz-$running" "$BOOT/vmlinuz-glymur.old"
ln -sfn "vmlinuz-$krel" "$BOOT/vmlinuz-glymur"
if [ -d "$BOOT/dtbs/$krel/qcom" ]; then
    [ -d "$BOOT/dtbs/$running/qcom" ] && ln -sfn "dtbs/$running/qcom" "$BOOT/glymur-dtb.old"
    ln -sfn "dtbs/$krel/qcom" "$BOOT/glymur-dtb"
fi
# Keep the initramfs matching: besides plymouth it carries the RPMh regulator
# module the NVMe link needs (from -25).
if [ -e "$BOOT/initrd-glymur" ] && command -v update-initramfs >/dev/null; then
    update-initramfs -c -k "$krel"
    [ -f "$BOOT/initrd.img-$running" ] && ln -sfn "initrd.img-$running" "$BOOT/initrd-glymur.old"
    ln -sfn "initrd.img-$krel" "$BOOT/initrd-glymur"
fi

report="$(dirname "${BASH_SOURCE[0]}")/glymur-boot-report.sh"
if [ -f "$report" ] && [ -f /etc/systemd/system/glymur-boot-report.service ]; then
    install -m 755 "$report" /usr/local/sbin/glymur-boot-report
    echo 'Updated /usr/local/sbin/glymur-boot-report.'
fi
sync
ls -l "$BOOT"/vmlinuz-glymur "$BOOT"/vmlinuz-glymur.old "$BOOT"/glymur-dtb "$BOOT"/glymur-dtb.old "$BOOT"/initrd-glymur "$BOOT"/initrd-glymur.old 2>/dev/null
ls -l "$BOOT/glymur-dtb/" 2>/dev/null
echo "Reboot and choose \"Ubuntu on SSD\" to boot $krel."
