# Fedora for this laptop

Makes a card with Fedora Workstation's live system and installer that starts on the HP OmniBook 5
16-bf1xxx. Guide for using it: `notes/docs/fedora-card-2026-12-27.md`.

1. Download the aarch64 Workstation live image and its CHECKSUM file; check Fedora's signature
   (`gpgv --keyring fedora.gpg`) and the hash.
2. Unpack it on an aarch64 Linux as root. `LiveOS/squashfs.img` is an EROFS image with LZMA; if the
   kernel cannot mount it, `erofsfuse` can. Copy with `cp -a --preserve=all`, so that the labels stay.
3. In that directory: `dnf --setopt=install_weak_deps=False install llvm21-libs` (for our Mesa).
4. `OUT=card/glymur-fedora prepare-fedora-root.sh ROOT KERNEL.tar.gz MESA.tar.gz BOARD2.bin`
5. `mksquashfs ROOT card/LiveOS/squashfs.img -comp zstd`, then add `grub.cfg` and Fedora's signed boot files
   from the image's `EFI/BOOT`.
6. Write `card.sha256` next to `card/` (`find . -type f | sort | xargs sha256sum` inside it), then run
   `scripts/windows/make-fedora-card.ps1`: it partitions the card, copies the files and checks them. With
   `-Offset` it uses one partition of a stick that has other systems; that stick's own GRUB then needs an entry
   that searches `/glymur-fedora/vmlinuz` and loads `/EFI/BOOT/grub.cfg` from there.

| File | What it is |
| --- | --- |
| `prepare-fedora-root.sh` | kernel, device tree, firmware, sound, graphics and settings into the unpacked system |
| `files/25-glymur-devicetree.install` | names the device tree in every boot entry, in the installer and later |
| `files/90-glymur-anaconda.conf` | the boot options the installer keeps |
| `files/90-glymur-dracut.conf` | one initramfs for SSD and USB, with the DSPs' firmware; no rescue entry |
| `files/90-glymur-kernel.repo` | keeps Fedora's own kernels out of updates |
| `grub.cfg` | the card's boot menu |

The Wi-Fi board file is HP's and private: neither it nor the finished image may be published.
