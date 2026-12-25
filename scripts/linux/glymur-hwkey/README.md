# Hardware-wrapped key test

`glymur_hwkey.c` calls the secure world's wrapped-key functions through the
kernel's ICE driver (`drivers/soc/qcom/ice.c`), so the test needs no change to
the kernel and makes no secure-world call of its own. Background and call
layouts: `docs/hardware-wrapped-keys-2026-12-24.md`. Run it with
`scripts/linux/glymur-ssd/check-hwkey.sh`.

Files in `/sys/kernel/debug/glymur-hwkey/`:

- `status` (read): the version, self-test and key manager status registers. No
  firmware call and no write, so this comes first;
- `generate` (read; hung the laptop on `-34`): makes a new key and returns its long-term blob;
- `derive` (write a long-term blob, then read): prepare and derive, with return
  values and SHA-256 fingerprints. The secret itself never leaves the module;
- `power` (read or write): `enable` does the ICE setup of a storage driver;
  `clocks-off`, `domain-off` and `on` need `allow_unpowered=1` and can hang
  the machine.

ICE is found through a `qcom,ice` phandle in a node of the module's own,
because its only user in the device tree is the UFS host, which this laptop
does not have.

Build against the tree and output directory of the running kernel, and sign
with that build's key:

    make -C <source> O=<output> M=$PWD ARCH=arm64 CROSS_COMPILE=... modules
    <output>/scripts/sign-file sha512 <output>/certs/signing_key.pem \
        <output>/certs/signing_key.x509 glymur_hwkey.ko
