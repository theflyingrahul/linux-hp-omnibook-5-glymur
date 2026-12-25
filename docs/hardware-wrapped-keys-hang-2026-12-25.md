# Hardware-Wrapped Keys: "Generate" Hangs the Laptop, December 25, 2026

First run of `check-hwkey.sh` (`docs/hardware-wrapped-keys-2026-12-24.md`), on
`7.4.0-glymur-34` with the test device tree, 33 s after boot. The laptop froze
and had to be switched off. No key was made.

## Observed

- The module loaded. ICE was in legacy mode (`hwkm_mode 0`), its clocks were on
  and `gcc_ufs_phy_gdsc` was on.
- The test's log ends at "1. generate a key". Neither a result nor an error
  followed.
- The module's "generate: calling" message is not in the journal, and no kernel
  message follows the module load.
- Other programs logged for about 64 s more, with a growing number of timeouts.
  Then the journal ends. There is no crash record.

## Reading (inferred, not proven)

The secure-world call "generate" (service `0x10`, command 8) most likely never
returned and kept its CPU. The other CPUs then stopped one by one as they
waited for it. The missing message fits: the kernel wakes the log reader from
an interrupt on the same CPU, which no longer took any.

So the firmware reporting the call as available does not mean that it works.
Missing power is not the reason, as far as Linux can see it. Not known: whether
the call needs HWKM mode (`qcom_ice.use_wrapped_keys=1`), or something that
only a machine with UFS storage sets up.

## What Windows does (read on December 25)

- **The test used the crypto engine of a storage block this laptop does not
  use.** Linux's engine is the UFS one (`0x1d88000`). HP's ACPI shows the UFS
  controller (`UFS0`) only on machines with UFS storage, and Windows does not
  list it here: the SSD is NVMe.
- Windows' driver (`qcice8480.sys`, `ACPI\QCOM103D`) has two other engines, at
  `0x1b63000` and `0x1ba3000`, next to the PCIe controllers. Its settings are
  about NVMe queues, and it is turned off (`IceEnable` is 0).
- Of the four key calls and "set key" (5), only the number of "set key" is in
  that driver. No Windows driver with "generate" (8) was found: the one other
  match, `qcadcm8480.sys`, is the audio driver, whose DSP commands look alike.

So nothing shows that "generate" works on this laptop, and a secure world that
waits for the unused UFS block would explain the hang (inferred, not proven).

## Consequences

- Do not repeat the test as it is. The restart, power-off and `--unpowered`
  tests need a key and are not possible.
- First look, then call: `check-hwkey.sh status` reads whether the key manager
  finished starting, without making a key
  (`docs/windows-firmware-study-2026-12-25.md`, section 6). Not run yet.
- Trying HWKM mode may hang the laptop in the same way, and it would drive the
  same unused engine. Only if the status says the key manager has started, and
  only when the owner agrees. For the SSD the engines next to the NVMe
  controller would be needed, which Linux does not describe.
- `test-34.sh` had not marked the key steps as able to hang, so it would have
  repeated this one. It now marks them and recognizes this run by its
  unfinished log.
- The test ran first because the boot used the test device tree. The display,
  Wi-Fi, EC and suspend tests of `-34` have not run yet.
