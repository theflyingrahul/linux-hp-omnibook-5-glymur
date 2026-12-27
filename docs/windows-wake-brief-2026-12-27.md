# For the Windows Side: Waking Up, December 27, 2026

Find out how Windows lets the keyboard and Wi-Fi sleep and still wakes at the first key,
at once, and what Linux does differently. Logs: `captures/2026-12-27-k37-wake/`, whose
README says where each symptom is. Background: `docs/wake-from-sleep-2026-12-27.md`.

**The decision is yours.** Four proposals are below, each with the case for and against;
none of the patches is built or run, and nothing is ruled out. Take, change or reject each on what Windows does, and
say why. The owner's view: devices should be allowed to sleep, and preventing it is not a
solution.

## Symptoms

| # | Symptom | Measured |
| --- | --- | --- |
| 1 | A key press often does not wake the laptop; the owner pressed several times | sleeps of 59, 32 and 56 s where a key was due after about 10 s; on `-36` no reaction in 2 of 3 sleeps, the touchpad worked |
| 2 | After the wake nothing reacts for seconds: arrows, Ctrl | 2.6 to 4.7 s until programs run, 4.1 to 6.8 s until the lock screen's password step |
| 3 | The Wi-Fi firmware does not start at the first try | 4 of 5 real sleeps, 11 of 60 practice sleeps |
| 4 | Freeze when it sleeps again 2 s after all three tries failed | once; forced power-off |
| 5 | One character in the password field after a wake | GNOME types the first key into it. The owner sees it after a lid wake too; whether without a key press is open |

## Known

- **Keyboard** (`ECKB`, 0x3A, `0416:C300`, behind the EC): HP's ACPI declares its interrupt
  (pin 704, GPIO 67) level, active low, exclusive and **able to wake** (flags `0x12`).
  Linux has the same, and it does wake at times.
- Linux before sleep: `SET_POWER(SLEEP)` to keyboard and touchpad, then interrupt off in
  the driver and armed as a wake-up; the EC is told of the standby (command `0x01`,
  flag 2). After it: `SET_POWER(ON)` and a wait of 60 ms.
- On battery the EC stops most of its work about 10 s into standby
  (`docs/windows-firmware-study-2026-12-25.md`).
- **Wi-Fi** (QCC2072): `ath12k` powers the firmware down for each sleep and loads it again
  at the wake, **but only while wake-over-wireless (WoWLAN) is off**, as it is here. With
  it on, `ath12k_wow_op_suspend()` keeps the firmware up and suspends MHI, and
  `ath12k_core_suspend_late()` skips the power-down. The chip offers it (`iw phy`: magic
  packet, patterns, disconnect, GTK rekeying). Tried on `-37`: see proposal A.
- Windows reports "Standby (S0 Low Power Idle) **Network Connected**", and HP's
  `qcwlancol8480_1.inf` sets `wowEnable` = 1 with wake on pattern and magic packet. So the
  firmware probably stays up there. **That is an inference, not a measurement.**
- HP's ACPI gives the Wi-Fi port `_S0W` 4 (wake from D3cold) and power resources for D3.

## Proposals

| # | Proposal | State |
| --- | --- | --- |
| A | Turn WoWLAN on, so that Wi-Fi sleeps with its firmware up | a setting, no patch; **tried, works, but Wi-Fi wakes the laptop** |
| B | `drafts/0010`: refuse a sleep while the Wi-Fi firmware is recovering | applies, syntax-checked |
| C | `drafts/0011`: start the Wi-Fi firmware after the resume (needs B) | applies, syntax-checked |
| D | `drafts/0009`: leave the keyboard on in suspend | applies |

The patches go in number order after the whole `-37` series. No sign-off yet: the owner's.

**A. WoWLAN on (preferred for symptoms 2, 3 and 4).** For one test
`iw phy phy0 wowlan enable magic-packet`; for good, `wifi.wake-on-wlan=8` in a
`[connection-...]` section of NetworkManager's configuration.
- *For:* it removes the restart, and with it the delay, the failed starts and the
  recovery behind the freeze. The driver has the code, and Windows seems to do the same.
- *Against:* the network can wake the laptop. The PCIe port must keep the chip alive: the
  port's driver (`dw_pcie_suspend_noirq()`) either leaves the link up, which may keep the SoC out of its
  deepest sleep, or takes it to D3cold, where the chip needs its own power and WAKE#. The
  log already has `Timeout waiting for L2 entry` for this port. A dead chip at the wake
  would end in the same recovery as now.
- *Tried on `-37`, on battery* (`captures/2026-12-27-k37-wake/wow/`): 31 practice sleeps and
  5 real ones without a firmware load, a failed start or a freeze. Programs run 1.0 s after
  a real wake (2.6 to 4.7 before), about 1.5 s after a practice one (2.6, or 3.8 with a
  failed start). In 24 minutes asleep the SoC was in its deepest state 93 % of the time.
  Power about 0.75 W over 25 minutes, a minute awake with the lid closed included.
- *The fault:* **3 of the 5 real sleeps were ended by Wi-Fi's wake line** (IRQ 231, GPIO
  148) with the lid closed and only magic packets asked for: twice after 0.3 s, once
  after 11 minutes, perhaps when its network went out of range. logind put the laptop to
  sleep again about 30 s later each time. One practice sleep also ended early, reason
  unknown.
- NetworkManager still dropped and rejoined the network at each wake (7 s), as WoWLAN was
  set with `iw` behind its back; its own setting has not been tried. mac80211 warned
  twice about a scan still running at the resume.
- *New question 13:* what does Windows arm as a wake reason, what does it do with a
  wake by a lost network while the lid is closed, and does it quiet the wake line first?
- *Decided by:* questions 7 and 8. *Accept if* the SoC still reaches CX sleep, the power
  asleep stays near 0.6 W, and 30 practice sleeps and 10 real ones bring Wi-Fi back.

**B. Refuse to sleep during a recovery (symptom 4).**
- *For:* right whatever else is chosen, as firmware can crash at any time. Today the
  driver waits 5 s, then takes the link down under the running recovery. It
  cannot finish by waiting: new MHI devices are not probed during a suspend.
- *Against:* a closed lid may not put the laptop to sleep at once, for up to 30 s. It
  relies on systemd to try again. That this is the freeze's cause is likely, not proven.
- *Decided by:* question 10.

**C. Start the firmware after the resume (symptom 2).**
- *For:* takes 1.4 to 3.6 s out of every wake even if the start fails, without needing to
  understand why it fails. It uses the path that already works after a failed start.
- *Against:* it hides the restart instead of removing it. Wi-Fi is back no sooner, the
  first start still fails as often, mac80211 warns at every wake, and programs see the
  interface close. It adds a window at each wake in which a sleep is refused (B). It
  changes the WCN7850 too, so it would stay our own patch.
- *Decided by:* use it only if A cannot work. With A on, its code is not reached.

**D. Keyboard on in suspend (symptom 1).**
- *For:* three lines, an existing quirk, and a clean test: if the first key then always
  wakes the laptop, the sleep command is the cause. The keyboard is behind the EC, which
  has a standby of its own, so the cost in power may be small (not measured).
- *Against:* the owner's objection: HP's ACPI marks the interrupt as able to wake, so the
  keyboard should sleep and still wake. It would hide a wrong order or a missing step,
  and does nothing if the EC's standby swallows the key.
- *Decided by:* questions 1 to 5. If Windows sends `SET_POWER(SLEEP)` and never misses a
  key, find the difference and drop D, or keep it as a test only.

## Questions: keyboard and EC

1. Does the first key press wake Windows after 5 s, 30 s and 10 minutes of sleep, on
   battery and on the charger? One press each; count the misses. A plain key and Ctrl.
2. What is sent to the keyboard before standby, in which order: `SET_POWER(SLEEP)`, other
   reports, the vendor reports `0x0a`/`0x0b`? In `hidi2c.sys` and HP's EC and HID drivers.
3. When is the EC told of the standby relative to that, and is it told anything else
   (which keys may wake)? Same after the wake.
4. EC firmware: what happens to a key while the keyboard is in SLEEP, and while the EC is
   in its deeper standby? Does it pull GPIO 67 low, for how long, and is the line released
   if nobody reads the report? Does the first press only wake the EC?
5. How are pins 704 and 896 set for sleep in the GPIO driver and the PDC: level or edge,
   latched or not? Linux keeps them level.
6. After a wake by key: is that key delivered to the lock screen, or dropped?

## Questions: Wi-Fi

7. Does the firmware stay up in standby: device state (D0, D3hot, D3cold), the PCIe link,
   the MHI state (M3), and the power rails? For a sleep of 1 minute and of 10.
8. If it stays up, the exact order into and out of sleep: WMI wake-over-wireless commands,
   the handshake, MHI M3, the link, `_PS3`/`_DSW`; and which of it Linux' `ath12k` already
   has for WCN7850 or QCC2072.
9. If it does start again: how long does it take, how often does it fail, and what
   does Windows wait for? The boot loader's event is what goes missing in Linux.
10. What does Windows do if the laptop sleeps again during a Wi-Fi recovery?

## Questions: the whole wake

11. Time from the key or lid to the screen and to the lock screen, with a video or an ETW
    trace. Which devices does the screen wait for? A sleep study shows the slow ones.
12. NVMe and Wi-Fi links take 0.3 s each in Linux, one after the other. In Windows?

13. The question under proposal A: wake reasons, a lost network, and the wake line.
14. **Standby power.** Windows' sleep study of this laptop (September, on battery) has 11
    standby periods over half an hour: 0.17 to 0.25 W in seven of them, the 18 hour one
    included, and 0.7 to 1.1 W in four; 0.32 W on average. Linux takes about 0.6 W, and
    0.75 W with WoWLAN and its self-wakes, although the SoC is in its deepest state over 90 %
    of the time. What does Windows switch off that Linux leaves on, and what were the
    four expensive periods? Target: 0.2 W.

**Wanted:** a table "step, Windows, Linux" for keyboard, EC and Wi-Fi; binary versions,
hashes and function addresses; a decision on each of A to D with the reason; and the
patches for `-38`, marked untested. HP's files and long decompiled listings stay out of commits.
**Do not provoke speaker pops, and no EC or firmware writes.** Test sleeps on
Windows need the owner: ask first, and keep them few.
