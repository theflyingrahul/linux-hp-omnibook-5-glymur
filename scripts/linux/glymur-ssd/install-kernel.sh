#!/usr/bin/env bash
set -euo pipefail

# Install a glymur kernel build and make it the newest. See README.md.
#   sudo bash install-kernel.sh <glymur-kernel-*.tar.gz | build-output-dir>
#   sudo bash install-kernel.sh --tree <dtb>       new device tree, same kernel
#   sudo bash install-kernel.sh --next <tarball>   linux-next test slot only
# The last kernel and tree that started well become the menu's fallback.
# --next installs beside the others and points only /boot/vmlinuz-next and
# /boot/glymur-dtb-next at it; the daily kernel and the fallback stay as they are.

NEXT=0
TREE=0
case "${1:-}" in --next) NEXT=1; shift ;; --tree) TREE=1; shift ;; esac
SRC="${1:?usage: install-kernel.sh [--next | --tree] <kernel tarball | build output dir | dtb>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOT=/boot
MODS=/usr/lib/modules

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
[ "$(findmnt -n -o LABEL /)" = glymur-root ] || { echo '/ is not glymur-root; refusing' >&2; exit 1; }

# The last good start becomes the fallback: "vmlinuz-X dtbs/X/qcom", or nothing
GOOD=/var/lib/glymur/good-boot
keep_good() {
    local k t i
    bash "$HERE/glymur-good-boot.sh" || true
    k="$(sed -n 's/^KERNEL=//p' "$GOOD" 2>/dev/null || true)"
    t="$(sed -n 's/^TREE=//p' "$GOOD" 2>/dev/null || true)"
    i="$(sed -n 's/^INITRD=//p' "$GOOD" 2>/dev/null || true)"
    if [ -z "$k" ] || [ ! -f "$BOOT/$k" ] || [ ! -d "$BOOT/$t" ]; then
        echo 'No good start recorded; the fallback stays as it is.'
        return 0
    fi
    if [ "$k $t" = "$1 $2" ]; then
        echo 'The last good start is what is being installed; the fallback stays as it is.'
        return 0
    fi
    ln -sfn "$k" "$BOOT/vmlinuz-glymur.old"
    ln -sfn "$t" "$BOOT/glymur-dtb.old"
    if [ -n "$i" ] && [ -f "$BOOT/$i" ]; then ln -sfn "$i" "$BOOT/initrd-glymur.old"; fi
    echo "Fallback: $k with $t"
}
tools() {
    local f
    [ -f /etc/systemd/system/glymur-boot-report.service ] || return 0
    for f in glymur-boot-report glymur-good-boot; do
        if [ -f "$HERE/$f.sh" ]; then install -m 755 "$HERE/$f.sh" "/usr/local/sbin/$f"; fi
    done
}

if [ "$TREE" = 1 ]; then
    name=mahua-hp-omnibook-5-bf1xxx.dtb
    [ "$(od -An -tx1 -N4 "$SRC" | tr -d ' ')" = d00dfeed ] || { echo "$SRC is not a device tree" >&2; exit 1; }
    kernel="$(readlink "$BOOT/vmlinuz-glymur")"
    if cmp -s "$SRC" "$BOOT/glymur-dtb/$name"; then echo 'This device tree is already the newest.'; exit 0; fi
    dir="dtbs/${kernel#vmlinuz-}-$(sha256sum "$SRC" | cut -c1-8)/qcom"
    keep_good "$kernel" "$dir"
    mkdir -p "$BOOT/$dir"
    install -m 644 "$SRC" "$BOOT/$dir/$name"
    sync
    cmp "$SRC" "$BOOT/$dir/$name"
    ln -sfn "$dir" "$BOOT/glymur-dtb"
    tools
    touch /run/glymur-installed
    sync
    ls -l "$BOOT"/vmlinuz-glymur "$BOOT"/vmlinuz-glymur.old "$BOOT"/glymur-dtb "$BOOT"/glymur-dtb.old
    echo 'Reboot and choose "Ubuntu on SSD" to start it.'
    exit 0
fi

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

keep_good "vmlinuz-$krel" "dtbs/$krel/qcom"
ln -sfn "vmlinuz-$krel" "$BOOT/vmlinuz-glymur"
if [ -d "$BOOT/dtbs/$krel/qcom" ]; then ln -sfn "dtbs/$krel/qcom" "$BOOT/glymur-dtb"; fi
# Keep the initramfs matching: besides plymouth it carries the RPMh regulator
# module the NVMe link needs (from -25).
if [ -e "$BOOT/initrd-glymur" ] && command -v update-initramfs >/dev/null; then
    update-initramfs -c -k "$krel"
    ln -sfn "initrd.img-$krel" "$BOOT/initrd-glymur"
fi

tools
touch /run/glymur-installed
sync
ls -l "$BOOT"/vmlinuz-glymur "$BOOT"/vmlinuz-glymur.old "$BOOT"/glymur-dtb "$BOOT"/glymur-dtb.old "$BOOT"/initrd-glymur "$BOOT"/initrd-glymur.old 2>/dev/null
ls -l "$BOOT/glymur-dtb/" 2>/dev/null
echo "Reboot and choose \"Ubuntu on SSD\" to boot $krel."
