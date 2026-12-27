#!/usr/bin/env python3
"""Records every sleep until the lid is open again: length, battery, wake reason.

    sudo python3 record-sleeps.py

Close the lid whenever you like and leave it; open it when you are back. A sleep
that ends by itself is recorded, and logind starts the next one while the lid is
closed. Ends 20 s after the lid was opened. Ctrl+C ends it too.
"""
import os
import re
import subprocess
import sys
import time

BAT = "/sys/class/power_supply/qcom-battmgr-bat/"
CXSD = "/sys/kernel/debug/qcom_stats/cxsd"
KEEP = re.compile(r"wow_reason|wow_pg_fault|wow wakeup host reason|Triggering wakeup|"
                  r"Timekeeping suspended|suspend entry|htc suspend not complete|CMD timeout")


def text(path):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return ""


def energy():
    return int(text(BAT + "energy_now") or 0) / 1000


def asleep():
    return time.clock_gettime(time.CLOCK_BOOTTIME) - time.clock_gettime(time.CLOCK_MONOTONIC)


def cxsd():
    s = dict(re.findall(r"^([^:\n]+): *(\d+)", text(CXSD), re.M))
    return int(s.get("Count", 0)), int(s.get("Accumulated Duration", 0)) / 19.2e6


def lid_closed():
    r = subprocess.run(["busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
                        "org.freedesktop.login1.Manager", "LidClosed"], capture_output=True, text=True)
    return r.stdout.split()[-1:] == ["true"]


def wake_irq():
    n = text("/sys/power/pm_wakeup_irq")
    for line in text("/proc/interrupts").splitlines():
        if n and line.split(":")[0].strip() == n:
            return f"{n} {line.split()[-1]}"
    return n or "none"


def why():
    lines = subprocess.run(["dmesg"], capture_output=True, text=True).stdout.splitlines()
    start = max((i for i, s in enumerate(lines) if "PM: suspend entry" in s), default=0)
    return [s for s in lines[start:] if KEEP.search(s)]


def main():
    if os.geteuid():
        sys.exit("run with sudo")
    if text(BAT + "status") != "Discharging":
        sys.exit("unplug the charger first")
    if not text(CXSD):
        sys.exit("no sleep counters: sudo modprobe qcom_stats")
    first = (time.time(), asleep(), energy())
    last = (asleep(), energy(), cxsd())
    print(f"start {time.strftime('%F %T')}, battery {first[2]:.0f} mWh", flush=True)
    n = 0
    opened = None
    waited = time.monotonic()
    try:
        while True:
            time.sleep(1)
            now = asleep()
            if now - last[0] > 1:
                n += 1
                length, e0, c0 = now - last[0], last[1], last[2]
                e1, c1, irq = energy(), cxsd(), wake_irq()
                lines = why()
                time.sleep(5)
                # Asleep again already: that is the next sleep's
                again = asleep() - now > 1
                e2 = e1 if again else energy()
                deep = c1[1] - c0[1]
                print(f"\nsleep {n}, until {time.strftime('%T')}: {length:.0f} s, lowest state {deep:.0f} s "
                      f"({100 * deep / length:.1f} %), entered {c1[0] - c0[0]} times")
                print(f"  battery {e0:.0f} -> {e1:.0f} mWh, 5 s later {e2:.0f}: "
                      f"{(e0 - e1) * 3.6 / length:.3f} W, at most {(e0 - e2) * 3.6 / length:.3f} W")
                print(f"  woken by interrupt {irq}")
                for s in lines:
                    print("  " + s)
                sys.stdout.flush()
                os.sync()
                opened = None
                last = (now, e1, c1) if again else (now, e2, cxsd())
                continue
            last = (now, energy(), cxsd())
            if n and not lid_closed():
                opened = opened or time.monotonic()
                if time.monotonic() - opened > 20:
                    break
            else:
                opened = None
            if not n and time.monotonic() - waited > 600:
                print("RESULT: FAIL: no sleep within 10 minutes")
                return 1
    except KeyboardInterrupt:
        pass
    total = asleep() - first[1]
    span = time.time() - first[0]
    used = first[2] - energy()
    print(f"\n{n} sleeps, {total:.0f} s asleep of {span:.0f} s; {used:.0f} mWh in all, {used * 3.6 / span:.3f} W on average")
    print(f"RESULT: {'recorded' if total >= 1800 else 'recorded, but shorter than half an hour: the battery figure is rough'}")
    return 0


sys.exit(main())
