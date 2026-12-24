# Kernel -33 results, December 24, 2026

`install-from-usb.sh` ran on `-31` (daily tree, boot at 18:12, about two
minutes) and installed `7.4.0-glymur-33`. The runbook is
`docs/linux-runbook-33-2026-12-23.md`. Unsanitized logs are in
`.work/k33-2026-12-24/`. The boot stick was in the right USB-A port, a USB-C
hub (HDMI monitor, Dell receiver, a stick) in the left USB-C port and a
charger in the right one until A5's swap.

| Boot | Kernel, tree | What happened |
| --- | --- | --- |
| 18:12 (`5e5a34cd`) | `-31`, daily tree | the install only; **A0 was not run**, so there is no `-31` reading of the panel or the speaker cycle from today |
| 18:16 (`416e7cef`) | **`-33`, daily tree** | the runbook's A steps below |

## `-33` on the daily tree

| Step | Result |
| --- | --- |
| **A1 panel colour** | **pass.** `bpp = 24`, 2 lanes at 2.7 Gb/s, read 167 s after boot, before the screen had blanked. Blanked through Mutter (`PowerSaveMode` 3, then 0) and read again: still 24. The owner saw nothing wrong with the picture. With no A0 there is no fresh `-31` reading of 18, only the logs of 2026-09-29 |
| A2 basics | **pass.** No UBSAN, Oops, BUG or WARNING lines; nothing in `devices_deferred`; `present=1`, 74% discharging, then charging at 42 W from the right USB-C port (`qcom-battmgr-ac`/`-usb` still `online=0`, as on `-31`). ADSP and CDSP boot from the lowercase `hp/` path; the `HP` link is there |
| A2 GPU | **pass.** glmark2 **14505** (`-31`: 14958, 3% lower; the GPU at 1.7 GHz for 98 of 100 samples in both runs; this run partly on battery). `vkcube` 1000 frames, exit 0 |
| **A2a EC** | **pass** (`ec-test-20261224T190148.txt`, about 19:02–19:06). Fan and four thermistors read (0 rpm at 37–38 °C idle; 2527 rpm at 43 °C earlier). Backlight timeout `30s` turns the backlight off, `always` keeps it on. Three F5 presses step the level 1 → 0 → 2 → 1, each with GNOME's OSD, `brightness_hw_changed` and UPower following; a write to the LED is ignored without an LED-core error (v3). Left Shift+Fn toggles `fn_lock` and notifies it (F7: volume down, F7, volume down). **Holding F5 for 3 s changes the timeout** (`30s` → `3min`), notified after 5.4 s. Each mute LED lights alone on the right key (F6 speaker, F9 microphone). In the key capture F6 sent `KEY_MUTE` (keyboard), F9 `KEY_MICMUTE` through EC event `0x11`, F11 LCtrl+F17 (keyboard, as documented), F5 event `0x1d`, Shift+Fn `0x88` twice. **v3's fix holds:** EC events kept arriving for four minutes (11 events, the event line's interrupt count 11 → 15 during the capture), none stuck after the first. The owner reports the lid working |
| **A3 speakers** | **pass, 100 of 100.** Right after login 20 of 20 (`speaker-cycle-20261224T181802.txt`): every try after a bus suspend, 0 clashes, 0 parity errors, both amplifiers attached; the closing tone was heard. After A8's playback and four text-console switches (each a clash trigger on `-31`), 20 of 20 and then 60 of 60 (`-183758.txt`, `-184105.txt`). No clash or parity error in the 35 minutes of the boot, where `-31` clashed on most boots at session start. `link failed to disconnect` never appeared on the speaker bus (below for the headset bus) |
| A4 USB | the receiver, behind the hub in the left USB-C port, enumerated at 1.84 s and works, so a device attached at boot works without the reboot the runbook asks for. All four controllers and PHYs bound; the boot stick at SuperSpeed (5000M); the hub at 480M with the stick and the receiver (12M); the camera on `usb_hs`. No USB errors beyond the known `Failed to create device link` lines (`usb-test-20261224T182431.txt`) |
| **A5 external monitor** | **pass on both ports.** Left port: `DP-1`, 1600×900 over the hub's HDMI, GNOME lists it (`display-test-20261224T182514.txt`). The owner then moved the hub to the right port (the charger out): `DP-2`, 1600×900, enabled, GNOME lists it; the hub re-enumerated on `a800000.usb` (`usb_1`) with the receiver at full speed. No kernel error at the swap. The charger plugged into the left port afterwards charges (`ucsi.01` online) (`display-test-20261224T190929.txt`) |
| A6 display state | saved (`k33-dri-state.txt`), but with the monitor attached. The panel: `crtc-0` → mixer 0, CTL 0, DSPP 0, planes on `sspp_8` and `sspp_10`; the monitor: `crtc-1` → mixer 1, CTL 1, DSPP 1, `sspp_9`. No DSC |
| **A7 GPU thermal zones** | **pass.** All five `gpuss` zones: `passive` at 95 °C, `critical` at 115 °C, one cooling device each (`devfreq-3d00000.gpu`). The runbook's one-liner prints 0 cooling devices for every zone: its `grep -vc _` also drops `cdev0`, because the full path contains `thermal_zone` |
| **A8 audio after a pause** | **pass in the log** (`k33-a8-20261224T182357.txt`, run without the owner, PipeWire at 30%): 11 minutes of playback, a 70 s pause in which the bus suspended, playback again, then a switch to another file 20 s in. Every `pw-play` returned 0, both amplifiers stayed attached, and the kernel logged nothing at all for audio, no `Error queuing playback` or `CMD timeout`. The owner reports the sound coming back after a pause |
| Iris (not in the runbook) | **still failing.** Hardware H.264 decode (`check-video.sh`, `video-test-20261224T191503.txt`) ends in the same session errors as on `-31`, in the same counts (`0x4000003` fatal ×10, `0x4000004` ×15, `0x1000006/7/9` ×4 each); software decode works. **First hardware encode try:** `ffmpeg -c:v h264_v4l2m2m`, 2 s of 720p test pattern, fails the same way (`0x4000003` ×4, `0x1000005` ×8, `0x1000009` ×20), empty output. No SMMU fault. The firmware's version banner, tagged as an error (`VFW_E`), reaches the text console each time something opens the codec, here at every console switch; `echo 0x10 > /sys/kernel/debug/iris/fw_level` keeps only fatal messages until reboot |
| **B suspend** | **partly.** Four cycles slept and came back, with deep SoC sleep for 165 of 231 s in the longest, but the third lost Wi-Fi and kept the screen dark for about 114 s. The battery drain cycle was skipped (below) |

### The headset bus: `link failed to disconnect`

The headset SoundWire bus (`7630000`) logged `link failed to disconnect`
twice, at 10.0 and 16.3 s, its first two runtime suspends, and twice more
at the text-console switches (1356 and 1370 s), where WirePlumber
reconfigures the card. The message is
new: `backports/0115` adds the poll that prints it, and on a time-out it
gates the clock anyway, as `-31` always did. So the headset bus's frame
generator does not stop within the poll (about 50 ms) after `ClockStopNow`; the speaker bus
(`6c80000`), which the patch is for, never logged it. The `-31` boots never
show the line because it did not exist.

Unlike the speaker bus, `7630000` (`swr2`) is the primary of a pair: the
headset codec's bus borrows `swr1`'s (`6a80000`) lanes, and `swr1` has no
master of its own. `swr1` logs `swrm_wait_for_frame_gen_enabled: link status
not disconnected` once at 4.2 s, on `-31` too. Whether the shared lanes keep
`swr2`'s frame generator running is not known. The codec stays `Attached`.

## B. Suspend (`suspend-test-20261224T191734.txt`)

Same boot, with an external monitor on `DP-2`. `pm_test` freezer and devices
pass. All cycles are s2idle.

| Cycle | Came back after | CX, AOSS and DDR sleep | Wi-Fi |
| --- | --- | --- | --- |
| rtc (woken by hand) | 14 s | 0.5 s | reconnected |
| lid | 65 s | 17 s | reconnected |
| **button** | 128 s, **about 114 s of it awake with a dark screen** | 1 s | **lost** |
| lid on AC | 231 s, **the last 20 s or so awake with a dark screen** | **165 s** (75 entries) | still lost |
| drain, battery, 10 minutes | skipped by the owner | | |

The owner's notes:

- rtc: LED "breathe", keyboard backlight "off"; screen and input came back.
- button: "what the hell was that? The machine kind of completely froze, and
  the LED was breathing: no response to the keyboard or the power button.
  Shut the lid, and the LED did not work. I thought the machine was fully
  frozen and long-pressed the power button". Screen and input then came back.
- lid on AC: "that is so damn weird. the machine did not respond at all for a
  while. came up once I unplugged the charger".

### It was awake, waiting for the Wi-Fi driver

- **Button cycle:** the system woke after about 1 s asleep (wake IRQ 166, the
  lid line). The Wi-Fi PCIe link came up, but the QCC2072 firmware did not
  reach mission mode. `ath12k` waits 90 s for that
  (`MHI_TIMEOUT_DEFAULT_MS`) in `resume_early`, which took 93.3 s
  (`failed to start mhi: -110`), then 20 s more in `resume` for a restart that
  could not happen. User space stays frozen and the screen off until both
  end. Six power-key presses were logged at the moment it finished.
- **Lid on AC cycle:** the failed start had left the driver's MHI state at
  `INIT`, so it refused to start the chip (`-22`) and waited the 20 s again.
  The logged wake IRQ is the lid's, so the charger's removal probably only
  coincided with the end of the wait.
- **Wi-Fi stays down** (`wlo1` unavailable, `WMI_PDEV_SET_PARAM` errors, `-108`).
  A reboot should restore it; not yet confirmed.
- **Why the firmware did not start is not known.** No earlier suspend in the
  journals shows it. `Timeout waiting for L2 entry! LTSSM: 0x11` on the Wi-Fi
  port is not the cause by itself: the good cycles here and on `-31` log it
  too.
- This does not explain the freezes on battery (`-21`, `-26`, `-31`).

`patches/kernel/drafts/0120` bounds the wait in resume to two tries of 5 s
with a chip reset between them, and skips the device afterwards if both fail.
It applies to `-33`'s source and passes `checkpatch`; it is **not compiled or
tested**. (Later the same day: replaced by `backports/0128` in `-34`, which also
recovers Wi-Fi in the background.)

### The external monitor after the button cycle

At 19:23:45, when the desktop came back, `DP display prepare failed, rc=-107`,
then about 3 s of `vblank timeout` and `frame done timeout` on the external
output's encoder. Not investigated.

The owner answered "y" to keeping suspend enabled, so it was unmasked at the
end of the test. Until the Wi-Fi fault is fixed, mask it again:
`sudo systemctl mask sleep.target suspend.target`.

### An accidental fifth suspend, 19:34

The owner chose Suspend instead of Shut Down in GNOME, in the same boot with
Wi-Fi still down. It took about 54 s from the click to a working desktop:

| Time | What happened |
| --- | --- |
| 19:34:56 | suspend requested |
| 19:35:20 | power key pressed, before the system had suspended |
| 19:35:27 | `gnome-shell` still held its delay lock, so logind gave up waiting after 30 s; suspend entry |
| 19:35:50 | back, after 23 s, most of it the known 20 s `ath12k` wait (`-22`, then `-110`) |

So the Wi-Fi fault repeats on every suspend after the first failure, as in the
lid on AC cycle. `drafts/0120` is meant to remove this wait. Why
`gnome-shell` held its lock is not known. The wake source was not logged.

### The boot stick drops off USB after a resume

From the resume of the lid on AC cycle (19:27:37) the SanDisk boot stick in
the right USB-A port kept resetting: `Device not responding to setup address`,
`device not accepting address N, error -71`, then `Device offlined` and read
errors on `sda` at 19:30:24. It disconnected and came back several times until
19:32:02, when it stayed away. After the 19:35 resume it enumerates at
SuperSpeed again, but it is still being reset and has no block device
(19:36). The first three cycles had no such errors. It is the signature seen
at boot on `-30` (`docs/runbook-results-31-2026-12-17.md`). Whether the
stick, the port or the controller's resume is at fault is not known.

## Still open

- Suspend: compile and test `drafts/0120`; the 10-minute cycle on battery.
- The boot stick after a resume: does a power cycle bring it back, and does
  it happen again?
- The external monitor's failed start after a resume.
