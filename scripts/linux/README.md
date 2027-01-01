# Linux scripts

How to build things with them, step by step: [`docs/building.md`](../../docs/building.md). None of them needs root, except where it
says so, and none installs packages. Outputs go to the folder you name, or to `.work/`.

| Script | Does |
| --- | --- |
| `setup-native-kernel-build.sh` | fetches the kernel source and applies our patches |
| `build-qcom-next-glymur.sh` | builds the kernel and the device tree |
| `prepare-qcom-next-glymur.sh` | the patch step alone, for a source tree you have |
| `build-next-glymur.sh` | builds a linux-next test kernel |
| `check-dt-gpio-allowlist.py` | fails if a compiled device tree uses a reserved pin |
| `check-ec-in-sync.sh` | fails if `drivers/ec` and the EC patches differ |
| `build-mesa-glymur.sh` | builds Mesa for this GPU |
| `build-fastrpc-npu.sh` | builds the library for the NPU |
| `build-adrenotop.sh` | builds the GPU monitor |
| `ath12k-board-add.py` | adds HP's Wi-Fi board data to the generic file. Its output must not be published |
| `acdb-extract.py` | reads HP's sound calibration and writes it in the form a topology needs |
| `glymur-dsdt-osc-fix.py` | makes the ACPI override for the boot entry without a device tree |
| `fan-thermal-profile.sh` | fan, temperatures and CPU speed under load |
| `sanitize-capture.sh` | removes identifiers from a log before it is published |

| Folder | Contents |
| --- | --- |
| [`glymur-ssd/`](glymur-ssd/README.md) | installing on the laptop, and the checks that run there |
| [`glymur-acpi-input/`](glymur-acpi-input/README.md) | keyboard, touchpad and Wi-Fi for the live USB stick |
| [`fedora/`](fedora/README.md) | a Fedora live system and installer |
| [`glymur-npu-probe/`](glymur-npu-probe/README.md) | a tiny program that shows whether the NPU runs unsigned code |
| [`glymur-tpm-read/`](glymur-tpm-read/README.md) | a read-only TPM test. It can affect BitLocker: read its README first |

## Details

### `prepare-qcom-next-glymur.sh`

    prepare-qcom-next-glymur.sh <qcom-next-clone> <new-worktree> [repo-root]

Creates a qcom-next worktree at the pinned `BASE` and applies the layered
series in order:
1. `patches/kernel/upstream/qcom-next-acpi/`
2. `upstream/qcom-next/`
3. `glymur-bringup/`
4. `backports/` (one mainline fix touches a file the bring-up layer also
   changes)

See `patches/README.md`.

### `build-next-glymur.sh`

    GLYMUR_SUFFIX=-nN BASE_CONFIG=<.config> build-next-glymur.sh <linux-next tree> <out> [jobs]

Builds a linux-next kernel with the upstream board series, for a one-boot
test of the upstream device tree (`notes/docs/linux-runbook-next-2026-12-17.md`).
The configuration starts from a qcom-next boot kernel's `.config`, so the
test changes the source and the device tree, not the drivers; symbols
linux-next lacks drop out. The package holds linux-next's own
`mahua-hp-omnibook-5-bf1xxx.dtb`, checked against the GPIO allow-list, not
our own `dts/`. Install it with `install-kernel.sh --next`.

The script forces an EFI console (`DRM_EFIDRM`; linux-next has no
`SYSFB_SIMPLEFB`, and without it `-n1` showed nothing after GRUB). EFI
pstore is no help here: on `-31` a deliberate crash left no record, since
the QSEECOM variable service cannot write from a panic.

### `build-fastrpc-npu.sh`

    build-fastrpc-npu.sh [output directory]

Builds a private `libcdsprpc` for llama.cpp on the NPU, on arm64 Linux: Qualcomm's
FastRPC at a pinned commit with the Queue Monitor patch of
`n1c0la84/book4-edge-linux`, downloaded and checked by its SHA-256. It installs
nothing; the script's header says where the library goes
(`notes/docs/npu-first-work-2026-12-25.md`).

### `build-qcom-next-glymur.sh`

    GLYMUR_SUFFIX=-N build-qcom-next-glymur.sh <source> <out> [jobs]

Builds the boot kernel for the SSD root, from `~/glymur-build` in WSL or
natively on the SSD install.
- **No initramfs.** The only initrd is the early ACPI-table cpio, so NVMe,
  ext4 and the PCI/ACPI host path are built in, and so is everything between
  the kernel and the NVMe root on a device-tree boot:
    - clock, pin and interconnect controllers;
    - TCSR reference clocks;
    - the QMP PCIe PHY.
- **GPU clock controllers.** `gpucc-glymur` and `gxclkctl` are built in, so
  the GPU SMMU and GMU don't wait past the deferred-probe timeout.
- **Config.** Ubuntu's `config-7.0.0-30-generic`, then
  `arch/arm64/configs/qcom.config`, then the script's own `glymur.config`.
  The build refuses to continue if a required symbol didn't survive
  `olddefconfig`.
- **Release name.** `GLYMUR_SUFFIX` gives each build its own release
  (`7.4.0-glymur-N`), so installing it never replaces the running
  kernel's modules. An empty `LOCALVERSION` keeps the release exact.
- **Device tree.** The HP tree from `dts/qcom/` is compiled against the
  tree's `mahua.dtsi` and shipped in `stage/dtbs/qcom/`. It must pass
  `check-dt-gpio-allowlist.py`.

### `setup-native-kernel-build.sh`

    bash scripts/linux/setup-native-kernel-build.sh [src-root]

Prepares a kernel build on the laptop itself, with no Windows round trip. It
never runs sudo.
1. It checks the build prerequisites and prints the `apt` command for any
   that are missing.
2. It shallow-fetches qcom-next at `BASE` into `<src-root>/linux-qcom-next`
   (default `~/src`, about 250 MB).
3. It applies the series in `<src-root>/linux-qcom-next-glymur`.

Then build and install:

    GLYMUR_SUFFIX=-N bash scripts/linux/build-qcom-next-glymur.sh ~/src/linux-qcom-next-glymur ~/src/build-glymur "$(nproc)"
    sudo bash scripts/linux/glymur-ssd/install-kernel.sh ~/src/build-glymur

### `build-mesa-glymur.sh`

    scripts/linux/build-mesa-glymur.sh <work dir> [jobs]

Builds upstream Mesa for the Adreno X2-85 on Ubuntu 26.04 arm64. It includes
freedreno (OpenGL), turnip (Vulkan), softpipe and llvmpipe.
- **Which Mesa.** Mesa main, pinned to one commit (`COMMIT=`) and fetched
  by its hash. The kernel reports this GPU as chip `0x44060030` from kernel
  `-11` (Mahua's own entry, `notes/docs/mahua-gpu-2026-09-30.md`) and as
  `0x44070031` before. Only main knows `0x44060030` (`d09fa965`,
  2026-09-25); Mesa 26.2 knows only `0x44070031` and Ubuntu's 26.0.8
  neither. The build refuses a source without `0x44060030`. Move to a
  release once one has it.
- **llvmpipe** links against Ubuntu's LLVM 21, so this Mesa can serve the
  whole system, including boots without the GPU.
- **No root and no `apt install`.** Dependencies are fetched with
  `apt-get download`, using a private copy of the package lists, and
  unpacked into a sysroot.
    - Absolute and dangling symlinks there are retargeted to the sysroot or
      the host.
    - Static archives are removed, so a missing shared library fails the
      build instead of silently linking statically.
- **LLVM.** The sysroot's `llvm-config` is used if apt unpacked one, the
  host's otherwise, and it must be LLVM 21.
- **Packaging.**
    - Only the runtime is packaged: headers, pkgconfig and meson's
      libarchive fallback are removed.
    - The only LLVM dependency must be `libLLVM.so.21.1`.
    - Output: `mesa-glymur-<version>-<rev>.tar.gz`, installed by
      `glymur-ssd/install-mesa.sh`.
    - Revisions: 26.2.3 `-1` had freedreno, turnip and softpipe; `-2` adds
      llvmpipe. `26.3.0-devel-cec59b29-1` is Mesa main, which also needs
      `python3-yaml` and `python3-packaging`.

### `fan-thermal-profile.sh`

    [POWER_SOURCE=battery|ac] fan-thermal-profile.sh [out-dir]

The twin of `scripts/windows/fan-thermal-profile.ps1`: the same phases (60 s
idle, 60 s with every CPU busy, 120 s recovery), a 5 s interval and the same
TSV columns, so the two runs compare row by row.
- It samples the `acpi_fan` RPM (read from the EC over IC10), every thermal
  zone, CPU use, cpufreq and the AC state.
- `acpitz` zones carry their ACPI path (`\_SB_.TZ31` is "EC thermistor 1"),
  which matches the Windows instance names.
- Pass `POWER_SOURCE` by hand, because Linux cannot see the AC state yet.
