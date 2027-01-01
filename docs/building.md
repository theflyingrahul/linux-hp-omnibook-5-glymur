# Building

What has to be built, and how. All of it runs on arm64 Linux: the laptop itself, or Ubuntu in WSL on its Windows side.
First get the sub-repositories; without them the scripts stop and say so:

    git submodule update --init

## Kernel and device tree

    bash scripts/linux/setup-native-kernel-build.sh ~/src
    GLYMUR_SUFFIX=-N bash scripts/linux/build-qcom-next-glymur.sh \
        ~/src/linux-qcom-next-glymur ~/src/build-glymur "$(nproc)"

- The first fetches Qualcomm's qcom-next kernel at the pinned commit, about 250 MB, and applies
  [`patches/`](../patches/README.md). It names any package that is missing.
- The second builds the kernel, its modules and the [device tree](../dts/README.md), and checks that the tree touches no
  forbidden pin. The result is `glymur-kernel-7.4.0-glymur-N.tar.gz`.
- **Use a new number for every kernel you install.** Replace `-N` with `-40`, then `-41`, and so on.

How long it takes: 9 minutes on 32 rented cores (below). In WSL, two full builds with 4 jobs took 71 and 87 minutes; with 10
jobs about half of that is likely, but not measured. On the laptop's own Linux it has not been measured either. Memory is not
a concern: 32 jobs used 10 GB at most.

To build on a rented machine that is deleted afterwards, for about $0.10: [`scripts/aws/`](../scripts/aws/README.md).

Install it on the laptop:

    sudo bash scripts/linux/glymur-ssd/install-kernel.sh ~/src/build-glymur

For a changed device tree alone, with the same kernel:

    sudo bash scripts/linux/glymur-ssd/install-kernel.sh --tree <file.dtb>

Both keep the last kernel and tree that started well as the menu's fallback.

### Moving to a newer kernel

1. Fetch qcom-next and take its newest state. Set `BASE=` in `setup-native-kernel-build.sh` and in
   `prepare-qcom-next-glymur.sh`.
2. Drop the patches it has absorbed, refresh the others, and look for new fixes in mainline.
3. Write the result into the [patch guide](../patches/README.md).

## A linux-next kernel with the upstream device tree

`scripts/linux/build-next-glymur.sh` builds it, `install-kernel.sh --next` installs it beside the daily kernel. It is for
testing what is sent to the kernel developers.

## Graphics, sound and the rest

| What | Script | Why |
| --- | --- | --- |
| Mesa | `build-mesa-glymur.sh <work dir>` | Ubuntu 26.04's Mesa does not know this GPU |
| Wi-Fi board data | `ath12k-board-add.py` | adds HP's file to the generic one. Wi-Fi also works without it. Do not publish the result |
| NPU library | `build-fastrpc-npu.sh` | HP's firmware needs a patched one |
| GPU monitor | `build-adrenotop.sh` | optional |
| EC driver alone | `make` in [`drivers/ec`](../drivers/ec/README.md) | to work on the driver without building a kernel |

All are in `scripts/linux/`, described in its [README](../scripts/linux/README.md). Sound needs no build for a normal
installation: the topology and profile are in `boards/hp-omnibook-5-16-bf1xxx/audio/`.

## Fedora

`scripts/linux/fedora/` makes a Fedora 45 live system and installer for this laptop, with our kernel
([steps](../scripts/linux/fedora/README.md)). It is prepared but has not been started on the laptop yet.
