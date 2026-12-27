# Kernel -38: causes of what is still wrong, December 27, 2026

Read on the Windows side from the logs in `captures/2026-12-27-k38/`, the source of `-38`, Windows'
drivers and linux-next `next-20261221`. Results: `docs/runbook-results-38-2026-12-27.md`.
**Nothing here is built or tested yet.**

## The 5 s rhythm asleep is gone

The lowest state was entered twice in each sleep on `-38`, up to 83 s long. On `-37` it was 26 times
in 125 s and 95 times in 475 s. So telling the charger firmware about standby
(`backports/0164` to `0166`) works. The power it saves is not measured yet.

## Wi-Fi's page fault

- Windows' driver (`qcwlancol8480.sys`, `ol_wow_enable`) sends the same command as Linux to put the
  firmware to sleep, but with **flag `0x100`** set. `ath12k` sends 0.
- Qualcomm's public header `wmi_unified.h` names it `WMI_WOW_FLAG_FORCED_DPD_LOCK`, "Flag to force
  DPD lock". Read as: keep the firmware's paged memory in place while asleep. That fits a wake
  for a page fault, but the header does not spell out DPD.
- Windows only has a name for this wake reason (`WOW_REASON_PF`); no special handling was found.
- For `-39`: set the flag for this chip.

## A power leak in the USB-C charger chip

Upstream took "phy-qcom-eusb2-repeater: Fix SMB Power leakage issue" (`a6d71ecf65b`): on Glymur the
SMB2370 draws power after the USB PHY is shut down, unless its repeater is switched off too.
qcom-next had the first version and **reverted it on November 5** (`67605fd13610`), because it no
longer compiled. The bases of `-18` to `-24` had it; it is missing **since `-25`**, and nobody
noticed, as `patches/README.md` said it was in the base. Without it `eusb2_repeater_exit()` only
drops the supplies, which stay on here. Its share of the standby power is unknown. For `-39`: upstream's version.

## The headset jack

Checked against the source: `sdw_handle_slave_alerts()` ignores the codec's interrupts because its
class ID is 0, in linux-next too. `drafts/0012` is right in principle, and has a precedent in the
same file (`clock_reg_supported`).

## The audio DSP: still open

**Found since, and the first point below was wrong:** `docs/kernel-39-2026-12-27.md`.

- After the stall on boot `9bd42a24` Linux sent 29 more commands, and not one was refused by the
  transport. If the DSP no longer took messages, its receive buffers should have run out. That
  speaks **against** the message layer and for the audio software behind it, but how many buffers
  there are is not known.
- The memory dump should show which thread waits for what. The recorder shows whether each
  command is taken.
- Not from `-38` alone: the same two services went silent on `-17` and `-36`.

## CPU speed

The registers of Windows work. Open for the driver: what counts when the cores of a cluster ask for
different speeds, whether a request outlasts a sleep, and whether the firmware limits heat and
power by itself at 3.4 and 4.7 GHz. Linux must know the last one before it uses the top levels.

## The test with everything plugged in

It asked for the lid to start the sleep. logind ignores the lid while a second screen is connected,
so that could not have worked. The script now starts the sleep itself, with the lid open. Its power
figure also counted 25 s awake; it no longer does.
