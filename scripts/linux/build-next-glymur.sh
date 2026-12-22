#!/usr/bin/env bash
set -euo pipefail

# Build a linux-next kernel with the upstream board series, for a one-boot
# test of the upstream device tree. See README.md.
#   GLYMUR_SUFFIX=-nN BASE_CONFIG=<.config> build-next-glymur.sh <src> <out> [jobs]
# BASE_CONFIG is a qcom-next build's .config (the last boot kernel), so the
# test changes the kernel source and the device tree, not the driver set.

SRC="${1:?usage: build-next-glymur.sh <linux-next tree> <out> [jobs]}"
OUT="${2:?usage: build-next-glymur.sh <linux-next tree> <out> [jobs]}"
JOBS="${3:-8}"
BASE_CONFIG="${BASE_CONFIG:?set BASE_CONFIG to a qcom-next build .config}"
SUFFIX="${GLYMUR_SUFFIX:?set GLYMUR_SUFFIX, e.g. -n1}"
DTB=qcom/mahua-hp-omnibook-5-bf1xxx.dtb
case "$SUFFIX" in -[A-Za-z0-9]*) ;; *) echo "GLYMUR_SUFFIX must start with -" >&2; exit 2 ;; esac

SRC="$(realpath "$SRC")"
mkdir -p "$OUT"
OUT="$(realpath "$OUT")"
MAKE=(make -C "$SRC" "O=$OUT" ARCH=arm64 "-j$JOBS" "LOCALVERSION=$SUFFIX"
      KBUILD_BUILD_USER=glymur KBUILD_BUILD_HOST=glymur-build)

cat >"$OUT/next.config" <<'CFG'
CONFIG_LOCALVERSION="-glymur"
# CONFIG_LOCALVERSION_AUTO is not set
CONFIG_DEBUG_INFO_NONE=y
# CONFIG_DEBUG_INFO_BTF is not set
CONFIG_SYSTEM_TRUSTED_KEYS=""
CONFIG_SYSTEM_REVOCATION_KEYS=""
# CONFIG_MODULE_SIG is not set
CONFIG_NVME_CORE=y
CONFIG_BLK_DEV_NVME=y
CONFIG_EXT4_FS=y
CONFIG_CLK_GLYMUR_GCC=y
CONFIG_CLK_GLYMUR_TCSRCC=y
CONFIG_CLK_GLYMUR_GPUCC=y
CONFIG_PINCTRL_GLYMUR=y
CONFIG_INTERCONNECT_QCOM_GLYMUR=y
CONFIG_PHY_QCOM_QMP=y
CONFIG_PHY_QCOM_QMP_PCIE=y
# The NVMe link's supplies are RPMh rails, and this entry has no initramfs.
CONFIG_REGULATOR_QCOM_RPMH=y
CONFIG_ARM_SCMI_CPUFREQ=y
CONFIG_EC_HP_OMNIBOOK5=m
CONFIG_RTC_DRV_PM8XXX=m
CONFIG_DRM_PANEL_SAMSUNG_ATNA33XC20=m
CONFIG_I2C_HID_OF=m
CONFIG_SYSFB=y
CONFIG_DRM_SIMPLEDRM=y
CONFIG_DRM_EFIDRM=y
CONFIG_FRAMEBUFFER_CONSOLE=y
CFG

cp "$BASE_CONFIG" "$OUT/.config"
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$OUT/next.config" >"$OUT/merge.log"
"${MAKE[@]}" olddefconfig >/dev/null

missing=0
while IFS= read -r line; do
    case "$line" in
        CONFIG_*=*)
            grep -qxF "$line" "$OUT/.config" || {
                printf 'config mismatch: wanted %s, got %s\n' "$line" \
                    "$(grep -E "^(# )?${line%%=*}[= ]" "$OUT/.config" || echo unset)" >&2
                missing=1
            }
            ;;
    esac
done <"$OUT/next.config"
[ "$missing" -eq 0 ] || exit 1

"${MAKE[@]}" Image modules "$DTB"
KREL="$("${MAKE[@]}" -s kernelrelease)"
case "$KREL" in *-glymur"$SUFFIX") ;; *) echo "unexpected release $KREL" >&2; exit 1 ;; esac

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
python3 "$REPO_DIR/scripts/linux/check-dt-gpio-allowlist.py" "$OUT/arch/arm64/boot/dts/$DTB"

STAGE="$OUT/stage"
rm -rf "$STAGE"
"${MAKE[@]}" INSTALL_MOD_PATH="$STAGE" INSTALL_MOD_STRIP=1 modules_install >/dev/null
cp "$OUT/arch/arm64/boot/Image" "$OUT/.config" "$OUT/System.map" "$STAGE/"
mkdir -p "$STAGE/dtbs/qcom"
cp "$OUT/arch/arm64/boot/dts/$DTB" "$STAGE/dtbs/qcom/"
tar -C "$STAGE" -czf "$OUT/glymur-kernel-$KREL.tar.gz" .
printf 'kernelrelease=%s\n' "$KREL"
sha256sum "$STAGE/Image" "$STAGE/dtbs/$DTB" "$OUT/glymur-kernel-$KREL.tar.gz"
