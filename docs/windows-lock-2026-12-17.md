# Windows' walk-away lock and the sensors, December 17, 2026

Follows `docs/camera-shutter-presence-2026-12-15.md`, which left four
read-only Windows checks. The owner describes the lock more exactly. A few
seconds after they walked away, with the phone left next to the laptop,
the lock-screen background came up. A keypress brought the desktop back
with no password prompt.

## What the checks found (non-elevated, read-only)

- **Windows Hello face sign-in is set up.** The face credential provider
  is registered, and the enrolment app last used the camera on
  2026-10-16. The Biometrics log shows the face unit created many times
  a day. A keypress at the lock screen starts the IR camera, and Hello
  signs in without a prompt. So "no password prompt" does not mean the
  session was not locked.
- **No application watches the camera.** In the camera consent store,
  apps last used the camera between 2026-10-13 and 2026-10-27. Windows
  Hello's own use is not listed there. So no HP or other app keeps the
  IR camera open to detect presence.
- **Dynamic Lock is on** (`EnableGoodbye` 1), with an iPhone paired.
- **Idle settings:**
    - the screen turns off after 180 s;
    - standby comes after 300 s on AC and 1200 s on battery;
    - sign-in is required every time (`DelayLockInterval` 0).

  The System log shows Modern Standby entered for "Idle Timeout" several
  times a day.
- **HP software:** myHP, HP Privacy Settings, HP System Event Utility and
  HP EnergyStar. The Privacy Settings app's data holds only consent logs.
- **Sensors:** Windows still lists the Human Presence Sensor (`QCOM0FF8`)
  and the two "All-Ways Aware" platform devices (`QCOM0693`, `QCOM0694`).
  HP's sensor configuration is Qualcomm's "nosensor" one, so they have no
  physical sensor behind them.

## Reading

A lock within seconds is neither the idle path (minutes) nor a presence
sensor (none exists, and nothing uses the camera). Dynamic Lock is the
only feature left that locks on its own. It acts when the paired phone's
Bluetooth signal drops, which a sleeping iPhone's link can do while it
lies next to the laptop. Whether each lock came from it is not proven: the
lock events (Security 4800/4801) need an elevated session. To check, in
an elevated PowerShell (read-only):

    Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4800,4801; StartTime=(Get-Date).AddDays(-7)} |
        Select-Object TimeCreated, Id | Format-Table -AutoSize

Then compare the lock times (4800) with when you walked away. To test the
reading directly, turn Dynamic Lock off for a few days (Settings ›
Accounts › Sign-in options).

## For Linux

Nothing here is a device for Linux to bring up:
- the camera's privacy shutter already reaches Linux as the UVC `privacy`
  control;
- the presence and motion sensors do not exist on this configuration;
- the IR camera works under `uvcvideo` and is all a Linux face sign-in
  (for example Howdy) would need.
