# Fedora 45 on a card or stick: live system and installer, December 27, 2026

Fedora Workstation 45 (1.4, aarch64), changed so that it runs on this laptop: kernel `-39` with its
device tree, HP's firmware, the sound profile, our Mesa and the settings of the Ubuntu install. **Not
started on the laptop yet.** How it is made: `scripts/linux/fedora/`.

## Start it

It is on the 16 GB partition `FEDORA45` of the Ubuntu stick; the SD card meant for it was faulty.

1. Plug the stick into the **right USB-A port** and take the SD card out: it has the same label.
2. Start from the stick as for Ubuntu and take the last entry, "Fedora 45 for this laptop: try or install".
3. A second menu opens. Take its first entry. If the stick drops out while Fedora runs, take the second: it
   copies everything to RAM first.

A card of its own works the same way, without the first menu.

Look around first: Wi-Fi, sound, touchpad, brightness, sleep. Nothing on the SSD is touched until the
installer runs.

## Before installing

- **Have the BitLocker recovery key at hand, and a backup.** The installer writes its boot loader to the
  EFI partition that Windows also uses, and changes the boot order. Windows may then ask for the key once.
  ("Share disk with other operating systems" always picks that partition. The other way is to partition by
  hand and give Fedora its own 1 GB EFI partition.)
- Fedora needs a place on the SSD. The installer can use free space or a partition you no longer need.
  **Never choose "erase everything", and never the Windows (largest) or recovery partition.** If in doubt,
  stop at the summary: nothing has been written until you confirm it.
- To take the place of Ubuntu, pick only its partition (`glymur-root`). Then the stick's "Ubuntu on SSD"
  entries no longer work.

## What the installed system has

- The device tree is named in the boot entry by a small plug-in, `/etc/kernel/install.d/25-glymur-devicetree.install`,
  also for every kernel added later that brings this device tree.
- **Fedora's own kernels are left out and blocked in updates** (`/etc/dnf/repos.override.d/90-glymur-kernel.repo`).
  They have no device tree for this laptop. There is no rescue entry for the same reason.
- Fedora's Mesa 26.2.3 does not know this GPU's exact ID, so ours is used from `/opt/mesa-glymur`. Once
  Fedora has Mesa 26.3: `sudo rm /etc/ld.so.conf.d/00-mesa-glymur.conf /etc/vulkan/icd.d/freedreno_glymur_icd.aarch64.json && sudo ldconfig`.
- SELinux is on, as Fedora has it.

## Why it is made this way

Fedora 45 starts Snapdragon laptops with a kernel file that carries the device trees Fedora knows and picks
one by hardware ID ([the change](https://fedoraproject.org/wiki/Changes/Automatic_DTB_selection_for_aarch64_EFI_systems)).
Its [install page](https://fedoraproject.org/wiki/Snapdragon_WoA_Laptop_Install) therefore uses the stock image and
only adds boot options. That does not work here: Fedora 45 has no device tree for this laptop, and its 7.2 kernel has
none of our drivers.

| Question | Answer |
| --- | --- |
| Why not only add files next to the stock image? | That is enough to start the live system, not to install. The installer copies the packed system image itself, not the running system, so the kernel, firmware and settings have to be inside it. |
| Why repack? | The image is a compressed, read-only file system (EROFS). It cannot be changed in place. |
| Do others do the same? | Yes. The [Surface Pro 11](https://github.com/FadyAckad/fedora-linux-surface-pro-11) (Fedora 45) and [Surface Laptop 7](https://github.com/1Martin11/surface-laptop-7-fedora) (Fedora 44) projects unpack the image, swap the kernel, repack it and use Fedora's installer. |
| How is the device tree set after installing? | Fedora has a setting for it, `GRUB_DEVICETREE` in `/etc/default/grub`. The installer empties that file, and the setting would also name our device tree for kernels that do not have it. So a plug-in writes the same `devicetree` line, only for kernels that bring the file. |

Two differences from those projects: they make an ISO, this is a plain FAT32 card (the rest of the card stays
usable), and they install the kernel as an RPM, which would make later kernel updates easier. Worth doing for
the next kernel.

## Not checked yet

Whether the firmware starts from this reader, whether the installer's boot entry works on HP's firmware, and
everything that only shows on the laptop.
