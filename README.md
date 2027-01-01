# Linux on the HP OmniBook 5 16 (Snapdragon X2)

Native Linux for the HP OmniBook 5 16-bf1xxx, a laptop with Qualcomm's Snapdragon X2 Elite. It is used daily with
Ubuntu on its internal SSD, next to an untouched Windows.

> **Experimental.** It has run on one laptop. You repartition the SSD and run a kernel you built yourself. Read the
> [disclaimer](docs/booting.md#disclaimer) first.

## Does it work?

| Works | In part | Not yet |
| --- | --- | --- |
| Display, touch, GPU, external monitors with sound | Headset | TPM |
| Keyboard, touchpad, hotkeys, lid | Mice and receivers in the USB-A port | Starting without a USB stick |
| Wi-Fi, Bluetooth, USB-C | Charger state | Secure Boot |
| Speakers, microphones, cameras, hardware video | Full speaker volume | |
| Battery, charging, sleep, fan, temperatures | NPU | |

Checked with kernel `7.4.0-glymur-39` at the end of December 2026. [All details](docs/status.md).

## Start here

| You want to | Read |
| --- | --- |
| Install it | [Booting Linux](docs/booting.md) |
| Build the kernel or Mesa | [Building](docs/building.md) |
| Test something and report it | [Testing](docs/testing.md), [Contributing](CONTRIBUTING.md) |
| Know what is inside the laptop | [Hardware](docs/hardware.md) |
| Know what is in standard Linux already | [Getting it into Linux](docs/upstreaming.md) |
| Find out why something is as it is | [Lab notes](notes/INDEX.md) |

## The parts

The project consists of this repository and six smaller ones, which are connected as Git submodules. Clone all of them
at once:

    git clone --recurse-submodules https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur

| Folder | Repository | Contents |
| --- | --- | --- |
| `dts/` | [omnibook5-devicetree](https://github.com/linux-msm-omnibook5/omnibook5-devicetree) | the device tree |
| `patches/` | [omnibook5-kernel-patches](https://github.com/linux-msm-omnibook5/omnibook5-kernel-patches) | what we add to Qualcomm's kernel |
| `drivers/ec/` | [omnibook5-ec](https://github.com/linux-msm-omnibook5/omnibook5-ec) | the driver for fan, temperatures, hotkeys and mute lights |
| `boards/…/firmware/` | [omnibook5-firmware](https://github.com/linux-msm-omnibook5/omnibook5-firmware) | HP's firmware files |
| `notes/` | [omnibook5-lab-notes](https://github.com/linux-msm-omnibook5/omnibook5-lab-notes) | dated findings and logs |
| `evidence-tools/` | [omnibook5-evidence-tools](https://github.com/linux-msm-omnibook5/omnibook5-evidence-tools) | how the hardware facts were collected |

Here are the scripts that build, install and test everything ([`scripts/`](scripts/README.md)), the settings for this laptop
([`boards/`](boards/hp-omnibook-5-16-bf1xxx/README.md)), and the documentation ([`docs/`](docs/)).

## Help

Questions, reports and ideas go in the [issues](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues).
If you have this laptop, a report of what works on yours is the most useful thing you can send.

This project uses an AI coding assistant for analysis, scripts, patches and notes. Every hardware result comes from real
boots on the laptop, and the owner reviews and signs off on anything sent upstream.

## License

The device tree is BSD-3-Clause, code is GPL-2.0-only, documentation is CC-BY-4.0, and patches follow the files they
change. HP's firmware files are not covered. See [`LICENSE`](LICENSE).
