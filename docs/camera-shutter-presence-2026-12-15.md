# Camera shutter, presence sensing and cursor jumps, December 15, 2026

Three observations from the owner during kernel `-27`'s A/V-tree boot
(`docs/runbook-results-27-2026-12-15.md`, section C). On Windows the camera
app shows a "restricted" sign when the privacy shutter is closed, and
Windows has locked the laptop when the owner walked away with their phone
still next to it. On Linux the
cursor sometimes jumps; that does not happen on Windows.

## Camera privacy shutter: reported by the camera, over UVC

The shutter is a mechanical slider over both camera functions
(`30c9:00d9`, RGB and IR). Closed, both functions deliver uniform black
frames (raw YUYV Y=16, U=V=128).

The camera reports the shutter itself. Its Camera Terminal lists Privacy in
`bmControls` (`0x0024000e`), and `uvcvideo` exposes it as the read-only
V4L2 control `privacy`:

- **Idle** (no stream), the control reads 0 whether the shutter is closed or
  open. `-26` read it only this way and concluded there was no shutter
  sensor (`docs/runbook-results-26-2026-11-22.md`).
- **While streaming**, it follows the shutter. It goes to 1 about 0.6 s after
  the picture goes dark and back to 0 when the shutter opens, over five
  closes (`captures/2026-12-15-k27/camera-shutter-privacy-watch.txt`):

      6.0s luma= 16.5 privacy: 0
      6.6s luma= 16.0 privacy: 1
      9.1s luma=204.0 privacy: 0

That is the in-band mechanism Windows' camera stack supports, and most
likely the source of its "restricted" sign. Linux already has the driver
side. What is missing is an application that watches the control (V4L2
control events) and says so. The GNOME camera app does not. The camera
controller's only ACPI GPIO (`\_SB.USB4`, pin 9) is an output-only
`GpioIo`, so it is not a shutter sense line.

The camera has no further function for presence sensing. Its fifth
interface is `Camera DFU Device` (class 0xFE, subclass 1: firmware update)
on Windows and on Linux.

## Walk-away lock: no sensor, cause on Windows still open

Issue #21 (closed 2026-11-06, `docs/status.md`, "Sensors") settled the
hardware. Windows enumerates a "Qualcomm Human Presence Sensor"
(`QCOM0FF8`, DSDT `\_SB.HPS0`, `_STA` 0x0F, no resources) and two
"All-Ways Aware Sensor Platform" devices (`QCOM0693` lid and `QCOM0694`
base, `_CID QCOM1006`). The latter two depend on `\_SB.ADSP`, `ARPC`,
`IPC0` and `SEND`. But HP installs Qualcomm's CRD **"nosensor"**
configuration (`qcSensorsConfigCrd8480_nosensor`, 5132.1216.0.0), and
Windows' sensor API lists no sensor of any kind. Qualcomm's presence
feature needs an always-on MIPI camera; the configuration names the
reference boards' IMX688 and OV08X. This laptop's cameras are USB. So
there is no presence sensor for Linux to bring up.

Issue #21 put Windows' occasional self-locking down to Bluetooth Dynamic
Lock (enabled, with a paired phone). The owner has since seen Windows lock
when they walked away **with the phone still next to the laptop**, which
Dynamic Lock should not do. The remaining explanations are all software:
- Dynamic Lock reacting to a weak or dropped Bluetooth signal from a
  sleeping phone, not to distance;
- the ordinary idle lock (screen off, then sign-in required);
- an HP application's walk-away lock that uses the USB IR camera in
  software (myHP or HP's presence features on other models do this).

To check on the next Windows boot, read-only:
1. Settings › Accounts › Sign-in options: Dynamic lock, and "If you've been
   away, when should Windows require you to sign in again?". Settings ›
   System › Power: the screen-off timeout. Settings › Privacy › Presence
   sensing: whether it is listed at all.
2. Installed HP software (`Get-AppxPackage *HP*`, Programs and Features,
   services) for a presence, privacy or walk-away feature, and whether it
   holds the IR camera (`HP IR Camera`, `USB\VID_30C9&PID_00D9&MI_02`).
3. Around a lock, the event log: Security 4800 (workstation locked), and
   the `Microsoft-Windows-...` channels for Dynamic Lock and presence.
4. The camera's privacy property (`KSPROPERTY_CAMERACONTROL_PRIVACY`) with
   the shutter closed and open, to confirm it is the same UVC control.

## Cursor jumps: not caught yet

The owner sees the cursor jump now and then on Linux, but not on Windows.
The cause is open: an accidental or palm touch on the touchpad, a ghost
touch on the touchpad or the touchscreen, or palm rejection failing.

What is known:
- Both I²C HID devices bind to `hid-multitouch`. The touchpad
  (`04F3:32EF`, 4151×2606 at 31 units/mm, about 134×84 mm) also creates a
  separate "Mouse" input device. Motion there would bypass libinput's
  touchpad palm handling.
- udev tags the keyboard, touchpad and touchscreen `ID_INTEGRATION=internal`.
  **Corrected 2026-12-25:** this note concluded from it that libinput pairs
  the keyboard and touchpad for disable-while-typing. It does not; see below.
- The kernel log has no I²C HID error apart from one touchscreen
  `i2c_hid_get_input: IRQ triggered but there's no data` at boot.
- A 1.5-minute event recording (touchpad contacts and large steps, the
  "Mouse" node, touchscreen contacts, and keyboard timing without key
  codes) saw no "Mouse" node motion and no position jump. It saw two
  touchpad contacts at the right edge while typing. It was stopped as too
  short for a rare event.

Catching it needs an always-on recorder: a small service that keeps a ring
buffer of the same summary (no key codes) and writes the last minute to
`/var/log/glymur/` when the owner presses a marker key combination. The
anomalies it would flag are motion on the touchpad's "Mouse" node,
touchscreen contacts the owner did not make, and single-frame touchpad
steps over about 15 mm. `libinput-tools` (`libinput record`) is the
fallback, but it records key codes, so it suits only short, deliberate
sessions.

### Correction, December 25: the touchpad most likely stays on while typing

The owner's jumps are the text cursor moving while typing with resting palms;
the arrow stays. Measured on this laptop under macOS: palms make taps, because
the touchpad reports "not a finger" late or not at all, and it has no contact
size or pressure to judge by.

Linux should block this with disable-while-typing, but libinput 1.31.3 (the
version in the November 10 log, and Ubuntu 26.10's package) pairs a touchpad
only with a keyboard that a quirk marks as internal. Its quirks cover PS/2 and
some named devices, not I²C or `0416:C300`, and it does not read
`ID_INTEGRATION` for keyboards. 1.32.0 reads it; 1.33.0 also has a quirk for
I²C keyboards, added for the same fault on another arm64 laptop. This is from
libinput's source, not from a test on this laptop.

`install-from-usb.sh` adds the same quirk to
`/etc/libinput/local-overrides.quirks`; it applies from the next login on. To
check, with a line `dwt activated` expected within a few seconds:

    sudo libinput debug-events --verbose | grep --line-buffered 'dwt activated'

`libinput list-devices` and GNOME's switch show the option as on even without
a paired keyboard, so they prove nothing.

Open: libinput also logged `Touch jump detected and discarded` for this
touchpad on `-17` and `-21`. It drops those; their cause is not known.
