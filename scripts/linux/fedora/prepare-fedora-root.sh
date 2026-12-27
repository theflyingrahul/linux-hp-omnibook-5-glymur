#!/usr/bin/env bash
set -euo pipefail

# Puts this laptop's kernel, device tree, firmware and settings into an
# unpacked Fedora Workstation live system, so that both the live session and
# what its installer copies to the disk have them. Runs as root on an aarch64
# Linux (WSL is fine); changes only the given directory. See README.md.
#   sudo bash prepare-fedora-root.sh ROOT KERNEL.tar.gz MESA.tar.gz BOARD2.bin
# BOARD2.bin is HP's private Wi-Fi board container (scripts/linux/ath12k-board-add.py).

R=$(realpath "${1:?root directory}"); KTAR=$(realpath "${2:?kernel package}")
MESA=$(realpath "${3:?mesa package}"); BOARD2=$(realpath "${4:?board-2.bin}")
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); REPO=$(cd "$HERE/../../.." && pwd)
B=$REPO/boards/hp-omnibook-5-16-bf1xxx
[ "$(id -u)" -eq 0 ] || { echo 'run as root' >&2; exit 1; }
[ "$R" != / ] && grep -q '^ID=fedora' "$R/usr/lib/os-release" || { echo "$R is not a Fedora system" >&2; exit 1; }
[ "$(uname -m)" = aarch64 ] || { echo 'needs an aarch64 host' >&2; exit 1; }
for d in proc sys dev; do mountpoint -q "$R/$d" || mount --rbind --make-rslave "/$d" "$R/$d"; done
in_() { chroot "$R" "$@"; }

echo '== out: Fedora kernels, which have no device tree for this laptop'
mapfile -t old < <(in_ rpm -qa 'kernel*' --qf '%{NAME}\n' | grep -E '^kernel(-core|-modules|-uki|-devel|$)' || true)
[ ${#old[@]} -eq 0 ] || in_ rpm -e --nodeps "${old[@]}" 2>&1 | tail -3
rm -rf "$R"/boot/*rescue* "$R"/boot/loader/entries/*.conf
for d in "$R"/usr/lib/modules/*; do [ -e "$d/vmlinuz" ] || rm -rf "$d"; done

echo '== in: our kernel, laid out as Fedora lays out its own'
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
tar -xzf "$KTAR" -C "$T"
K=$(ls "$T/lib/modules")
M=$R/usr/lib/modules/$K
rm -rf "$M"; cp -a "$T/lib/modules/$K" "$R/usr/lib/modules/"; rm -f "$M/build" "$M/source"
install -m 755 "$T/Image" "$M/vmlinuz"; install -m 644 "$T/System.map" "$M/"; install -m 644 "$T/.config" "$M/config"
mkdir -p "$M/dtb"; cp -r "$T/dtbs/." "$M/dtb/"
chown -R root:root "$M"; in_ depmod -a "$K"
# The installer finds the kernels to set up by their files in /boot
install -m 755 "$M/vmlinuz" "$R/boot/vmlinuz-$K"
rm -f "$R/boot/dtb"

echo '== firmware'
F=$R/usr/lib/firmware/updates; S=$F/qcom/glymur/hp/omnibook-5-16-bf1xxx; W=$B/firmware
(cd "$W" && awk -F'\t' '{print $1 "  " $3}' MANIFEST.tsv | sha256sum --quiet -c -)
A=$W/qcsubsys_ext_adsp8480_4500R_HDCP_WHQL
install -D -m 644 -t "$S" "$A"/{qcadsp8480.mbn,adsp_dtbs.elf,adspr.jsn,adsps.jsn,adspua.jsn} \
    "$W"/qcnspmcdm8480/{qccdsp8480.mbn,cdsp_dtbs.elf} "$W/qcdx8480/qcvss8480.mbn"
install -D -m 644 "$W/qcbluetooth8480_WHQL/clnbtfw10.tlv" "$F/qca/ornbtfw11.tlv"
for n in "$W"/qcbluetooth8480_WHQL/clnbtnv10.*; do install -m 644 "$n" "$F/qca/ornnv11.${n##*.}"; done
install -D -m 644 "$BOARD2" "$F/ath12k/QCC2072/hw1.0/board-2.bin"

echo '== sound'
N=MAHUA-HP-OmniBook-5-16-bf1xxx-tplg.bin; AK=${AUDIO_KIT:-$REPO/.work/usb-stage39/audio}
(cd "$AK" && sha256sum --quiet -c SHA256SUMS)
install -D -m 644 "$AK/$N" "$S/$N"; ln -sfn "hp/omnibook-5-16-bf1xxx/$N" "$F/qcom/glymur/$N"
cp -r "$B/audio/ucm2/." "$R/usr/share/alsa/ucm2/"; chown -R root:root "$R/usr/share/alsa/ucm2"; chmod -R u=rwX,go=rX "$R/usr/share/alsa/ucm2"
install -D -m 644 -t "$R/etc/wireplumber/wireplumber.conf.d" "$B/audio/wireplumber/51-hp-omnibook-5-16-audio.conf"

echo '== graphics: our Mesa, as Fedora 45 does not know this GPU yet'
in_ rpm -q llvm21-libs >/dev/null || { echo 'install llvm21-libs into the root first' >&2; exit 1; }
rm -rf "$R/opt/mesa-glymur"; mkdir -p "$R/opt/mesa-glymur" "$R/etc/vulkan/icd.d"
tar -C "$R/opt/mesa-glymur" -xzf "$MESA" --strip-components=1 --no-same-owner
echo /opt/mesa-glymur/lib/aarch64-linux-gnu > "$R/etc/ld.so.conf.d/00-mesa-glymur.conf"
cp "$R"/opt/mesa-glymur/share/vulkan/icd.d/freedreno_icd.*.json "$R/etc/vulkan/icd.d/freedreno_glymur_icd.aarch64.json"
in_ ldconfig

echo '== settings, as scripts/linux/glymur-ssd/install-from-usb.sh makes them'
install -D -m 755 "$HERE/files/25-glymur-devicetree.install" "$R/etc/kernel/install.d/25-glymur-devicetree.install"
install -D -m 644 "$HERE/files/90-glymur-anaconda.conf" "$R/etc/anaconda/conf.d/90-glymur.conf"
install -D -m 644 "$HERE/files/90-glymur-kernel.repo" "$R/etc/dnf/repos.override.d/90-glymur-kernel.repo"
fw=$(cd "$R" && find usr/lib/firmware/updates/qcom -type f -printf '/%p ')
sed "s#@FIRMWARE@#$fw#" "$HERE/files/90-glymur-dracut.conf" > "$R/etc/dracut.conf.d/90-glymur.conf"
mkdir -p "$R"/etc/{systemd/sleep.conf.d,NetworkManager/conf.d,libinput,udev/rules.d}
printf '[Sleep]\nMemorySleepMode=s2idle\n' > "$R/etc/systemd/sleep.conf.d/glymur-s2idle.conf"
printf '[connection-glymur-wowlan]\nmatch-device=type:wifi\nwifi.wake-on-wlan=8\n' > "$R/etc/NetworkManager/conf.d/90-glymur-wowlan.conf"
printf '[I2C Keyboards]\nMatchUdevType=keyboard\nMatchBus=i2c\nAttrKeyboardIntegration=internal\n' > "$R/etc/libinput/local-overrides.quirks"
cat > "$R/etc/systemd/system/glymur-memlat.service" <<'UNIT'
[Unit]
Description=Glymur: ask the memory monitor every 1000 ms instead of 2 ms

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for f in /sys/class/devfreq/*/polling_interval; do [ "$(cat "$f")" = 2 ] && echo 1000 > "$f"; done; true'
UNIT
cat > "$R/etc/systemd/system/glymur-memlat.timer" <<'UNIT'
[Unit]
Description=Glymur: memory monitor interval after boot

[Timer]
OnBootSec=30

[Install]
WantedBy=timers.target
UNIT
in_ systemctl enable glymur-memlat.timer
in_ systemctl mask 'systemd-backlight@leds:platform::kbd_backlight.service'
install -m 644 "$B/rtc/85-glymur-rtc.rules" "$R/etc/udev/rules.d/"
install -m 644 "$B/rtc/glymur-rtc-hctosys@.service" "$R/etc/systemd/system/"
install -m 755 "$B/rtc/glymur-rtc-hctosys" "$R/usr/local/sbin/"

echo '== initramfs for the live system'
in_ dracut --force --no-hostonly --zstd --add 'dmsquash-live' --kver "$K" /boot/live-initrd.img 2>&1 | grep -vE '^dracut\[I\]' | tail -8
mv "$R/boot/live-initrd.img" "${OUT:?}/initrd.img"
cp "$M/vmlinuz" "$OUT/vmlinuz"; cp "$M"/dtb/qcom/*.dtb "$OUT/"; echo "$K" > "$OUT/krel"

echo '== labels'
rm -f "$R/etc/resolv.conf" "$R"/var/lib/dnf/*.lock; rm -rf "$R"/var/cache/{dnf,libdnf5}/* "$R"/var/tmp/* "$R"/var/log/dnf*
C=$R/etc/selinux/targeted/contexts/files/file_contexts
for d in usr/lib/modules usr/lib/firmware/updates usr/share/alsa/ucm2 usr/local opt etc boot var/lib/rpm usr/lib/sysimage usr/lib64; do
    [ -e "$R/$d" ] && setfiles -F -r "$R" "$C" "$R/$d" || echo "labels: $d failed"
done
for d in dev sys proc; do umount -R "$R/$d"; done
echo "done: $K"
