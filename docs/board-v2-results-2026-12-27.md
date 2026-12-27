# The second version of the upstream device tree: results, December 27, 2026

`7.4.0-next-20261221-glymur-n3`, entry "linux-next, upstream device tree (test)", on battery
except for the charger step. Runbook: `docs/linux-runbook-board-v2-2026-12-27.md`.

1. **The six pins that are no longer reserved can be read** (6, 7, 27, 90, 91, 139); the laptop
   did not restart.
2. **Nothing that was tested needs the nine always-on rails.** The first boot could not show it
   for LDO3_F, which the USB-C ports held on; a second boot did, see "Second boot". LDO7_B is
   always on again in that boot's tree, for the USB-A port.

## The check

`board-v2-20261227T202210.txt`: platform type 40, no deferred device, network and panel there.
It ended with `FAIL: 9 of 6 pins shown`, which was the script's mistake: it told the SoC's pins
from others by the word `func`, but three lines of other chips with the same pin names have it
too. The script now reads only `f100000.pinctrl`; run again at 20:42 on the same boot, it ends
with `PASS` (`board-v2-20261227T204255.txt`). Logs: `captures/2026-12-27-board-v2/`.

## By hand

| Do | Result |
| --- | --- |
| Screen off and on, three times | pass by the logs: panel off and on, backlight back, no kernel message. Switched by GNOME's power-save call, not by the idle timer |
| Large file on the SSD | pass: 4 GiB written, copied and read back at 750 to 900 MB/s, checksums equal, no kernel message |
| Wi-Fi, 4 minutes | pass: 479 of 479 pings, 41 MB fetched at 11 MB/s |
| USB 2 device behind a hub in USB-A | **not run**, no hub |
| USB stick in each USB-C port | pass at 5 Gb/s on both; see below |
| Charger in and out | pass on both ports; battery state and icon name followed within about 1 s |
| Touchscreen, brightness keys | pass on the second boot, see below |
| Sleep on battery, lid open | pass, twice: 84 s, then 175 s; no failed suspend. Wi-Fi was associated again about 7 s after each wake |

## Notes

- **Hinge USB-C port:** two plugs came up at 480M, two at 5 Gb/s, one of those 13 s after the
  plug. 5 Gb/s came with both orientations, so it is not the orientation. A loose contact is
  likely (the owner's impression); `-23` had the same (`docs/runbook-results-23-2026-11-21.md`),
  so it is not new with this tree.
- **`error -71` at full speed** appeared on the USB 2 side during most USB-C plugs of the stick,
  also when it then ran at 5 Gb/s.
- **A low- or full-speed device directly in USB-A** fails with `-71`, as linux-next did before
  this tree (`docs/linux-next-results-2026-12-27.md`).
- **What woke it:** the touchpad (GPIO 3, touched) and the keyboard (GPIO 67). The power key is
  seen when awake (two presses logged) and is enabled for wake-up; it woke the laptop on the second boot.
- **The power LED did not breathe** in the first sleep (owner). Probably because this tree has no
  EC, so nothing tells the EC about standby; not proven.
- The power used in sleep was not measured: the battery counts in steps of 0.1 Wh.

## Second boot: both USB-C ports asleep

Same kernel, newer device tree (LDO7_B always on), runbook step 3a. HP powers the SSD from
LDO3_F, but in this tree only the USB-C ports hold that rail.

| | Before | Ports asleep (after 7 s) |
| --- | --- | --- |
| LDO3_F users | 3 | 0 |
| LDO7_B users | 3 | 1 (always on) |

**Pass:** with no user left on LDO3_F, three 1 GiB reads of the SSD over a minute succeeded, the
picture stayed normal (owner), and the kernel logged nothing. So the SSD does not need Linux to
hold LDO3_F. The test sees only Linux's side: whether other firmware still kept the rail
on was not measured.

It ran twice. The first run reads `FAIL: picture;` only because the question got an empty answer;
its SSD reads passed too. The boot report taken during it also shows LDO3_F with 0 users.

## Second boot: the rest

| What | Result |
| --- | --- |
| Touchscreen | pass (owner) |
| Brightness keys | pass (owner); the level followed each way, between 121 and 1337 of 2047 |
| Sleep on battery, woken with the power key | pass: 43 s, wake interrupt `pmic_pwrkey`, no count on keyboard, touchpad or touchscreen. Wi-Fi was associated about 7 s after the wake |
| GPU | pass: glmark2, four scenes, score 14841 |
| Camera | pass: 300 frames of 1280x720 at 30 a second |
| Speakers, microphones | pass: a tone of 1000 Hz on the left and 1700 Hz on the right, both heard by both microphones |

The kernel logged nothing during the GPU, camera and sound tests.

Not repeated: a monitor on USB-C and full-speed devices plugged in directly, which fail on
linux-next (`docs/linux-next-results-2026-12-27.md`). Bluetooth and the EC have no node in this tree.

## Open

- USB 2 behind a hub in USB-A, both USB-C ports empty: still not tried, for want of a hub. With
  LDO7_B always on, its rail no longer depends on the USB-C ports.
