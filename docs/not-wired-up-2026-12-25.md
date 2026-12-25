# Half-connected parts, looked at from Linux, December 25, 2026

A follow-up to `docs/hardware-gaps-2026-12-25.md`: the watchdog, cameras,
skin-temperature throttling, power counters, headset, keyboard backlight,
charger state and battery current sensors, examined on the running laptop
(`7.4.0-glymur-34`, test device tree, on battery). Everything was read only;
**none of the fixes below is applied or tested.** The NPU is left to its own
session, and DisplayPort audio is in `docs/displayport-audio-2026-12-25.md`.
Driver behaviour is read from the laptop's older source copy (base
`a47c4c5aa`), so check it against the `-34` tree.

## Summary

| Part | Finding | Where the fix goes |
| --- | --- | --- |
| Cameras in GNOME | cause proved: a permission race at login | a setting on the laptop |
| Watchdog | cause found: an old Ubuntu package's blacklist | a setting on the laptop, with a supervised first load |
| Keyboard backlight error at boot | harmless: systemd writes to a read-only LED | a setting on the laptop |
| Skin-temperature throttling | **already works in part**; the older note is out of date | power budget: research |
| Power limits | no limit is set; the energy counters work | research |
| Headset | detection latches; known cause, posted patch | Windows-side build |
| Charger state | the USB-C supplies report it; `battmgr` does not | low priority |
| Battery current sensors | work, nothing uses them | low priority |

## Cameras: a race at login

WirePlumber opens the cameras once, when it starts. In this boot:

| Time | Event |
| --- | --- |
| 06:13:33.020 | the login session is created |
| 06:13:33.233 | WirePlumber starts |
| 06:13:33.297 | libcamera: `/dev/media0` and `/dev/media1`, `Permission denied`, skipped |

Access comes from the `uaccess` ACL that logind adds to the seat's user. It is
there now, but it was not at 33.297, and libcamera does not try again. The
devices belong to `root:video` and the user is not in `video`.

Separately, `~/.config/wireplumber/wireplumber.conf.d/52-no-v4l2-monitor.conf`
turns off the other camera monitor. It was added because an Iris node that
could not power on stalled WirePlumber and the audio session (`-17`).

**Proposed:** `sudo usermod -aG video <user>`, then reboot. The group
does not depend on the ACL, so the race goes away. The cost: the user can open
the cameras from any session, not only at the screen. Keep the `52-` file for
now, since the test tree has Iris nodes again. Do not fix this by restarting
WirePlumber; that came just before both DSP stalls on `-17`.

Evidence: all of the last ten boots logged the same two refusals. On `-26` a
restart of WirePlumber, with the `52-` file in place, found both cameras
(`docs/runbook-results-26-2026-11-22.md`), so access is all that was missing
then. The group itself is untested. Reboot rather than log out and straight
back in: the old user manager lives on for 10 s and would keep the old groups.

**Check:** after logging in, `wpctl status` lists two cameras under Video.

## Watchdog: blocked by another kernel's package

The node `watchdog@17600000` (`qcom,apss-wdt-glymur`, `qcom,kpss-wdt`) is
enabled and `qcom-wdt.ko` matches it, but nothing loads it. Line 46 of
`/usr/lib/modprobe.d/blacklist_linux_7.0.0-30-generic.conf`, from
`linux-modules-7.0.0-30-generic`, says `blacklist qcom-wdt`. The file name
carries a version, but the blacklist applies to every kernel.

From the driver source and the 32 kHz clock:
- the longest timeout is about 32 s (`0xFFFFF / 32000`), the default 30 s;
- loading it does not start it, unless the firmware left it running. It
  starts when something opens it, and systemd does not
  (`RuntimeWatchdogUSec=0`);
- it stops the timer in suspend and starts it again on resume;
- with an interrupt it has a pre-timeout, and this kernel's default action
  for that is a panic.

**Proposed:** copy the blacklist file to `/etc/modprobe.d/` under the same
name, without that line; `/etc` replaces `/usr/lib` for a file of the same
name. `modules-load.d` is not expected to help, because systemd respects
blacklists there.
Then, as a second step, `RuntimeWatchdogSec=30s` in a `system.conf.d` file.

**Not tested on purpose.** This hardware has never been touched from Linux
here. If the firmware protects it, the first load could hang the laptop. Do
it by hand with work saved and no other session running
(`sudo modprobe qcom_wdt; dmesg | tail; ls /dev/watchdog*`), before making it
permanent. Suspend needs a retest with systemd's watchdog on. systemd's
reboot watchdog (10 minutes) is longer than the hardware allows, so watch one
reboot too.

It would restart the laptop after hangs like the wrapped-key one, provided
systemd stops running as well.

## Skin temperature: throttling is there, the power budget is not

`docs/thermal-skin-2026-10-20.md` says nothing acts on the EC thermistors.
On `-34` three of the four zones do:

| Zone | Now | Throttles at | Critical | Acts on |
| --- | --- | --- | --- | --- |
| `ec-therm1` | 40 °C | 65 °C | 115 °C | GPU, both CPU clusters |
| `ec-therm2` | 43 °C | none | 90 °C | nothing |
| `ec-therm3` | 43 °C | 75 °C | 90 °C | GPU, both CPU clusters |
| `ec-therm4` | 37 °C | 50 °C | 85 °C | GPU, both CPU clusters |

What Linux lacks is Windows' gradual power budget (45 W down to 20 W). The
interface for it is `qcom_spel`: `sys` and `soc` each offer four limits
(`pl1` to `pl4`). All read 0 W with a 0 s window, and the driver treats 0 as
"limit off". The other 14 domains answer "No data available", as they have no
limits, only energy counters. Whether the firmware obeys a written limit is
unknown; none was written.

## Power counters: `wlan` is not only Wi-Fi

Averages from `energy_uj`, three windows of 10 s, desktop idle to lightly
used:

| Domain | W |
| --- | --- |
| `sys` | 6.3 to 7.6 |
| `soc` | 1.5 |
| both CPU clusters | 0.8 to 0.9 |
| `igpu` | 0.2 to 0.3 |
| **`wlan`** | **2.7 to 4.0** |
| `usb2` | 1.0 |

The battery reported 7.6 to 10.4 W over the same time (single readings, so
only roughly comparable).

**Corrected the same day:** an earlier version asked whether the Wi-Fi card
uses more than the whole SoC. It is not a clean Wi-Fi reading. With the GPU
loaded and almost no Wi-Fi traffic, `wlan` rose by about 2 W, twice
(`captures/2026-12-25-k34/reports/gpu.md`, section 5), so the counter more
likely covers another rail, or a shared one. The domain names are the driver's.

Nothing points at the card either: Wi-Fi power save is on, all PCIe link power
states are enabled, the signal is strong (-47 dBm) and traffic was about
14 kB/s when checked a few minutes later.

**Next:** a repeatable comparison with Wi-Fi on and off, in alternating
windows, watching `wlan` and the battery together, to find the card's share.

## Headset: what the logs add up to

The kernel side is there (the WCD9378 is attached), the sound profile is not.

- **Detection:** `GE 35 Detected Mode` goes from 0 to 3 at the plug and stays
  3 after unplugging; `Headphone Jack` stays off. The `-31` boot logged 10,759
  `MAX_RETRY on alert read` lines. The codec's interrupt cascade bit
  latches, and the SoundWire core retries without clearing it. Gopi Kanala's
  posted series of 2026-12-05 addresses this
  (`docs/upstream-check-2026-12-22.md`); it needs porting. In `status.md`,
  "stays 0" is the older `-23` result.
- **Left/right swap:** random per stream, on `-26`, `-28` and `-31`. The
  SoundWire and codec registers are identical either way, so it starts before
  SoundWire (codec DMA or RX macro). Cause open.
- **Microphone:** full scale with heavy white noise. The log says `supply
  vdd-mic-bias not found, using dummy regulator`; a missing bias is a likely
  cause, not a proved one.
- **On this boot** nothing is plugged in and the alert storm is absent.

**Order:** port the detection patch first. A sound profile without it would
offer a headset that never appears or never goes away. The topology should
give the headset its own stream, as on the ThinkPad T14s Gen 7; that is the
same file DisplayPort audio changes, so do both in one build.

## Keyboard backlight: a harmless failed service

`systemd-backlight@leds:platform::kbd_backlight` fails with
`Device or resource busy` on the last four boots (from `-33`); the six
`-30`/`-31` boots before them did not log it. Our EC driver registers the LED with
`LED_SYSFS_DISABLE`, because the EC ignores level writes; systemd tries to
restore the level anyway. **Proposed:**

    sudo systemctl mask 'systemd-backlight@leds:platform::kbd_backlight.service'

Setting the level still needs HP's command, which is not known.

## Charger state

`qcom-battmgr-ac` and `-usb` stay at `online=0` while charging. The UCSI
supplies do not: the boot report of 2026-12-17 14:26 has
`ucsi-source-psy-pmic_glink.ucsi.02` at `online=1`. UPower lists both UCSI
supplies as line power, so the desktop should notice the charger through
them. On battery today everything agrees (`on-battery: yes`). To confirm:
plug the charger in and run `upower -d | grep on-battery`.

## Battery current sensors

`qcom-bcl-hwmon` is bound to two PMICs. The one on `pmic@9` read 12.30 V and
0.91 A (11.2 W; the battery driver said 10.0 W moments apart), with alarms at
7.0 A and 7.8 V. The one on `pmic@1` gives alarm levels only. No alarm is
active, they feed no thermal zone, and nothing in userspace reads them.

## Suggested order

1. On the laptop, no build: the `video` group and the masked service.
2. On the laptop, supervised: the first watchdog load.
3. On the laptop: Wi-Fi power, on against off.
4. Next Windows-side build: DisplayPort audio, headset stream and the
   detection patch together, because they share the topology.
