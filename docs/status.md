# Status

Checked against kernel `7.4.0-glymur-40` on Ubuntu 26.10, on one laptop (16-bf1107nr, BIOS F.06). Updated 2027-01-01.

Details and logs are in the [lab notes](../notes/INDEX.md); the newest are the
[results of `-40`](../notes/docs/runbook-results-40-2027-01-01.md). Open work is in the
[issues](https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues).

## Waiting for a boot

These changes are made but have not run on the laptop. The [runbook](linux-runbook-42-2027-01-02.md) has the steps.

- Kernel `-42` ([what is in it](../notes/docs/kernel-42-2027-01-02.md)): headset recordings that are never empty, a headset bus that really
  stops, a USB-A port that takes mice and receivers; waking at a set time (for a low battery from the next build on); pausing the charge; HP's own boot logo; a
  deep processor state, known for lock-ups, only while asleep.
- Mesa of January 2, 2027, and Qualcomm's newer video firmware, which needs no workaround.
- The boot menu's new fallback entry.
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
| Battery and USB-C charging | with the charger state since `-40` |
| Speakers, built-in microphones | volume is capped until speaker protection is finished |
| Cameras | colour and infrared |
| Video | H.264, HEVC, VP9 and AV1 are decoded in hardware, H.264 and HEVC encoded, up to 4K |
| Clock | keeps the time when switched off |
| Sleep | a whole night, 11 h 16 min, at 0.41 W; programs run again 0.9 s after waking |
| USB-C data | storage, and mice and receivers |
| UEFI variables | can be read and written |
| NPU | runs a small language model, with a patched library ([#20][20]) |

## Works in part

| Part | What is missing | Issue |
| --- | --- | --- |
| Headset | Plugging in is noticed only while the codec is awake. Left and right swap at random and every second recording is empty. Both are decided when the SoundWire controller enables a port ([analysis](../notes/docs/headset-capture-port-2027-01-01.md)) | [#4][4] |
| USB-A | Storage works. Mice and receivers fail when plugged in directly, also with the repeater in the device tree. They work once HP's values are written to the repeater, so its driver has to do that | [#6][6] |
| Sleep power | 0.41 W on `-39` with a setting for the SSD made by hand. `-40` makes it itself: about 0.42 W in one sleep of 56 min. Windows uses about 0.2 W on a good night | [#13][13] |
| Keyboard backlight | F5 works. Linux reads the level and sets the timeout, but cannot set the level: the EC does not allow it | [#12][12] |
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

- One kernel message about a failed transfer to the EC at each wake-up (`GPI transfer failed: -5`). Harmless: the EC sleeps, and the driver sends it again.
- The crypto engine for hardware-wrapped keys must be left alone: reading its registers freezes the laptop.
- Speaker pops were heard on `-37`. The amplifiers start and stop in the same order as on Windows since; whether that ends them is not proven.

## After `-42`

- The headset's swapped sides: no cause known. The test tries twelve ways of starting the port and listens by itself
  ([how](../notes/docs/headset-sides-2027-01-01.md)).
- The jack while the codec sleeps: switch the listening on for good, if the test passes.
- Sleep power: a night with Wi-Fi off. Windows does not let Wi-Fi wake the laptop, Linux does.
- Wi-Fi: try the public board data, which has an entry for this laptop since November.
- What others have found for our open items: [list](../notes/docs/open-items-upstream-2027-01-02.md).
- Idle power: find what takes 1.9 W with the screen off ([measurements](../notes/docs/power-idle-2027-01-01.md)).

What HP's Windows driver does differently: [answers to the Linux side's questions](../notes/docs/windows-answers-2027-01-01.md).

[2]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/2
[3]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/3
[4]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/4
[6]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/6
[12]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/12
[13]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/13
[16]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/16
[19]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/19
[20]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/20
[27]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/27
[29]: https://github.com/linux-msm-omnibook5/linux-hp-omnibook-5-glymur/issues/29
