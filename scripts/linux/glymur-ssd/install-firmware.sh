#!/usr/bin/env bash
set -euo pipefail

# Install HP's ADSP/CDSP, video and Bluetooth firmware. See README.md.
#   sudo bash install-firmware.sh

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
FW="$REPO/boards/hp-omnibook-5-16-bf1xxx/firmware"
DEST=/usr/lib/firmware/updates

[ "$(id -u)" -eq 0 ] || { echo 'run with sudo' >&2; exit 1; }
[ -f "$FW/MANIFEST.tsv" ] || { echo 'HP firmware missing; run as yourself: git submodule update --init' >&2; exit 1; }
(cd "$FW" && awk -F'\t' '{print $1 "  " $3}' MANIFEST.tsv | sha256sum --quiet -c -) ||
    { echo 'firmware manifest mismatch; refusing' >&2; exit 1; }

# Lowercase vendor directory, as the in-tree HP boards and the upstream
# device tree use; HP is kept as a link for older kernels' device trees.
top="$DEST/qcom/glymur"
if [ -d "$top/HP" ] && [ ! -L "$top/HP" ] && [ ! -e "$top/hp" ]; then
    mv "$top/HP" "$top/hp"
fi
mkdir -p "$top/hp"
[ -e "$top/HP" ] || ln -s hp "$top/HP"
soc="$top/hp/omnibook-5-16-bf1xxx"
mkdir -p "$soc" "$DEST/qca"
adsp="$FW/qcsubsys_ext_adsp8480_4500R_HDCP_WHQL"
cdsp="$FW/qcnspmcdm8480"
install -m 644 "$adsp/qcadsp8480.mbn" "$adsp/adsp_dtbs.elf" \
    "$adsp/adspr.jsn" "$adsp/adsps.jsn" "$adsp/adspua.jsn" "$soc/"
install -m 644 "$cdsp/qccdsp8480.mbn" "$cdsp/cdsp_dtbs.elf" "$soc/"
install -m 644 "$FW/qcdx8480/qcvss8480.mbn" "$soc/"

bt="$FW/qcbluetooth8480_WHQL"
install -m 644 "$bt/clnbtfw10.tlv" "$DEST/qca/ornbtfw11.tlv"
for nvm in "$bt"/clnbtnv10.*; do
    install -m 644 "$nvm" "$DEST/qca/ornnv11.${nvm##*.}"
done
rm -f "$DEST"/qca/ornbtfw10.tlv "$DEST"/qca/ornnv10.*
ls -l "$soc" "$DEST"/qca/orn*
echo "Installed HP firmware under $DEST."
