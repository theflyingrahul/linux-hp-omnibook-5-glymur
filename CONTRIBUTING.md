# Contributing

Thanks for helping. This project runs Linux on the HP OmniBook 5 16-bf1xxx (Snapdragon X2 Elite X2E-84-100, the "Mahua"
die). What works is on the [status page](docs/status.md).

Questions, test reports and ideas go in [issues](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues),
changes in pull requests.

## What helps most

**If you have this laptop, or another 16-bf1xxx:** tell us what works on yours, with which kernel and BIOS, and what is different
about it: another processor, memory size or panel.

**If you have another Snapdragon X2 laptop:** compare its ACPI tables and Windows drivers with what we found. It shows what
belongs to the chip and what to this board. The [evidence tools](https://github.com/linux-msm-omnibook5/omnibook5-evidence-tools)
do most of the work.

**If you know the kernel, Qualcomm chips or Linux audio,** these are open:

- **Headset** ([#4](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/4)): the WCD9378 codec does not report
  a plug while it sleeps, left and right swap at random, and every second recording is empty.
- **Speaker protection** ([#3](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/3)): the volume stays capped
  until it works.
- **TPM** ([#19](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/19)).
- **Power in sleep** ([#13](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/13)): about twice what Windows
  needs on a good night.
- **CPU speed through the standard driver:** HP's firmware switches only one of the two clusters for it.

## Safety rules for testing on the laptop

They protect the machine and its Windows. Changes that break them will not be merged.

- Never change BIOS settings, and never clear or disable the TPM. No firmware updates as part of a test.
- Never write to the Windows or Recovery partitions. Linux lives on its own partition and starts from a USB stick.
- Never start it with a device tree written for another machine, a Qualcomm reference image, or a driver patch that only adds
  an ID. They can drive pins and power rails that are wired differently here.
- Keep your BitLocker recovery key somewhere off the laptop.
- Keep a boot entry that is known to work.
- Do not touch the crypto engine's registers: reading them freezes the laptop.

## Keep private data out

Logs and firmware dumps can identify you or your machine. Before you attach or commit anything:

- **Never share the `MSDM` ACPI table** (`msdm.dat`). It holds the Windows product key, and `acpidump` writes it along with
  the others.
- Remove serial numbers, Wi-Fi and Bluetooth addresses, disk identifiers, and your computer and user names.
  `scripts/linux/sanitize-capture.sh <file>` does most of it; read the lines it lists at the end.
- No photos of the bottom label, or of BIOS pages that show serial numbers.

## Reporting a result

Open an issue with:

- the model and product number, for example `16-bf1107nr`, `D3ZN3UA`, the processor, and the BIOS version;
- the kernel (`uname -r`) and the boot entry you used;
- what you did, and what happened;
- the logs: `journalctl -k -b` for kernel problems, the newest report in `/var/log/glymur/`, and the output of the matching
  [check script](docs/testing.md).

Say what you saw, not only what you think it means. "The panel stayed dark after GRUB" helps more than "the display driver
is broken".

## Changing something

### Where it goes

| Change | Repository |
| --- | --- |
| Device tree | [omnibook5-devicetree](https://github.com/linux-msm-omnibook5/omnibook5-devicetree) |
| Kernel patch | [omnibook5-kernel-patches](https://github.com/linux-msm-omnibook5/omnibook5-kernel-patches) |
| EC driver | [omnibook5-ec](https://github.com/linux-msm-omnibook5/omnibook5-ec), and then its kernel patch |
| A finding, a log | [omnibook5-lab-notes](https://github.com/linux-msm-omnibook5/omnibook5-lab-notes) |
| Build, install or check script, settings, documentation | here |

Each is a submodule with its own history. Commit in the submodule and push it first, then commit here so that the main
repository points to the new version:

    cd dts && git switch main          # work, commit, push
    cd .. && git add dts && git commit -m "dts: ..."

### Rules

- **Evidence first.** Every hardware value must come from this laptop: HP's ACPI tables, HP's firmware, the Windows
  drivers, or a measurement. Name the source. A value without a source stays unknown; do not take it from another board.
- **Keep the documentation current.** If something starts or stops working, change `docs/status.md` in the same pull request. The
  evidence goes into a new dated note in the lab notes.
- **Style** follows `.editorconfig`: UTF-8, LF, four spaces, tabs in device trees. Keep code comments short.
- **Commit subjects** say what changes, in lower case, with the area first: `docs: ...`, `dts: ...`, `tools: ...`.
- **Before a pull request** run `bash scripts/check-repo.sh`. For a kernel or device tree change, say which kernel you built and what
  you started.
- HP's own firmware files may be added to
  [omnibook5-firmware](https://github.com/linux-msm-omnibook5/omnibook5-firmware) if Linux needs them. No other firmware.

## Sending patches to Linux

Generic fixes go to the kernel mailing lists by email, not through this repository
([how](docs/upstreaming.md)). Such a patch must help somebody on a standard kernel, not only on ours, and needs your own
`Signed-off-by:` line.

## AI tools

Contributions made with an AI assistant are welcome. Say so in the pull request. You are responsible for what you submit:
understand it, and report only hardware results you have seen yourself.

## License of contributions

Your contribution is licensed like the files it changes, see [`LICENSE`](LICENSE).
