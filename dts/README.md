The HP OmniBook 5 16-bf1xxx device tree is in `qcom/`:

- `mahua-hp-omnibook-5-bf1xxx.dtsi`: the shared board description;
- `mahua-hp-omnibook-5-bf1xxx.dts`: the full tree, everything the laptop has
  that works or is being worked on. Until kernel `-37` there were a daily and a
  test variant, and one for the reserved pins; `-38` merged them;
- `mahua-hp-omnibook-5-bf1xxx-minimal.dts`: the fallback, without the native
  display, the GPU, audio and video, on the firmware framebuffer.

The SoC is Mahua (HP's DSDT `SDFE` 0xA8), described by Qualcomm's
`mahua.dtsi`, which itself builds on `glymur.dtsi`.

It must not be created by copying another machine's DTS wholesale. Every
board value comes from this laptop's ACPI tables, PEP power tables, HP
driver pack or Windows device tree. The current
[BIOS and ACPI audit](../docs/device-tree-bios-audit-2026-12-28.md) records
what matches, which resources are missing, and which entries are specific
to other configurations. Earlier evidence is in
`docs/device-tree-evidence-2026-09-27.md`, corrected by
`docs/device-tree-review-2026-09-28.md`. The reserved GPIOs come from HP's
TrustZone configuration (`docs/reserved-pins-2026-12-27.md`).

`scripts/linux/build-qcom-next-glymur.sh` compiles these files against the
kernel tree it builds, checks each DTB with
`scripts/linux/check-dt-gpio-allowlist.py`, and ships the DTBs with the
kernel. `scripts/linux/glymur-ssd/install-kernel.sh` installs them under
`/boot/dtbs/<release>/`, where the USB's device-tree GRUB entries find them.
