# Upstream check, 2026-12-15

The first check since kernel `-26` (2026-11-21). The base move and the
patches it changes are in `patches/README.md` ("Base move for `-27`"). This
note covers what was posted or accepted for Glymur and Mahua since
2026-11-20 and what it means for this laptop.

Sources: qcom-next `65efa5be073d` (`qcom-next-7.4-rc5-20261209`), mainline
`v7.4-rc7`, linux-next `next-20261214`, and Patchwork (linux-arm-msm,
linux-phy, linux-usb, linux-sound, platform-driver-x86).

## Taken for `-27`

Ten accepted fixes (`backports/0092–0101`) and v4 of the Mahua Iris node
(`backports/0090`). The list and the reasons are in `patches/README.md`.

## Headset: the accepted SoundWire multi-master binding differs from ours

Srinivas Kandagatla's "enable WCD9378 headset and DisplayPort audio on
Glymur boards" (v2, 2026-11-27) is in linux-next, together with the
SoundWire multi-master driver support:

- `3625c55003` adds the LPASS RX/TX macros, `lpass_audiocc`/`lpasscc` and
  `swr1`/`swr2` to `glymur.dtsi`;
- `55207a5b69` and `b6d625cb2a` add multi-master support and MM_SYNC to the
  SoundWire driver;
- `066500bcc1` wires the WCD9378 on the Mahua ThinkPad T14s Gen 7, and
  `a22a0b50b1` on the Glymur CRD.

The accepted binding describes the pair as `qcom,multi-master-mode =
"primary"` on `swr2` and `"dependent"` on `swr1`, with
`qcom,multi-master-peer` and `num-lanes = <2>` on each. The codec node is
`codec@0,3`, with `qcom,port-mapping = <2 2 3 4 5 6 7 8>`.

qcom-next, including the new base, still carries the earlier FROMLIST form:
`qcom,secondary-lanes` on `swr2`, `#qcom,swrm-lane-cells` on `swr1` and
`qcom,ports-lane-control`. Our test tree follows that form, as the CRD in
qcom-next does, so the `-26` headset node keeps working on `-27`. It has to
move to the accepted form when qcom-next takes it (7.5 at the latest).

The headset still plays with left and right possibly swapped, and jack
detection and the button do not work (`docs/runbook-results-23-2026-11-21.md`,
`docs/headset-2026-11-21.md`). Porting the accepted driver and device
tree is the obvious next headset test. It replaces qcom-next's FROMLIST lane
code in `drivers/soundwire/qcom.c`, so it needs its own test build.

## USB3 PHY tuning for Glymur (posted, not reviewed)

Tapas Rana's "qmp-combo: tune glymur USB3 PLL bias and PCS power state"
(2026-12-11) programs two registers the Glymur tables leave at reset:
`QSERDES_V8_USB43_COM_CMN_IETRIM` 0x20 → 0x0a (PLL bias trim) and
`QPHY_V8_PCS_USB_POWER_STATE_CONFIG2` 0x0d → 0x3d. It cites PLL lock margin
and jitter. Every USB3 port here goes through `qcom,glymur-qmp-usb3-dp-phy`,
including the USB-A port whose SuperSpeed link has dropped on two boots
(`docs/usb-a-superspeed-2026-11-11.md`). It is a candidate for the test
tree's kernel. It has no review yet and changes all three ports, so it is
not in `-27`.

## DisplayPort PHY

Nabige Aala's "qmp-combo: update DP PHY PLL programming on Glymur" is at
v7 (11 patches, 2026-12-09). On 2026-10-21 the laptops tree's v5 did not
merge with qcom-next's older copy (`patches/README.md`, kernel `-16`).
External DisplayPort is still off here; v7 is the version to try when it
is turned on.

## Board precedents

- **HP OmniBook X 16-cp1** (Jeff Roach, v7, 2026-12-07; no review yet): a
  Mahua HP laptop with keyboard, touchpad, touchscreen, NVMe, Wi-Fi, both
  USB-C ports, USB-A (`usb_2`, no repeater, as here), the camera, an eDP
  panel with DP-AUX backlight, ADSP/CDSP, speakers and microphones. Its lid
  switch is TLMM GPIO 92; ours comes from the EC. It declares no PMIC
  regulators, only fixed rails. Its values are for comparison only: nothing
  from it goes into our device tree without evidence from this laptop.
- **HP OmniBook X 14-kr1xxx** (Manivannan Sadhasivam, 2026-12-01): Kalambo,
  the 6-core Mahua part; same layout of input buses (I2C0, I2C4, I2C8).
- **Lenovo ThinkPad T14s Gen 7** (Mahua) is in linux-next with the headset,
  the touchscreen, the HDMI port and the Wi-Fi/BT M.2 connector. It is the
  closest accepted reference for our board series, which stays held for the
  regulators.
- **Lenovo Yoga Slim 7x (Glymur)**: its EC binding (`97b5b2c776`) and board
  EC node (`b58098d4bf`) are in linux-next. For our EC driver: the T14s EC now keeps its
  interrupt off while suspended (`e5340c0623`), and the embedded-controller
  bindings no longer require `#address-cells`/`#size-cells` (`72d23fb7a7`).

## Board device trees: where they stand

Accepted (in linux-next `next-20261214` through Bjorn Andersson's qcom tree),
with what each enabled when it was merged:

| Board | SoC | First added | Enabled at merge | Left out |
|---|---|---|---|---|
| ASUS Zenbook A16 UX3607OA | Glymur (SiP) | 2026-08-02 | audio, GPU, display, HDMI, input, lid, LEDs, charging, Type-C, Type-A, SD, Wi-Fi, BT | touchscreen untested |
| HP EliteBook X G2q | Glymur | 2026-08-31 | eDP, 2x Type-C, USB-A, NVMe, Wi-Fi, BT, input, GPU, audio, RTC, CDSP | DP needs the DP PHY series |
| Lenovo Yoga Slim 7x Gen 11 | Glymur | 2026-09-10 | audio, GPU, display, input, LED, charging, Type-C, Wi-Fi, BT | modem untested |
| ASUS Zenbook A14 UX3407NA | Glymur | 2026-09-16 | hardware listed, no working list | — |
| Lenovo ThinkPad T14s Gen 7 | Mahua | 2026-09-29 | eDP, audio, DP audio, Type-C, Wi-Fi, BT, NVMe, input, lid, camera, fingerprint | WWAN untested |
| ASUS Ascent QN10 (desktop) | Glymur | 2026-11-16 | — | — |
| HP OmniBook Ultra 14-kg0xxx | Glymur | 2026-12-02 | eDP, 3x Type-C, NVMe, Wi-Fi, BT, input, GPU, audio, RTC, ADSP/CDSP, cameras | — |

The CRD, QCB and SiP reference boards (Glymur, Mahua, Kalambo) are in too,
and the Microsoft Surface Laptop 8 13.8" has a Mahua compatible in
`qcom.yaml`. Under review: the HP OmniBook X 16-cp1 (Mahua, v7, 2026-12-07,
no comments on v7) and the HP OmniBook X 14-kr1xxx (Kalambo, v1,
2026-12-01, small comments).

None of them waited for everything. DisplayPort, the modem, the
touchscreen or the headset were left untested or undescribed, and later
patches add them (the WCD9378 headset went into the CRD, the T14s and the
Zenbook A16 on 2026-12-03 as separate patches). The OmniBook Ultra went from
v1 (2026-08-30) to merged in three versions.

Review points that recur on these boards:
- drop `status = "okay"` for nodes the SoC `.dtsi` already enables (GPU,
  GMU);
- sort the TLMM children by GPIO number;
- check the regulators against the laptop's own ACPI votes (Konrad
  Dybcio asked the OmniBook X 16 author for exactly this);
- no `Assisted-by` line in commits (the OmniBook Ultra was asked to drop
  it).

**The common Glymur grid.** Since 2026-11-09 `mahua.dtsi` includes
`glymur-cob.dtsi` (`6fdce1f4a1`), which declares the SoC-side PMIC rails and
supplies for every Mahua board. That removes the reason our board series
was held on 2026-11-09 (dtbs_check wanted the PHY supplies). The rails
against HP's votes: `docs/regulators-cob-2026-12-15.md`.

**Ours, in upstream form on `next-20261214`:** the `qcom.yaml` compatible,
the QSEECOM allow-list entry and the board device tree. It covers input
and lid, the eDP panel, GPU, ADSP/CDSP with charging, both USB-C ports,
USB-A, the camera, NVMe, Wi-Fi, speakers and microphones. It passes
`dt_binding_check`, `dtbs_check` (no warnings) and the TLMM allow-list, and
`checkpatch --strict` reports only the missing sign-off and the usual
MAINTAINERS note. The EC node waits for the EC driver's v2 and goes in its
own patch, as the Yoga Slim 7x did. Bluetooth waits for the QCC2072 binding.

## Smaller items, not taken

- PMK8850 LPG/PWM (Srinivas Kandagatla, v2): the T14s backlight. Ours is
  DP-AUX.
- `smem_dramc` DRAM frequency overflow on Glymur (posted 2026-12-13,
  reviewed): DRAM frequency reporting only.
- `qmp-pcie` `vdda-refgen` supply for Glymur (v5): bears on the regulators
  the board series needs.
- linux-next's dwc3-qcom suspend changes (`a6c9063e2f`, `b8a269b6d9`,
  `b39754cc01`, `7de1b8c87e`): they overlap `backports/0079` and `0084`.
  They should be looked at together with the suspend work, not one at a
  time.
- Glymur CAMSS/CCI, OOBMSS, LPASS clock controllers, UFS and PCIe3a on the
  QCB boards: not used here.
