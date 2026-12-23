# Linux runbook: linux-next test `-n3`, December 22, 2026

The second try at proving the board device tree on an upstream kernel
before it is posted. `-n1` (2026-12-17) gave a black screen and no journal
(`docs/runbook-results-31-2026-12-17.md`). Three reasons are now known:
- **it could not reach the SSD** (the likely cause, not yet confirmed by a
  boot): the NVMe link's PCIe PHY takes its supplies from RPMh regulators,
  whose driver was a module. Our daily kernels find that module in
  `/boot/initrd-glymur`; the linux-next entry loads no initramfs, so the
  kernel waited for a module on the disk it could not open. That also
  explains the missing journal;
- it had no early console, so nothing showed;
- linux-next lacks the eDP PHY fix this panel needs (2 lanes at
  2.7 Gb/s), which our own kernels carry.

`-n2` was built with the last two fixed and never staged; `-n3` fixes all
three.

| What | `-n3` |
| --- | --- |
| Kernel | linux-next `next-20261221`, configured from `-32`'s `.config`, with the EFI framebuffer console (`DRM_EFIDRM`) and the RPMh regulators (`REGULATOR_QCOM_RPMH`) built in |
| Panel | Bjorn Andersson's "phy: qcom: edp: Update v8 programming sequence" v2 (posted, reviewed) |
| Lid | Troels Vognbjerg's "glymur: Fix PDC extended SPI mapping" (posted, reviewed) |
| Board | the board series, the EC driver's v3 and the EC node, unchanged |

Package sha256 `02f3b020…` (`patches/README.md`).

Do `-33`'s runbook first (`docs/linux-runbook-33-2026-12-23.md`); this test
does not touch that kernel.

## Install

The kit is staged and verified, and the stick's `grub.cfg` is unchanged. From
`glymur-tools/kernels/`:

    bash install-from-usb.sh

It skips what is already installed. Check for `installing the linux-next
test kernel 7.4.0-next-20261221-glymur-n3`.

## Boot

At the GRUB menu choose **"Ubuntu on SSD: linux-next, upstream device tree
(test)"**, press `e`, change `loglevel=4` to `loglevel=7` and press F10.
Boot messages should appear from the start.

- **Messages, then it stops or goes dark:** photograph the last screen.
  Wait 2 minutes, note whether the keyboard backlight or caps lock reacts,
  then hold the power button.
- **No messages at all:** note that; it stopped before the console.
- Then boot "Ubuntu on SSD" and save

      journalctl --list-boots | tail -4
      journalctl -b -1 -k > ~/n3-dark.txt

  Check its first line: `Linux version` must end in `-glymur-n3`. Any other
  version means `-n3` wrote no journal and this is an older boot's log.

## If it reaches the desktop

Run all ten checks of `docs/linux-runbook-next-2026-12-17.md` ("Checks");
each one backs a claim in the patch, so note any that fails or is skipped.
Two in particular:

- the panel's link: `sudo dmesg | grep -iE "edp|link training|dp_ctrl"`,
  and that the screen comes back after it blanks and after the lid closes;
- the lid: close and open it, then
  `grep -i lid /proc/interrupts` and `journalctl -k -b | grep -i pdc`.

## Hand back

The checks' results, the photograph or `~/n3-dark.txt`, and the boot
report from `/var/log/glymur/`.
