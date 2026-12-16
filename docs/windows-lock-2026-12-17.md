# Windows' walk-away lock and the sensors, December 17, 2026

Follows `docs/camera-shutter-presence-2026-12-15.md`, which left four
read-only Windows checks. The owner describes the lock more exactly. A few
seconds after they walked away, with the phone left next to the laptop,
the lock-screen background came up. A keypress brought the desktop back
with no password prompt.

## What the checks found (non-elevated, read-only)

- **Windows Hello face sign-in is set up.** The face credential provider
  is registered, and the enrolment app last used the camera on
  2026-10-16. With the shutter closed it cannot sign anyone in (below).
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

The owner added a detail: the camera's privacy shutter was closed. So
Windows Hello could not have signed them in, and a keypress that goes
straight to the desktop means the session was never locked. Windows
showed the lock-screen picture without requiring sign-in. That also rules
out Dynamic Lock for these cases, since a Dynamic Lock asks for the PIN.

What fits is the idle path:
- after 180 s without input, the screen goes off and the laptop enters
  Modern Standby. The System log records it as Kernel-Power 506, "Idle
  Timeout", several times a day, each ended later by "Input Keyboard";
- on the way back Windows shows the lock-screen picture first;
- this wake does not require sign-in, so a key goes straight to the
  desktop.

The power plan stores no value for "require sign-in on wakeup"
(`CONSOLELOCK`), so Windows' default applies. If the owner had been idle
at the keyboard for close to three minutes, for example reading, before
walking away, the screen went off seconds after they left. To confirm:
- **The trigger:** compare an incident's time with the 506 "Idle
  Timeout" entries (Event Viewer › System, source Kernel-Power).
- **The setting:** Settings › Accounts › Sign-in options, "If you've been
  away, when should Windows require you to sign in again?". It shows the
  sign-in setting in effect.

No sensor or HP feature is involved: no app has used the camera since
October, and the presence and motion sensors do not exist on this
configuration.

## For Linux

Nothing here is a device for Linux to bring up:
- the camera's privacy shutter already reaches Linux as the UVC `privacy`
  control;
- the presence and motion sensors do not exist on this configuration;
- the IR camera works under `uvcvideo` and is all a Linux face sign-in
  (for example Howdy) would need.
