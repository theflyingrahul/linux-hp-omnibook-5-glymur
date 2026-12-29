# Linux on the HP OmniBook 5 16 (Snapdragon X2 Mahua)

Native Linux bring-up for the HP OmniBook 5 16-bf1xxx, a laptop with
Qualcomm's Snapdragon X2 Elite.

| | |
|---|---|
| Laptop | HP OmniBook 5 16-bf1107nr (product `D3ZN3UA`), the 16-bf1xxx family |
| SoC | Snapdragon X2 Elite X2E-84-100, the "Mahua" die (`mahua.dtsi`, which builds on `glymur.dtsi`) |
| Memory, display | 32 GB, 16-inch OLED touchscreen |
| Kernel | Qualcomm's [qcom-next](https://github.com/qualcomm-linux/kernel) plus [`patches/kernel/`](patches/README.md) |
| Device tree | [`dts/qcom/mahua-hp-omnibook-5-bf1xxx.dts`](dts/qcom/mahua-hp-omnibook-5-bf1xxx.dts) |

> **Experimental.** This has run on one laptop. Following it means
> repartitioning the internal SSD and running a self-built kernel. Read the
> disclaimer in [`docs/booting.md`](docs/booting.md) first.

## Status

As of December 28, 2026, `7.4.0-glymur-39` is the latest tested kernel on
Ubuntu 26.10. Follow the [kernel `-39` runbook](docs/linux-runbook-39-2026-12-27.md)
for installation and tests, and the [newest runbook](docs/linux-runbook-2026-12-29.md) for what is open. The fallback entry starts the last kernel and
device tree that worked.

The internal display and Adreno GPU acceleration, keyboard, touchpad,
touchscreen, lid, Wi-Fi, Bluetooth, battery, USB-C charging, and embedded
controller (fan, temperatures, hotkeys, and mute LEDs) work. External
displays over USB-C have worked with the daily device tree. See the
[per-subsystem status](docs/status.md) for details.

- **CPU and suspend.** Both CPU clusters follow frequency requests, with
    single-core boost reaching 4.64 GHz and a peak of 90 °C under full load.
    One overnight suspend lasted 11 h 16 min at 0.41 W and woke on lid open.
    That run used a manually set NVMe latency allowance. The SSD reached
    PCIe L1.2 with that setting, which still needs a kernel change. All USB
    devices returned after a separate suspend with peripherals connected.
    [Kernel `-39` results](docs/runbook-results-39-2026-12-27.md)
- **Audio.** Speakers and built-in microphones work. The audio DSP passed
    40 test rounds each for microphones and headphones. Headset jack events
    wait for the codec to wake, playback can swap left and right, and every
    second headset recording was empty in testing.
    [Headset results](docs/runbook-results-39-2026-12-27.md#the-headset)
- **USB.** The USB-A boot stick ran at SuperSpeed, but a full-speed receiver
    failed when plugged directly into USB-A and worked in both USB-C ports.
    The failure blocked the LDO7_B rail test. A separate I²C6 probe received
    an ACK at the firmware repeater candidate's `0x6f` address. The device
    tree describes that chip now; its test is next.
    [USB-A repeater test](docs/usb-a-repeater-test-2026-12-29.md) ·
    [USB-A results](docs/usb-a-receiver-2026-12-28.md)

The NPU has run `llama.cpp` on `-34` with a patched FastRPC library. TPM
support remains open. See the [NPU results](docs/npu-first-work-2026-12-25.md)
and the [progress log](docs/progress-log.md) for other tests.

## Booting it

[`docs/booting.md`](docs/booting.md) explains how the laptop boots Linux
(GRUB on a USB stick, the kernel and root filesystem on an SSD partition,
Windows left untouched) and the steps to set it up, after the disclaimer.

This project uses an AI coding assistant for analysis, scripts, patches and
notes. Every hardware result here comes from real boots on the laptop, and
the owner reviews and signs off on anything sent upstream.

## Repository layout

| Path | Contents |
|---|---|
| [`dts/`](dts/README.md) | the board device tree |
| [`patches/`](patches/README.md) | kernel patches, layered by who benefits, and their status |
| [`scripts/linux/`](scripts/linux/README.md) | kernel and Mesa builds, installers, check scripts, analysis tools |
| [`scripts/windows/`](scripts/windows/README.md) | read-only evidence capture on Windows |
| [`boards/hp-omnibook-5-16-bf1xxx/`](boards/hp-omnibook-5-16-bf1xxx/README.md) | board command line and HP's firmware files |
| [`docs/`](docs/) | status, boot guide, and dated findings |
| `captures/` | sanitized logs from the laptop that the findings cite |
| [`reference/`](reference/README.md) | HP package metadata and upstream references |

## Contributing

Test reports, logs and kernel work are welcome. Read
[`CONTRIBUTING.md`](CONTRIBUTING.md) first: it has the safety rules for
testing on the laptop and what to keep out of logs.

## License

Device trees are BSD-3-Clause, code is GPL-2.0-only, documentation is
CC-BY-4.0, and patches follow their upstream project. HP's firmware files
are not covered. See [`LICENSE`](LICENSE).
