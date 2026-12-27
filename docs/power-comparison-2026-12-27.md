# Power: Linux against Windows, December 27, 2026

Windows figures are from its own battery log on this laptop, December 13 to 27: 120 hours
of use and 45 hours of standby on battery. Linux figures are from the logs of `-36` and
`-37` unless noted. **Only standby is a fair comparison so far**; the other rows were not
measured under the same conditions.

| State, on battery | Windows | Linux | Verdict |
| --- | --- | --- | --- |
| Standby, a good night | 0.17 to 0.22 W | 0.63 to 0.72 W (8 to 12 minutes) | **Linux takes about three times as much** |
| Standby, all of them | 0.65 W on average, 0.32 W in the middle | same as above | Windows has bad ones: 18 of 47 took 0.9 W or more, up to 3.5 W |
| Idle, darker screen | 3.7 W (September, brightness not noted) | 3.1 W at 628 of 2047; 3.7 to 3.9 W at 289 | about the same |
| Idle, brightest screen | not measured | 6.7 W | open |
| Everyday use | 6.9 W on average | not recorded | open |
| Full load | 45 W for 5 s, 28.5 W of it the chip; less after about 26 s | 27 W, 16 W of it the chip (October) | not comparable: different kernel, length and method |
| Everything connected | not measured | about 20 to 23 W with an iPhone charging and a hub, no monitor | **open on both** |

- **Standby is the real gap.** `-38` sends the message that Windows sends to the charger
  firmware (`docs/windows-answers-2026-12-27.md`). Whether that closes it is not known.
- **The CPU never slows down in Linux:** about 3.08 and 3.45 GHz whatever is asked, where
  Windows idles at 0.36 GHz. Idle power is similar all the same, because an idle core is
  switched off. Light work should cost more than on Windows. The fix needs the speed table
  (`check-pdp-table.py`).

## The "4 W" of Wi-Fi

It was never Wi-Fi alone. Linux has a power counter called `wlan` that shows 2.7 to 4.8 W.

- The whole laptop, screen and Wi-Fi included, takes 3.1 W from the battery when idle. A
  card that takes 3 to 4 W does not fit into that.
- The counter rises by about 2 W when only the GPU works.
- Windows' driver for the same counters offers no Wi-Fi reading at all.

What it does measure is not known. `check-power.sh` turns Wi-Fi off for a while; the change
in battery power is what Wi-Fi really costs.

## Wake on Wi-Fi

`-38` turns it on, because it keeps the Wi-Fi firmware running and makes waking about 3 s
faster. From the trial on `-37` (31 practice and 5 real sleeps):

| Then | Now |
| --- | --- |
| Wi-Fi ended 3 of 5 real sleeps by itself | one cause fixed (`backports/0170`); the reason of any other wake is logged |
| Wi-Fi was gone after one sleep of 24 minutes | the same fault is likely, not proven |
| 0.75 to 0.8 W asleep, against 0.6 to 0.7 W without it | measured again by the `sleep` step |

So it is taken care of in the code and **not proven**. Off again: delete
`/etc/NetworkManager/conf.d/90-glymur-wowlan.conf` and restart.

## Everything connected

What the logs have, all from separate occasions:

- A USB stick alone: it sleeps and comes back, twice with a USB error (`-71`) on the way.
- Monitor on a hub: works on both ports; unplugging leaves no stuck interrupts since `-36`.
- iPhone and hub together: no controller error. The phone took 38 s to appear on the hinge
  port once and failed there once; 2 s on the other.
- **Never tested: a sleep with the monitor, the hub and the rest plugged in.** On `-34` a
  stuck USB port delayed a sleep by 20 s.

## How to compare

The same phases on both systems, on battery, screen at its darkest:

| | Linux | Windows |
| --- | --- | --- |
| Nothing plugged in | `power` step of `test-38.sh` | `scripts\windows\power-profile.ps1` |
| Everything plugged in | `connected` step | close the lid for 5 minutes, then the same script with `-Connected` |
