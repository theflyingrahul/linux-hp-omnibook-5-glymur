# Waking up on -37, and a Freeze, December 27, 2026

Daily tree, kernel `7.4.0-glymur-37`, on battery (`test-37.sh`, then a separate test).
Raw logs: `captures/2026-12-27-k37-wake/`.

| Step | Result |
| --- | --- |
| `clock` | FAIL, as on the other trees: 4 of 6 speeds not followed |
| `touchpad` | PASS |
| `rounds` | PASS: 30 of 30 twice, no DSP stall, the speakers play afterwards |
| `sleep` | All five real sleeps came back. Marked FAIL only for Wi-Fi firmware that needed a second or third start |
| `ec` | PASS after the sleeps |

GPU, NPU, camera, disk and Wi-Fi work after the first 30 rounds.

## The wake takes 4 to 7 seconds

Seconds from the interrupt that wakes the laptop:

| Wake | Programs run again | Lock screen starts its password step | Wi-Fi's part |
| --- | --- | --- | --- |
| keyboard 1 | 4.7 | 6.8 | 3.6 |
| keyboard 2 | 4.7 | 6.8 | 3.6 |
| keyboard 3 | 3.7 | 5.1 | 2.5 |
| lid, 2 minutes | 2.6 | 4.1 | 1.4 |
| lid, 8 minutes | 3.7 | 5.3 | 2.6 |

- **Wi-Fi is most of it.** `ath12k` starts its firmware in `resume_early` (0.5 s, and
  1.1 s more for each failed try) and waits for it again in `resume` (0.9 s). Every other
  driver and all programs wait for both.
- The first start failed in 4 of the 5 real sleeps, and in 3 and 8 of 30 rounds.
- The rest: two PCIe links one after the other (0.3 s each), about 0.5 s between the last
  driver and the programs (not explained), then 1.3 to 2 s in the lock screen.
- Not measured: when the screen lights up.

**The cause is the restart itself.** Linux shuts the firmware down for each sleep, because
wake-over-wireless is off here; with it on, `ath12k` keeps the firmware up. Windows probably
does that (`wowEnable` = 1 in HP's driver, "Network Connected" standby). Proposals, with
the case for and against, for the Windows side to decide:
`docs/windows-wake-brief-2026-12-27.md`. Wake-over-wireless was tried the same day: programs run
1.0 s after a real wake and the firmware stays up, but Wi-Fi ended 3 of 5 real sleeps by itself.

## The keyboard misses key presses

The owner pressed several times before the laptop reacted. The three keyboard sleeps
lasted 59, 32 and 56 s, though the script asks for a key after about 10 s. On `-36` the
keyboard failed to wake it in 2 of 3 sleeps. The log shows only the press that worked.

Two suspects, neither proven:

1. `i2c-hid` sends the keyboard `SET_POWER(SLEEP)` before suspend. That is right in itself:
   HP's ACPI marks its interrupt as able to wake, so it should sleep and still wake.
2. On battery the EC stops most of its work about 10 s after it enters standby
   (`docs/windows-firmware-study-2026-12-25.md`).

`patches/kernel/drafts/0009` leaves the keyboard on. The owner's view is that devices should be
allowed to sleep; it is kept as a proposal and as a test of suspect 1, for the Windows
side to decide.

## One character in the password field

This is GNOME: on the lock screen the first key opens the password step and is typed
into it (`_onKeyPress` in `unlockDialog.js`, GNOME Shell 51). The key that wakes the
laptop is that key. Ctrl types nothing. Open: whether the character is also there after
a lid wake without any key press.

## The lid did nothing after the test

`check-suspend.sh` masks suspend after a failed run, and counted the Wi-Fi retries as
failures. logind then refused each request, 22167 times within a minute. Unmasked by
hand. The script now notes a retry that recovers, says what masking means for the lid,
and prints the time from the wake-up to running programs.

## A freeze: sleeping again during Wi-Fi's repair

A test of the assistant's own ran two practice sleeps 2 s apart. In the first, all three
starts of the Wi-Fi firmware failed, mac80211 closed the interface, and the full reset
began with `System error detected`. The journal ends at the next `PM: suspend entry`,
2.1 s after the resume. The laptop had to be switched off by force.

- **Likely, not proven:** the sleep took the PCIe link down under the running repair.
  `backports/0128` waits at most 5 s for it, then goes on.
- A real sleep can hit this: closing the lid right after a bad wake. Until it is fixed,
  wait for Wi-Fi first.
- The test should have waited, as `check-dsp-stall.sh` does. Its planned part, sleeping
  with the Wi-Fi driver unloaded, never ran.
