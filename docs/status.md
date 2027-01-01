# Status

Checked against kernel `7.4.0-glymur-39` on Ubuntu 26.10, on one laptop (16-bf1107nr, BIOS F.06). Updated 2027-01-01.

Details and logs are in the [lab notes](../notes/INDEX.md); the newest are the
[results of `-39`](../notes/docs/runbook-results-39-2026-12-27.md). Open work is in the
[issues](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues).

## Waiting for a boot

These changes are made but have not run on the laptop. The [runbook](linux-runbook-2027-01-01.md) has the steps.

- The USB-A port's repeater in the device tree, which should make mice and receivers work there.
- The boot menu's new fallback entry.
- A headset test that may show why every second recording is empty.
- The upstream device tree without `clk_ignore_unused`, with two clocks protected for HP's secure firmware.

## Works

| Part | Notes |
| --- | --- |
| Processor, memory, SSD | 12 cores; up to 4.7 GHz on one core |
| CPU speed and heat | both clusters follow; slows down from 86 °C, hottest 90 °C under full load. Uses [our own driver](../patches/README.md) |
| Display | the OLED panel at full colour depth, brightness keys, screen off and on |
| GPU | OpenGL and Vulkan, with a Mesa that is newer than Ubuntu's |
| External displays | HDMI and DisplayPort through both USB-C ports, with sound |
| Keyboard, touchpad, touchscreen, lid | the touchpad ignores palms while you type |
| Hotkeys | brightness, volume, mute, microphone mute, play |
| Fan, temperatures, mute lights | through the [EC driver](https://github.com/linux-msm-omnibook5/omnibook5-ec); the EC controls the fan itself |
| Wi-Fi, Bluetooth | Bluetooth tested with headphones, playback only |
| Battery and USB-C charging | see the charger state below |
| Speakers, built-in microphones | volume is capped until speaker protection is finished |
| Cameras | colour and infrared |
| Video | H.264, HEVC, VP9 and AV1 are decoded in hardware, H.264 and HEVC encoded, up to 4K |
| Clock | keeps the time when switched off |
| Sleep | a whole night, 11 h 16 min, at 0.41 W; programs run again 0.9 s after waking |
| USB-C data | storage, and mice and receivers |
| UEFI variables | can be read and written |

## Works in part

| Part | What is missing | Issue |
| --- | --- | --- |
| Headset | Plugging in is noticed only while the codec is awake. Left and right swap at random. Every second recording is empty | [#4][4] |
| USB-A | Storage works. Mice and receivers fail when plugged in directly (`error -71`) | [#6][6] |
| Sleep power | 0.41 W needs a setting for the SSD made by hand, about 0.5 W without. Windows uses about 0.2 W on a good night | [#13][13] |
| Charger state | Linux always reports "not connected" while it charges. The Zenbook A16 has a fix that looks right for this laptop | [#15][15] |
| Keyboard backlight | F5 works. Linux reads the level and sets the timeout, but cannot set the level: the EC does not allow it | [#12][12] |
| NPU | Ran a small language model on `-34`, with a patched library | [#20][20] |
| Sound tuning | HP's speaker filter is built but was never tried. Speaker protection, and with it full volume, and HP's noise suppression for the microphones are open | [#2][2], [#3][3] |
| Power limits | Nothing lowers the power with the case temperature, as Windows does | [#16][16] |

## Does not work

| Part | Why | Issue |
| --- | --- | --- |
| TPM | No driver in Linux. One for the Zenbook A16 sends the same messages that Windows sends here, so it is the next thing to look at. Mistakes could affect BitLocker | [#19][19] |
| Secure processor (Pluton) | No driver anywhere; nothing on a Linux desktop needs it | [#29][29] |
| Starting without the USB stick | The stick holds the only boot loader that knows Linux | [#27][27] |
| Secure Boot | The kernel is not signed | |

The laptop has no motion, light or presence sensors, and no USB4.

## Known faults

- One kernel message about a failed transfer to the EC at each wake-up (`GPI transfer failed: -5`). Harmless so far.
- The crypto engine for hardware-wrapped keys must be left alone: reading its registers freezes the laptop.
- Speaker pops were heard on `-37`. The amplifiers start and stop in the same order as on Windows since; whether that ends them is not proven.

## Next kernel, `-40`

Built on 2027-01-01 and on the boot stick, not started on the laptop yet.

- Qualcomm's newest kernel, `67aa54e02ff6`. Its NPU driver was reworked, so the NPU needs its test again.
- The SSD's power setting, made by the kernel.
- CPU boost without a limit of our own.
- The charger state, and small fixes for the SSD's interrupts and for USB-C at startup.

Left for `-41`: the headset fix, once the test has named the cause.

[2]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/2
[3]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/3
[4]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/4
[6]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/6
[12]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/12
[13]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/13
[15]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/15
[16]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/16
[19]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/19
[20]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/20
[27]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/27
[29]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/29
