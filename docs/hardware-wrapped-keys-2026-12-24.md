# Hardware-Wrapped Keys: What the Firmware Offers and a Test, December 24, 2026

Goal: let the chip hold a root secret, so that it is not on the SSD in plain
text. This needs no TPM. **Nothing here has run on the laptop yet.**

## What is known

- The boot log since `-27` shows ICE v4.0.3 with HWKM v2 and "Not using HWKM.
  Supporting raw keys only." The driver prints this only when the firmware
  reports all four calls below as available. That they work is not shown.
- A wrapped key exists in two forms. The long-term blob can be stored. "Prepare"
  wraps it again with a key that changes at each boot, and "derive" gives a
  32-byte software secret from that form.

## Call layouts (from `drivers/firmware/qcom/qcom_scm.c`)

SMC service `0x10`, owner SIP. Buffers are physical addresses. "RO" and "RW"
are the argument types in the call's `arginfo`.

| Call | Command | Arguments | `arginfo` |
| --- | --- | --- | --- |
| derive | 7 | ephemeral blob, size, secret, 32 | RW, VAL, RW, VAL |
| generate | 8 | long-term blob, size | RW, VAL |
| prepare | 9 | long-term blob, size, ephemeral blob, size | RO, VAL, RW, VAL |
| import | 10 | raw key, size, long-term blob, size | RO, VAL, RW, VAL |

Blobs are 100 bytes with HWKM v2. The driver returns `-EBADMSG` where the call
returned `-EIO` or `-EINVAL` in prepare and derive, so the test cannot tell
those two apart.

## Conditions under Linux

- **Power:** the ICE driver turns both clocks (`GCC_UFS_PHY_ICE_CORE_CLK`,
  `GCC_UFS_PHY_AHB_CLK`) on when it probes and leaves them on, and the
  `GCC_UFS_PHY_GDSC` domain is attached with them. So a normal run is a powered
  run. ICE stays in legacy mode unless `qcom_ice.use_wrapped_keys=1` is on the
  command line.
- **SHM bridge:** the kernel is built with the bridge mode of `qcom_tzmem`, and
  its "SHM Bridge not supported" message is not in a full boot log. So the
  buffers most likely go through a bridge. Whether the calls work without one
  cannot be tested this way.

## The test

`scripts/linux/glymur-ssd/check-hwkey.sh` with the module
`scripts/linux/glymur-hwkey/`, built and signed for `-34`:

1. generate, prepare, derive; prepare and derive again: same secret?
2. a second key gives another secret; a blob with one bit flipped is refused;
3. the stored blob after a restart and after a full power-off: same secret?
4. last, on its own: clocks off, then the power domain off. This can hang the
   machine.

The key is a throwaway. Its long-term blob stays in `/var/lib/glymur-hwkey`,
readable by root only. The log has return values, sizes and SHA-256
fingerprints, never the secret. Steps: part D of
`docs/linux-runbook-34-2026-12-24.md`.

The calls look stateless, so Windows should not notice them. This is a reading
of the interface, not a proven fact.

## Next for QSEE and the TPM

1. The TPM's storage evidence from Windows: `scripts/windows/tpm-storage-evidence.ps1`,
   elevated and read-only (`docs/tpm-2026-11-09.md`).
2. A map of the secure world's apps by lookup and version query only. The
   manufacturing-mode, PlayReady and HDCP apps are left alone.
3. A first command to the TPM app only with the owner's own go-ahead and the
   BitLocker recovery key at hand.
