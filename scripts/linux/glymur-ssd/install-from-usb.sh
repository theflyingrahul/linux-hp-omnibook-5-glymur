#!/usr/bin/env bash
set -euo pipefail

# Install everything staged on the USB. See README.md.
#   bash install-from-usb.sh [--keep-ubuntu-mesa] [kernel release]
# Default kernel: the KREL below.

SYSTEM_MESA=1
if [ "${1:-}" = --keep-ubuntu-mesa ]; then SYSTEM_MESA=0; shift; fi
KREL="${1:-7.4.0-glymur-42}"
K="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "$(id -u)" -ne 0 ] || { echo 'run as your normal user, not with sudo' >&2; exit 1; }
[ "$(findmnt -n -o LABEL /)" = glymur-root ] || { echo 'not booted from the SSD install (glymur-root); refusing' >&2; exit 1; }

echo "== checking the files on the USB"
(cd "$K" && sha256sum --quiet -c SHA256SUMS) || { echo 'checksum mismatch; nothing installed' >&2; exit 1; }
echo 'all files OK'

if [ "$(readlink /boot/vmlinuz-glymur 2>/dev/null)" = "vmlinuz-$KREL" ]; then
    echo "== kernel $KREL is already the newest; skipped"
else
    [ -f "$K/glymur-kernel-$KREL.tar.gz" ] || { echo "no glymur-kernel-$KREL.tar.gz in $K" >&2; exit 1; }
    echo "== installing kernel $KREL"
    sudo bash "$K/install-kernel.sh" "$K/glymur-kernel-$KREL.tar.gz"
fi

# A newer device tree for that kernel; the last good one stays as the fallback
if [ -f "$K/tree/$KREL/mahua-hp-omnibook-5-bf1xxx.dtb" ]; then
    echo "== installing the newest device tree for $KREL"
    sudo bash "$K/install-kernel.sh" --tree "$K/tree/$KREL/mahua-hp-omnibook-5-bf1xxx.dtb"
fi

# A linux-next test kernel with the upstream device tree, in its own slot
# (/boot/vmlinuz-next, /boot/glymur-dtb-next); the daily kernels stay.
NX="$(ls "$K"/glymur-kernel-*-next-*-glymur-n*.tar.gz 2>/dev/null |
    awk -F'-glymur-n' '{ print $NF + 0 "\t" $0 }' | sort -n | tail -1 | cut -f2-)"
if [ -n "$NX" ]; then
    NKREL="$(basename "$NX" .tar.gz)"
    NKREL="${NKREL#glymur-kernel-}"
    if [ "$(readlink /boot/vmlinuz-next 2>/dev/null)" = "vmlinuz-$NKREL" ]; then
        echo "== linux-next test kernel $NKREL already installed; skipped"
    else
        echo "== installing the linux-next test kernel $NKREL"
        sudo bash "$K/install-kernel.sh" --next "$NX"
    fi
fi

# HP's firmware moves to the lowercase vendor directory the upstream device
# tree uses (from -31's kit); HP stays as a link for older kernels.
G=/usr/lib/firmware/updates/qcom/glymur
if [ -d "$G/HP" ] && [ ! -L "$G/HP" ] && [ ! -e "$G/hp" ]; then
    echo "== moving HP's firmware to $G/hp (HP kept as a link)"
    sudo mv "$G/HP" "$G/hp"
    sudo ln -s hp "$G/HP"
fi

echo "== installing the GPU firmware"
sudo bash "$K/install-gpu-firmware.sh" "$K/gpu-fw"

# The video firmware (Iris): Qualcomm's of October 2026 if the kit has it, and
# HP's beside it. Kernels from -42 on work with both, older ones with HP's only.
V="$G/hp/omnibook-5-16-bf1xxx"
if [ -f "$K/hp-fw/qcvss8480.mbn" ]; then
    sudo install -D -m 644 "$K/hp-fw/qcvss8480.mbn" "$V/qcvss8480-hp.mbn"
    if [ -f "$K/qcom-fw/qcvss8480-rel0048.mbn" ]; then
        echo "== installing Qualcomm's newer video firmware (HP's stays as qcvss8480-hp.mbn)"
        sudo install -m 644 "$K/qcom-fw/qcvss8480-rel0048.mbn" "$V/qcvss8480.mbn"
    else
        echo "== installing HP's video firmware"
        sudo install -m 644 "$K/hp-fw/qcvss8480.mbn" "$V/qcvss8480.mbn"
    fi
fi
# The public Wi-Fi board data, for test-wifi-board.sh only
if [ -f "$K/wifi/board-2.bin" ]; then
    sudo install -D -m 644 "$K/wifi/board-2.bin" /usr/local/share/glymur/board-2-linux-firmware.bin
fi

# HP's CDSP-side FastRPC files (NPU driver qcnspmcdm8480), from -20.
if [ -d "$K/npu/cdsp" ]; then
    echo "== installing HP's CDSP FastRPC files"
    D=/usr/share/qcom/glymur/HP/omnibook-5-16-bf1xxx/dsp/cdsp
    sudo install -d "$D"
    sudo install -m 644 "$K/npu/cdsp/"* "$D/"
fi

# llama.cpp with the Hexagon v81 backend, for check-npu-run.sh.
NPU="$(ls "$K"/npu-llama-*.tar.gz 2>/dev/null | sort -V | tail -1)"
if [ -n "$NPU" ]; then
    echo "== unpacking $(basename "$NPU") into ~/glymur-npu"
    mkdir -p "$HOME/glymur-npu"
    tar -xzf "$NPU" -C "$HOME/glymur-npu" --strip-components=1
    # FastRPC from newer source, scripts/linux/build-fastrpc-npu.sh
    if [ -f "$K/npu-rpc/libcdsprpc.so.1.0.0" ]; then
        install -D -m 755 "$K/npu-rpc/libcdsprpc.so.1.0.0" "$HOME/glymur-npu/rpc-new/libcdsprpc.so.1.0.0"
    fi
    # a tiny module of our own, scripts/linux/glymur-npu-probe
    if [ -f "$K/npu-probe/npu-probe" ]; then
        install -m 755 "$K/npu-probe/npu-probe" "$HOME/glymur-npu/bin/"
        install -m 644 "$K/npu-probe/libnpu_probe.so" "$HOME/glymur-npu/lib/"
    fi
    # a small language model
    for m in "$K"/npu-model/*.gguf; do
        [ -f "$m" ] && [ ! -f "$HOME/glymur-npu/${m##*/}" ] || continue
        cp "$m" "$HOME/glymur-npu/"
    done
fi

MESA="$(ls "$K"/mesa-glymur-*.tar.gz 2>/dev/null | sort -V | tail -1)"
if [ -n "$MESA" ]; then
    echo "== installing $(basename "$MESA")"
    sudo bash "$K/install-mesa.sh" "$MESA"
    if [ "$SYSTEM_MESA" = 1 ]; then
        echo "== switching the system to it"
        sudo mesa-glymur-run --system on
        mesa-glymur-run --desktop off >/dev/null 2>&1 || true
    fi
fi

if [ -f "$K/glymur-cpufreq.service" ]; then
    echo "== installing the cpufreq boot service"
    sudo bash "$K/install-cpufreq-service.sh"
fi

# lscpu with the Oryon-2 part ID (util-linux PR #4657), beside Ubuntu's.
if [ -f "$K/lscpu-oryon2.tar.gz" ]; then
    echo "== installing lscpu with the Oryon-2 part ID into /usr/local"
    L=/usr/local/lib/glymur-lscpu
    sudo rm -rf "$L"
    sudo mkdir -p "$L"
    sudo tar -xzf "$K/lscpu-oryon2.tar.gz" -C "$L" --strip-components=1 lib/
    sudo tar -xzf "$K/lscpu-oryon2.tar.gz" -C /usr/local/bin lscpu
    echo "as user: $(lscpu | grep 'Model name')"
    echo "as root: $(sudo lscpu | grep 'Model name' | head -1)"
fi

# GPU monitor, scripts/linux/build-adrenotop.sh. A packaged nvtop is separate.
if [ -f "$K/adrenotop.tar.gz" ]; then
    echo "== installing adrenotop, the GPU monitor, into /usr/local"
    sudo tar -xzf "$K/adrenotop.tar.gz" -C /usr/local
    /usr/local/bin/adrenotop --version | sed -n 1p
fi

# EFI variables: read-only from -17, read-write from -20 (the owner allowed
# writes on 2026-11-09; notes/docs/kernel-20-plan-2026-11-09.md).
EFI_LINE='efivarfs /sys/firmware/efi/efivars efivarfs rw,nosuid,nodev,noexec 0 0'
if ! grep -qxF "$EFI_LINE" /etc/fstab; then
    echo "== mounting efivarfs read-write from the next boot on"
    sudo cp -n /etc/fstab /etc/fstab.before-glymur-20
    sudo sed -i '/^efivarfs /d' /etc/fstab
    echo "$EFI_LINE" | sudo tee -a /etc/fstab
fi

# From -28 (owner, 2026-12-15): Ubuntu's defaults for EFI pstore,
# grub-install and fwupd. Nothing is installed or flashed here.
PSTORE_CONF=/etc/modprobe.d/glymur-efi-pstore.conf
if [ ! -f "$PSTORE_CONF" ]; then
    echo "== EFI pstore on (kernels up to -28 build it default-off)"
    echo 'options efi_pstore pstore_disable=0' | sudo tee "$PSTORE_CONF" >/dev/null
fi
if dpkg-divert --list /usr/sbin/grub-install | grep -q local; then
    echo "== grub-install: removing the no-op diversion"
    sudo rm -f /usr/sbin/grub-install
    sudo dpkg-divert --local --rename --remove /usr/sbin/grub-install
fi
HELD=$(apt-mark showhold | grep -E '^(grub|shim)' || true)
if [ -n "$HELD" ]; then
    echo "== releasing the hold on: $(echo $HELD)"
    echo "$HELD" | xargs sudo apt-mark unhold >/dev/null
fi
if [ "$(systemctl is-enabled fwupd.service 2>/dev/null)" = masked ]; then
    echo "== fwupd: unmasked (updates still need fwupdmgr update)"
    sudo systemctl unmask fwupd.service fwupd-refresh.service fwupd-refresh.timer
    sudo systemctl preset fwupd-refresh.timer
fi

# s2idle only (from -21): on -20 every "deep" attempt failed in the firmware
# (PSCI system suspend, -95) before falling back, and one hung. systemd's
# MemorySleepMode keeps it from trying; the kernel command line is unchanged.
SLEEP_CONF=/etc/systemd/sleep.conf.d/glymur-s2idle.conf
if [ ! -f "$SLEEP_CONF" ]; then
    echo "== suspend: s2idle only"
    sudo install -d "$(dirname "$SLEEP_CONF")"
    printf '[Sleep]\nMemorySleepMode=s2idle\n' | sudo tee "$SLEEP_CONF" >/dev/null
fi

# From -38 the Wi-Fi firmware stays up during a sleep, as on Windows: a wake
# is 3 s shorter (notes/docs/windows-answers-2026-12-27.md). 8 = magic packet, the
# condition that never comes by itself. Off: delete the file, restart.
WOW=/etc/NetworkManager/conf.d/90-glymur-wowlan.conf
if [ ! -f "$WOW" ]; then
    echo "== Wi-Fi: the firmware stays up during sleep"
    printf '[connection-glymur-wowlan]\nmatch-device=type:wifi\nwifi.wake-on-wlan=8\n' | sudo tee "$WOW" >/dev/null
fi

# The memory monitor asks every 2 ms, 2600 interrupts a second, only to report
# what the hardware has already chosen; 1000 ms saved about 0.5 W when idle
# (notes/docs/runbook-results-31-2026-12-17.md). A timer: the attribute appears only
# after the driver has started.
echo "== memory monitor: every 1000 ms instead of 2 ms, 30 s after each boot"
sudo tee /etc/systemd/system/glymur-memlat.service >/dev/null <<'UNIT'
[Unit]
Description=Glymur: ask the memory monitor every 1000 ms instead of 2 ms

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for f in /sys/class/devfreq/*/polling_interval; do [ "$(cat "$f")" = 2 ] && echo 1000 > "$f"; done; true'
UNIT
sudo tee /etc/systemd/system/glymur-memlat.timer >/dev/null <<'UNIT'
[Unit]
Description=Glymur: memory monitor interval after boot

[Timer]
OnBootSec=30

[Install]
WantedBy=timers.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable glymur-memlat.timer

# Cameras: at login WirePlumber is faster than logind's access list and skips
# them; the group does not depend on it (notes/docs/not-wired-up-2026-12-25.md).
if ! id -nG "$USER" | grep -qw video; then
    echo "== cameras: $USER joins the group video"
    sudo usermod -aG video "$USER"
fi

# The EC ignores a set backlight level, so systemd's restore fails each boot.
sudo systemctl mask 'systemd-backlight@leds:platform::kbd_backlight.service' 2>/dev/null || true

# libinput before 1.33 has no rule for I2C keyboards, so it does not ignore
# the touchpad while typing (notes/docs/camera-shutter-presence-2026-12-15.md).
QUIRKS=/etc/libinput/local-overrides.quirks
if ! grep -qsxF '[I2C Keyboards]' "$QUIRKS"; then
    echo "== touchpad: ignored while typing, from the next login on"
    sudo install -d "$(dirname "$QUIRKS")"
    printf '\n[I2C Keyboards]\nMatchUdevType=keyboard\nMatchBus=i2c\nAttrKeyboardIntegration=internal\n' |
        sudo tee -a "$QUIRKS" >/dev/null
fi

if [ -d "$K/boot-logo" ]; then
    echo "== the firmware's boot logo for plymouth"
    sudo bash "$K/install-boot-logo.sh"
fi

if [ -d "$K/audio" ]; then
    echo "== installing the audio topology and UCM profile"
    sudo bash "$K/install-audio.sh"
fi

# qcom-next's FROMLIST adaptive NVMe link-rate switching (not in mainline)
# fails every few seconds here (Gen5, -11), freezing NVMe I/O each time, and
# has no suspend hook; its timer can retrain the link while PCIe suspends.
# Off from -21 at run time; -22 builds without it.
RULE=/etc/udev/rules.d/90-glymur-nvme-speed.rules
if [ ! -f "$RULE" ]; then
    echo "== NVMe: adaptive link-rate switching off"
    echo 'ACTION=="add|change", SUBSYSTEM=="nvme", KERNEL=="nvme[0-9]*", ATTR{speed/enable}="0"' |
        sudo tee "$RULE" >/dev/null
fi
for f in /sys/class/nvme/nvme*/speed/enable; do
    [ -w "$f" ] || [ -e "$f" ] || continue
    echo 0 | sudo tee "$f" >/dev/null && echo "$f: $(cat "$f")"
done

# From -29 the RTC is the PMK8850's (rtc-pm8xxx) plus an offset in
# Qualcomm's RTCInfo UEFI variable, as on HP's EliteBook X G2q
# (notes/docs/rtc-2026-12-16.md). HP's firmware never creates RTCInfo: create
# it once, with the offset measured on -26 (counter + 1786159739 s = UTC),
# in GPS time as rtc-pm8xxx stores it. The last eight bytes stay zero, so
# Windows' qcpmicapps8480.sys keeps ignoring the variable. rtc-pm8xxx keeps
# the offset up to date in UTC; Windows keeps its own clock in the ADSP.
if [ -d "$K/rtc" ]; then
    echo "== RTC: the PMK8850 counter with Qualcomm's RTCInfo offset"
    V=/sys/firmware/efi/efivars/RTCInfo-882f8c2b-9646-435f-8de5-f208ff80c1bd
    if [ -e "$V" ]; then
        echo "RTCInfo exists: $(sudo od -An -tx1 "$V" | tr -s ' ')"
    elif grep -qE '^efivarfs [^ ]+ efivarfs rw' /proc/mounts; then
        # attributes NV|BS|RT, then offset_gps 1470194939 (le32), 8 zero bytes
        # one write, as efivarfs needs and check-efivars-write.sh does it
        sudo sh -c 'printf "\007\000\000\000\373\144\241\127\000\000\000\000\000\000\000\000" > "$1"' sh "$V" &&
            echo "RTCInfo created: $(sudo od -An -tx1 "$V" | tr -s ' ')"
    else
        echo "efivarfs is not read-write: reboot once and run this again for RTCInfo" >&2
    fi
    sudo install -m 0644 "$K/rtc/85-glymur-rtc.rules" /etc/udev/rules.d/
    sudo install -m 0644 "$K/rtc/glymur-rtc-hctosys@.service" /etc/systemd/system/
    sudo install -m 0755 "$K/rtc/glymur-rtc-hctosys" /usr/local/sbin/
    sudo systemctl daemon-reload
    sudo udevadm control --reload
    # Linux's offset is its own: keep the RTC in UTC (-28 set local time).
    if grep -qx LOCAL /etc/adjtime 2>/dev/null; then
        sudo timedatectl set-local-rtc 0 2>/dev/null || true
    fi
    echo "RTC time is read and written as: $(grep -qx LOCAL /etc/adjtime 2>/dev/null && echo local || echo UTC)"
fi

# GNOME shows the backlight level itself; the timeout (hold F5) needs this
# extension. A new extension loads at the next login on Wayland.
EXT=kbd-backlight-timeout-osd@hp-omnibook-5
if [ -d "$K/gnome-shell/$EXT" ]; then
    echo "== GNOME extension: the keyboard backlight timeout OSD"
    D="$HOME/.local/share/gnome-shell/extensions/$EXT"
    mkdir -p "$D"
    cp "$K/gnome-shell/$EXT/"* "$D/"
    cur=$(gsettings get org.gnome.shell enabled-extensions 2>/dev/null)
    case "$cur" in
        *"'$EXT'"*) ;;
        "@as []"|"[]"|"") gsettings set org.gnome.shell enabled-extensions "['$EXT']" ;;
        *) gsettings set org.gnome.shell enabled-extensions "${cur%]}, '$EXT']" ;;
    esac
    echo "enabled from the next login: $(gsettings get org.gnome.shell enabled-extensions 2>/dev/null)"
fi

echo "== test tools from Ubuntu (glxinfo/eglinfo, vulkaninfo/vkcube, glmark2, kmscube, i2c-tools, libinput-tools)"
sudo apt-get install -y mesa-utils mesa-utils-bin vulkan-tools glmark2-es2-wayland kmscube i2c-tools libinput-tools ||
    echo 'apt failed (offline?); install them later, check-mesa.sh names them'

for f in check-gpu-test.sh check-mesa.sh charging-watch.sh check-usb.sh check-ec.sh gpu-corruption-test.sh \
         check-audio.sh check-headset.sh watch-audio.sh check-battmgr-notify.sh check-video.sh video-frames.py check-video-formats.py check-video-options.py \
         check-display.sh check-hotkeys.sh ec-event-capture.sh dump-efivars.sh          check-suspend.sh check-dsp-stall.sh check-power-devices.sh check-cpu-clock.sh check-rtc.sh check-efivars-write.sh check-npu.sh setup-npu.sh npu-caps.c \
         check-chid.sh stubble-hwids.py check-dt-audit.sh check-scmi-raw.sh check-memlat-power.sh check-speaker-cycle.sh \
         check-tpm-read.sh glymur_tpm_read.ko \
         check-npu-run.sh check-devices.sh check-adrenotop.py test-42.sh test-wake-timer.sh test-wifi-board.sh check-headset-sides.py test-39-follow-up.sh test-usb-a-repeater.sh check-cpu-boost.sh check-dsp-leak.py record-sleeps.py check-pdp-table.py check-idle.sh check-power.sh collect-logs.sh; do
    if [ -f "$K/$f" ]; then cp "$K/$f" "$HOME/$f"; fi
done
# The WirePlumber rule for a boot with Iris on: kept aside, never installed.
if [ -d "$K/iris-test" ]; then
    mkdir -p "$HOME/glymur-iris-test"
    cp "$K/iris-test/"*.conf "$HOME/glymur-iris-test/"
fi
sync
echo
echo "Done. Reboot into \"Ubuntu on SSD\", log in, connect Wi-Fi and run"
echo "  sudo bash ~/test-42.sh"
echo "docs/linux-runbook-42-2027-01-02.md has all steps. If it does not start,"
echo "\"Ubuntu on SSD: fallback\" is the kernel and device tree you run now."
[ ! -x /usr/local/bin/adrenotop ] || echo "The GPU monitor is adrenotop; its check, any time: sudo python3 ~/check-adrenotop.py"
echo "If the desktop is still corrupted, press Ctrl+Alt+F3, log in, and run"
echo "  bash ~/gpu-corruption-test.sh"
if [ "$SYSTEM_MESA" = 1 ] && [ -n "$MESA" ]; then
    echo "If the desktop does not come up, press Ctrl+Alt+F3, log in, and run"
    echo "  sudo mesa-glymur-run --system off && sudo reboot"
fi
