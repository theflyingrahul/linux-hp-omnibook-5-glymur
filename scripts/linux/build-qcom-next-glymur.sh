#!/usr/bin/env bash
set -euo pipefail

# Build the qcom-next boot kernel for the SSD root. See README.md.

SRC="${1:-.work/linux-qcom-next-glymur}"
OUT="${2:-.work/build/qcom-next-glymur}"
JOBS="${3:-8}"
UBUNTU_CONFIG="${UBUNTU_CONFIG:-/usr/src/linux-headers-7.0.0-30-generic/.config}"
# GLYMUR_SUFFIX gives each build its own release, e.g. 7.3.0-rc2-glymur-2.
SUFFIX="${GLYMUR_SUFFIX:-}"
case "$SUFFIX" in
    '' | -[A-Za-z0-9]*) ;;
    *) printf 'GLYMUR_SUFFIX must start with - (got %s)\n' "$SUFFIX" >&2; exit 2 ;;
esac

SRC="$(realpath "$SRC")"
mkdir -p "$OUT"
OUT="$(realpath "$OUT")"
# Empty LOCALVERSION: no "+" for an untagged tree. A fixed build user and
# host keep the build machine's name out of the version string.
MAKE=(make -C "$SRC" "O=$OUT" ARCH=arm64 "-j$JOBS" "LOCALVERSION=$SUFFIX"
      KBUILD_BUILD_USER=glymur KBUILD_BUILD_HOST=glymur-build)

cat >"$OUT/glymur.config" <<'CFG'
CONFIG_LOCALVERSION="-glymur"
# CONFIG_LOCALVERSION_AUTO is not set
CONFIG_DEBUG_INFO_NONE=y
# CONFIG_DEBUG_INFO_DWARF5 is not set
# CONFIG_DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT is not set
# CONFIG_DEBUG_INFO_BTF is not set
CONFIG_SYSTEM_TRUSTED_KEYS=""
CONFIG_SYSTEM_REVOCATION_KEYS=""
# CONFIG_MODULE_SIG is not set
# CONFIG_MODULE_SIG_FORCE is not set
CONFIG_NVME_CORE=y
CONFIG_BLK_DEV_NVME=y
CONFIG_EXT4_FS=y
CONFIG_ACPI_TABLE_UPGRADE=y
CONFIG_BLK_DEV_INITRD=y
CONFIG_GPIO_GLYMUR_ACPI=m
CONFIG_QCOM_GPI_DMA=m
CONFIG_I2C_QCOM_GENI=m
CONFIG_I2C_HID_ACPI=m
CONFIG_HID_MULTITOUCH=m
# Device-tree boot without an initramfs: built-in providers.
CONFIG_CLK_GLYMUR_GCC=y
CONFIG_CLK_GLYMUR_TCSRCC=y
CONFIG_PINCTRL_GLYMUR=y
CONFIG_INTERCONNECT_QCOM_GLYMUR=y
CONFIG_PHY_QCOM_QMP=y
CONFIG_PHY_QCOM_QMP_PCIE=y
# GPU clock controllers, built in to beat the deferred-probe timeout.
CONFIG_CLK_GLYMUR_GPUCC=y
CONFIG_I2C_HID_OF=m
CONFIG_KEYBOARD_GPIO=m
CONFIG_DRM_PANEL_SAMSUNG_ATNA33XC20=m
CONFIG_EC_HP_OMNIBOOK5=m
# EFI pstore on, as upstream and Ubuntu default it (owner, 2026-12-15; off
# from -17 to -28).
# CONFIG_EFI_VARS_PSTORE_DEFAULT_DISABLE is not set
# Kernel log in RAM that outlives a reset (ramoops@900000000), from -35.
# Built in, so it registers before the efi_pstore module, which cannot
# write from a panic on this laptop.
CONFIG_PSTORE_RAM=y
CONFIG_PSTORE_CONSOLE=y
# Headset codec (WCD9378) through the SDCA class driver, from -19.
CONFIG_SND_SOC_SDCA=m
CONFIG_SND_SOC_SDCA_CLASS=m
CONFIG_SND_SOC_WCD9378_SDCA=m
# Crypto engine core (binds the node, drops its bandwidth vote when idle) and
# TRNG, from -19. CRYPTO_DEV_QCE (=m in Ubuntu's config) is turned off:
# qcom-next 17bbb4b37bbc's drivers/crypto/qce/core.c did not compile (two
# "res" declarations); not retried on 7.4 yet.
CONFIG_QCOM_CRYPTO_CORE=m
# CONFIG_CRYPTO_DEV_QCE is not set
CONFIG_HW_RANDOM_QCOM=m
# The RTC is the PMK8850's with its RTCInfo offset (rtc-pm8xxx), from -29.
# HP's ADSP does not answer rtc-qcom-glink's time requests (-19 to -28).
CONFIG_RTC_DRV_PM8XXX=m
# CONFIG_RTC_DRV_QCOM_GLINK is not set
# qcom-next's FROMLIST adaptive NVMe link-rate switching (not in mainline),
# from -22: it failed every few seconds here and has no suspend hook.
# CONFIG_NVME_SPEED_SWITCH is not set
# IPQ PCIe PHY: qcom-next 7.4-rc3's (-25) does not compile (PHY_TYPE_PCIE
# from dt-bindings/phy/phy.h clashes with its own enum). Not on this SoC.
# CONFIG_PHY_QCOM_UNIPHY_PCIE_28LP is not set
# PMK8850 ADC (adc5-gen4, read-only), from -27: the PMH0110 temperature
# alarm's io-channels need it; it stayed deferred on -26.
CONFIG_QCOM_SPMI_ADC5_GEN3=m
# SCMI CPU frequency built in, as arm64's defconfig has it, from -28: as
# modules (Ubuntu) they loaded 6.5 s after the CPUCP mailbox, and without
# polling the performance protocol then timed out (-27's test tree).
CONFIG_ARM_SCMI_CPUFREQ=y
CONFIG_ARM_QCOM_PDP_CPUFREQ=y
CONFIG_ARM_SCMI_PERF_DOMAIN=y
# ICE and its TEE back-end built in, as arm64's defconfig has them, from -28:
# qcom-next 20261215's ICE series links qcom_ice and qcom_ice_tee both ways,
# a module dependency cycle that depmod refuses (patches/README.md).
CONFIG_TEE=y
CONFIG_MMC_SDHCI=y
CONFIG_MMC_SDHCI_PLTFM=y
CONFIG_MMC_SDHCI_MSM=y
CONFIG_QCOM_INLINE_CRYPTO_ENGINE=y
CONFIG_QCOM_ICE_TEE=y
# From -38: the charger firmware's standby setting (PMIC GLink GPIO/IO
# service, docs/windows-answers-2026-12-27.md), and ath12k's wake reasons.
CONFIG_QCOM_PMIC_GIO=m
CONFIG_QCOM_PMIC_GLINK_GIO=m
CONFIG_ATH12K_DEBUG=y
CFG

cp "$UBUNTU_CONFIG" "$OUT/.config"
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" \
    "$SRC/arch/arm64/configs/qcom.config" "$OUT/glymur.config" >"$OUT/merge.log"
"${MAKE[@]}" olddefconfig >/dev/null

missing=0
while IFS= read -r line; do
    case "$line" in
        CONFIG_*=*)
            if ! grep -qxF "$line" "$OUT/.config"; then
                printf 'config mismatch: wanted %s, got %s\n' "$line" \
                    "$(grep -E "^(# )?${line%%=*}[= ]" "$OUT/.config" || echo unset)" >&2
                missing=1
            fi
            ;;
    esac
done <"$OUT/glymur.config"
[ "$missing" -eq 0 ] || exit 1

"${MAKE[@]}" Image modules
KREL="$("${MAKE[@]}" -s kernelrelease)"
case "$KREL" in
    *-glymur"$SUFFIX") ;;
    *) printf 'unexpected kernel release %s (want *-glymur%s)\n' "$KREL" "$SUFFIX" >&2; exit 1 ;;
esac
STAGE="$OUT/stage"
rm -rf "$STAGE"
"${MAKE[@]}" INSTALL_MOD_PATH="$STAGE" INSTALL_MOD_STRIP=1 modules_install >/dev/null
cp "$OUT/arch/arm64/boot/Image" "$OUT/.config" "$OUT/System.map" "$STAGE/"

# HP DTBs, each checked against the GPIO allow-list.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CHECK="$REPO_DIR/scripts/linux/check-dt-gpio-allowlist.py"
if compgen -G "$REPO_DIR/dts/qcom/*-hp-*.dts" >/dev/null; then
    rm -f "$SRC"/arch/arm64/boot/dts/qcom/glymur-hp-omnibook-5-bf1xxx*
    cp "$REPO_DIR"/dts/qcom/*-hp-* "$SRC/arch/arm64/boot/dts/qcom/"
    mkdir -p "$STAGE/dtbs/qcom"
    python3 -c 'import libfdt' 2>/dev/null ||
        echo 'warning: python3-libfdt missing; GPIO allow-list not checked' >&2
    for dts in "$REPO_DIR"/dts/qcom/*-hp-*.dts; do
        # Lab and test DTBs are built by glymur-lab/.
        case "$dts" in *-lab.dts | *-edp-2lane.dts) continue ;; esac
        dtb="$OUT/arch/arm64/boot/dts/qcom/$(basename "$dts" .dts).dtb"
        rm -f "$dtb"
        "${MAKE[@]}" "qcom/$(basename "$dtb")" >/dev/null
        # Only the pins that HP's firmware protects and the EC reset are
        # reserved, plus, in the fallback, the three eDP pins that the firmware drives.
        pins=4-5,10-11,44-47,65
        case "$dts" in *-minimal.dts) pins=$pins,18,70,119 ;; esac
        args=(--protected "$pins")
        if python3 -c 'import libfdt' 2>/dev/null && ! python3 "$CHECK" "${args[@]}" "$dtb" >/dev/null; then
            python3 "$CHECK" "${args[@]}" "$dtb" | grep FAIL >&2
            exit 1
        fi
        cp "$dtb" "$STAGE/dtbs/qcom/"
    done
fi
tar -C "$STAGE" -czf "$OUT/glymur-kernel-$KREL.tar.gz" .
printf 'kernelrelease=%s\n' "$KREL"
sha256sum "$STAGE/Image" "$OUT/glymur-kernel-$KREL.tar.gz"
