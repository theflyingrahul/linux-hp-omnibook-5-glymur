# Getting it into Linux

The goal is a standard Linux that runs on this laptop without this repository. State on 2027-01-01.

## Where things stand

| What | State |
| --- | --- |
| Device tree | [version 1](https://lore.kernel.org/r/20261227125433.396-1-theflyingrahul@gmail.com) posted on 2026-12-27; two of four patches acked. Version 2 is ready but for one boot |
| EC driver | [version 2](https://lore.kernel.org/r/20261216215233.1962-1-theflyingrahul@gmail.com) posted on 2026-12-16; its binding is reviewed. Version 3 is ready |
| I2C power leak fix | in Linux 7.3 |
| GPU memory size fix | in Linux 7.4 |
| `lscpu` names the processor | in util-linux since 2026-10-02 |
| Sound topology and profile | not submitted ([#5](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/5)) |
| Wi-Fi board data | not submitted ([#22](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/22)) |

Both new versions wait for Linux 7.5-rc1, expected in early January 2027. All patches, ours and others', are in the
[patch guide](../patches/README.md).

## What a standard kernel still lacks for this laptop

- The panel stays dark without [Bjorn Andersson's eDP fix](https://lore.kernel.org/r/20261207-glymur-edp-phy-v2-0-8248f71f56d2@oss.qualcomm.com), which is posted.
- The lid needs [an interrupt fix](https://lore.kernel.org/r/20261215-glymur-espi-fix-v1-1-a2681f511ba4@gmail.com), which is posted.
- CPU speed: the standard driver cannot switch the second cluster on HP's firmware.
- The EC driver, the headset, and the fixes for sleep.

On linux-next with the version 2 device tree, the laptop reached the desktop on 2026-12-27 with display, GPU, input, Wi-Fi, SSD, camera,
sound, charging and sleep.

## Who else uses it

[Omarchy](https://github.com/omacom/omarchy-pkgs) ships an earlier version of the device tree and of the EC driver in
its Arm kernel.

## The way in

1. Device tree and drivers go to the kernel mailing lists, then into a maintainer's tree, then linux-next, then a release.
   Qualcomm's qcom-next picks up what is posted there.
2. Test on plain linux-next, not only on our kernel, before sending.
3. Send early and say honestly what is missing. Other laptops were merged with known gaps.
4. Only the owner signs and sends.
