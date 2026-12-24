# The suspend logs read again, December 25, 2026

A second look at every suspend log in the repository, and at the F11 and EC
claims. The raw logs of `-20`, `-21` and `-26` are in `captures/`. Those of
`-31` and `-33` were never pushed: for these two there are only the notes
(`runbook-results-31-2026-12-17.md`, `runbook-results-33-2026-12-24.md`).

## 1. With the lid open, the laptop wakes itself after 1 to 2 s

| Kernel | Cycle | How it was to be woken | CX sleep | Logged wake IRQ |
| --- | --- | --- | --- | --- |
| `-21` | rtc | key or touchpad | none | touchpad |
| `-21` | button | power key | none | power key |
| `-26` | rtc | key after 20 s | 1 entry, 0.6 s | **lid** |
| `-26` | button | power key after 20 s | 1 entry, 1.0 s | **lid** |
| `-31` | rtc | key | 2.4 s | **lid** |
| `-31` | button | power key | not noted | **lid** |
| `-33` | rtc | key | 0.5 s | **lid** |
| `-33` | button | power key | about 1 s | **lid** |

In these cycles the lid stayed open. In `-26`'s rtc cycle the lid interrupt's
count is 1: the first since boot. The notes call these cycles "woken by hand"
or "power key"; the logs do not support that. On `-21`, where the SoC never
reached CX sleep, the wake sources are the ones used.

With the lid closed the laptop stays asleep: 110 s in 51 CX entries on `-26`,
136 s in 63 on `-31`, 165 s in 75 on `-33`.

**Likely cause, not proven:** for suspend, `gpio-keys` arms the lid line
(GPIO 92, PDC pin 182) for its rising edge, "lid opened". With the lid open
the line is already high, and the first CX collapse seems to be taken as that
edge. With the lid closed it is low, and nothing happens. The device tree does
what the other Qualcomm laptops do (`wakeup-event-action`), and `-34` changes
nothing here.

What follows:

- Suspend with the lid open has not really worked on any kernel that reaches
  deep sleep.
- Waking by the power key was last seen on `-21`. Waking by the keyboard has
  not been shown on a kernel with deep sleep.
- `-33`'s failed Wi-Fi start came after such a nap of about 1 s. Whether the
  short nap matters is not known: the naps on `-26` and `-31` did no harm.

## 2. On `-26` the Wi-Fi card woke it with the lid closed

The lid cycle's wake IRQ is 238, the Wi-Fi port's WAKE# (GPIO 148, count 87),
not the lid as `runbook-results-26-2026-11-22.md` says. By the counters it had
slept 2.5 s of the 32. Before the next cycle there is one more suspend that the
script did not start (successes 4 to 5) with 27 s of CX sleep: the lid was still
closed, so logind most likely suspended again. In a bag this could repeat.

## 3. The freeze on battery may be the Wi-Fi wait

`runbook-results-33-2026-12-24.md` says the Wi-Fi fault "does not explain the
freezes on battery (`-21`, `-26`, `-31`)". Nothing in the logs supports that:

- all three journals end at `PM: suspend entry`, and so would one of a laptop
  that woke, waited about 114 s for the Wi-Fi firmware and was switched off
  meanwhile;
- how long the owner waited after opening the lid is not recorded. On `-21`
  the next boot began about 9 minutes after the suspend entry, before the 10
  planned minutes were over;
- `-33`'s wait looked the same from outside: dark, no reaction to keys or the
  power button.

Against it: on `-21` the power LED was off, on `-33` it was breathing at first.
So it is open. `-34` can decide it: its wait is about 10 s at most, so a freeze
that lasts longer than 30 s has another cause.

## 4. Other findings

- **USB:** the boot stick's `error -71` after a resume on `-33` is the known
  fault of that port, seen at cold boots on `-18`, `-21` and `-30` too.
- **EC:** on `-21` the first I2C transfer to the EC failed after each of the
  four resumes (`GPI transfer failed`); the driver's retry covered it. None on
  `-26`.
- **NVMe:** the `failed to set target rate Gen5` lines on `-20` and `-21` are
  the link-rate switching that is built out since `-22`.

## 5. F11 and the EC

- **F11 comes from the keyboard**, as LCtrl+F17. In `-21`'s capture
  (`ec-test-20261110T172853.txt`) F9, F5 and Shift+Fn each gave their EC event
  (`0x11`, `0x1d`, `0x88`), and F11, pressed between F9 and F5, gave none. The
  driver logged every event then. `-18` and the notes of `-33` agree.
- **Event `0x1e` for F11 is only in HP's ACPI tables.** It has never been seen.
  Whether the EC sends it under Windows was not tested. v3 logs it as an
  unknown event if it ever comes, and `check-ec.sh` then fails.
- **Seen live:** `0x11`, `0x1d`, `0x88`, and `0x30` once in the register.
  **Only from the tables:** `0x0b` (too hot), `0x0d`, `0x31` to `0x38`.
- v3 as it is in `-34` has not run yet; `-33` ran the version before it.

## What changed in the test

`check-suspend.sh` would have passed a sleep that ended by itself. It now
measures the time asleep, fails a sleep that ended too early, and names the
wake source. If the lid line ended the first one, the other two run with the
lid's wake-up off: if they last until the key press, the lid line is the cause.
Suspend stays enabled only after the 10 minutes on battery (`--drain`) pass
too. Checked against a simulated laptop, not on this one.
