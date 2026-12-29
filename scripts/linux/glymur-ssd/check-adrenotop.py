#!/usr/bin/env python3
"""adrenotop on the real Adreno, against the kernel's own counters. About a minute.

    sudo python3 check-adrenotop.py        (from a terminal of the desktop, which stays quiet meanwhile)
    sudo python3 check-adrenotop.py --idle (only: does the GPU still go idle beside it? two minutes, windows minimised)
    sudo python3 check-adrenotop.py --video (only: the line for the video unit; two and a half minutes, needs ffmpeg)

See README.md. Results, without host name, user name and command lines: /var/log/glymur/adrenotop-<time>/
"""
import argparse
import fcntl
import glob
import json
import os
import pty
import pwd
import re
import select
import shlex
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import termios
import threading
import time

LOAD = "glmark2-es2-wayland -s 1600x1000 -b terrain:duration=90"
results = []


def say(name, verdict, detail=""):
    results.append((name, verdict, detail))
    print(f"{verdict:5} {name}{': ' + detail if detail else ''}", flush=True)


def judge(name, good, detail=""):
    say(name, "PASS" if good else "FAIL", detail)


def read(path, default=None):
    try:
        with open(path) as file:
            return file.read().strip("\0\n ")
    except OSError:
        return default


def number(path):
    text = read(path)
    return int(text) if text and text.lstrip("-").isdigit() else None


# The kernel's side

def gpu_devfreq():
    for path in glob.glob("/sys/class/devfreq/*"):
        if "qcom,adreno" in (read(f"{path}/device/of_node/compatible") or "").split("\0"):
            return path
    return None


def energy_zone():
    for path in glob.glob("/sys/class/powercap/qcom-spel*"):
        if read(f"{path}/name") == "igpu":
            return path
    return None


def clients():
    """Each DRM client of msm once: the processes that hold it, busy time in ns, resident bytes"""
    found = {}
    for path in glob.glob("/proc/[0-9]*/fdinfo/*"):
        text = read(path) or ""
        if "drm-driver:\tmsm" not in text:
            continue
        values = dict(re.findall(r"^(drm-[a-z-]+):\s*(.*)$", text, re.M))
        unit = {"": 1, "KiB": 1024, "MiB": 1024 ** 2}
        size, _, scale = values.get("drm-resident-memory", "0").partition(" ")
        holders = found.get(values.get("drm-client-id"), (set(),))[0] | {int(path.split("/")[2])}
        found[values.get("drm-client-id")] = (holders, int(values.get("drm-engine-gpu", "0 ns").split()[0]),
                                              int(size) * unit[scale])
    return found


class Kernel(threading.Thread):
    """Clock and temperature all the time, busy time and energy from start to end"""

    def __init__(self, devfreq, zone):
        super().__init__(daemon=True)
        self.devfreq, self.zone, self.go = devfreq, zone, True
        self.clocks, self.temperatures = [], []
        self.gpu_zones = [path for path in glob.glob("/sys/class/thermal/thermal_zone*") if (read(f"{path}/type") or "").startswith("gpu")]

    def run(self):
        first, energy, began = clients(), number(f"{self.zone}/energy_uj"), time.monotonic()
        while self.go:
            self.clocks.append(number(f"{self.devfreq}/cur_freq"))
            self.temperatures.append(max((number(f"{path}/temp") or 0 for path in self.gpu_zones), default=0))
            time.sleep(0.1)
        last, gone = clients(), time.monotonic() - began
        after = number(f"{self.zone}/energy_uj")
        busy = [100 * max(0, now - first.get(key, (0, now, 0))[1]) / 1e9 / gone for key, (_, now, _) in last.items()]
        self.load = min(100, sum(busy))
        # What each process holds alone, and with the clients it shares (as
        # systemd does for logind): a shared one may be shown at any holder.
        self.alone, self.held, self.total = {}, {}, sum(size for _, _, size in last.values())
        for holders, _, size in last.values():
            for pid in holders:
                self.held[pid] = self.held.get(pid, 0) + size
                self.alone[pid] = self.alone.get(pid, 0) + (size if len(holders) == 1 else 0)
        # Clients that process 1 or logind keeps open for somebody else
        keepers = {pid for holders, _, _ in last.values() for pid in holders
                   if pid == 1 or read(f"/proc/{pid}/comm") == "systemd-logind"}
        self.shared = [(sorted(holders & keepers), sorted(holders - keepers)) for holders, _, _ in last.values()
                       if holders & keepers and holders - keepers]
        own = {pid for holders, _, _ in last.values() if not holders - keepers for pid in holders}
        self.bare = {pid for held, _ in self.shared for pid in held} - own
        self.details = [{"client": key, "bytes": size, "holders": {pid: read(f"/proc/{pid}/comm") for pid in sorted(holders)}}
                        for key, (holders, _, size) in last.items() if holders & keepers]
        self.power = None if energy is None or after is None or after < energy else (after - energy) / gone / 1000

    def finish(self):
        self.go = False
        self.join()


# adrenotop's side

def as_user(user):
    if not user.pw_uid:
        return {}
    return {"user": user.pw_uid, "group": user.pw_gid, "extra_groups": os.getgrouplist(user.pw_name, user.pw_gid)}


def user_environment(user):
    runtime = f"/run/user/{user.pw_uid}"
    display = [os.path.basename(path) for path in sorted(glob.glob(f"{runtime}/wayland-*")) if not path.endswith(".lock")]
    return {"HOME": user.pw_dir, "USER": user.pw_name, "PATH": os.environ["PATH"], "XDG_RUNTIME_DIR": runtime, "TERM": "xterm-256color",
            "LC_ALL": "C.UTF-8", "WAYLAND_DISPLAY": display[0] if display else "wayland-0"}


def records(program, seconds, devfreq, zone):
    """adrenotop's JSON records and the kernel's counters over the same time"""
    kernel = Kernel(devfreq, zone)
    with tempfile.TemporaryFile("w+") as file:
        process = subprocess.Popen([program, "-l", "-d", "10"], stdout=file)
        kernel.start()
        time.sleep(seconds)
        kernel.finish()
        process.terminate()
        process.wait(timeout=10)
        file.seek(0)
        text = file.read()
    found = []
    for part in text.split("\x1e"):
        try:
            if part.strip():
                found.append(json.loads(part))
        except ValueError:
            pass  # the one that was cut off
    return [record["devices"][0] for record in found if record.get("devices")][1:], kernel


def mean(values):
    values = [value for value in values if value is not None]
    return sum(values) / len(values) if values else None


def compare(phase, devices, kernel):
    load = mean([device.get("gpu_util") for device in devices])
    judge(f"{phase}: load", load is not None and abs(load - kernel.load) <= 10, f"adrenotop {load}, kernel {kernel.load:.0f} %")
    clocks = [device.get("gpu_clock") for device in devices if device.get("gpu_clock") is not None]
    seen = [clock for clock in kernel.clocks if clock is not None]
    good = bool(clocks and seen) and min(seen) - 1e6 <= min(clocks) and max(clocks) <= max(seen) + 1e6
    detail = f"adrenotop {min(clocks) / 1e6:.0f}-{max(clocks) / 1e6:.0f}, kernel {min(seen) / 1e6:.0f}-{max(seen) / 1e6:.0f} MHz" if clocks and seen else "no value"
    judge(f"{phase}: clock", good, detail)
    temperatures = [(device["temp"] - 273150) / 1000 for device in devices if "temp" in device]
    low, high = min(kernel.temperatures) / 1000, max(kernel.temperatures) / 1000
    good = bool(temperatures) and low - 2 <= min(temperatures) and max(temperatures) <= high + 2
    judge(f"{phase}: temperature", good, f"adrenotop {temperatures}, hottest GPU zone {low:.1f}-{high:.1f} C")
    power = mean([device.get("power_draw") for device in devices])
    if kernel.power is None:
        say(f"{phase}: power", "SKIP", f"the counter could not be read or started again (adrenotop {power} mW)")
    else:
        judge(f"{phase}: power", power is not None and abs(power - kernel.power) <= max(300, kernel.power / 4),
              f"adrenotop {power and round(power)}, counter {kernel.power:.0f} mW")
    shown = {process["pid"]: process.get("gpu_mem_bytes_alloc") for process in devices[-1].get("processes", [])} if devices else {}
    slack = 32 << 20
    wrong = [pid for pid, size in kernel.held.items()
             if not kernel.alone[pid] * 0.8 - slack <= (shown.get(pid) or 0) <= size * 1.2 + slack]
    listed = sum(shown.get(pid) or 0 for pid in kernel.held)
    total = devices[-1].get("mem_used", 0) if devices else 0
    # The total counts shared buffers once, so it may be lower than the sum.
    judge(f"{phase}: memory", not wrong and total <= kernel.total * 1.2 + slack and abs(listed - kernel.total) <= kernel.total / 5 + slack,
          f"{len(kernel.held)} processes, {len(wrong)} differ; in total {total >> 20} MiB, listed {listed >> 20} MiB, clients {kernel.total >> 20} MiB")
    shared_with_systemd(phase, devices, kernel.shared, kernel.bare, kernel.details)
    return load, power


def shared_with_systemd(phase, devices, shared, bare, details=()):
    """What systemd or logind only keeps open belongs to the other holder"""
    name = f"{phase}: shared with systemd"
    if not shared or not bare:
        return say(name, "SKIP", "neither process 1 nor logind shares a client here")
    wrong = {}
    for device in devices:
        for process in device.get("processes", []):
            values = {key: process[key] for key in ("gpu_mem_bytes_alloc", "gpu_usage") if process.get(key) is not None}
            if process["pid"] in bare and values:
                wrong[process["pid"]] = values
    judge(name, bool(devices) and not wrong,
          f"{len(shared)} shared clients; " + (f"shown at the wrong process: {wrong}; clients: {list(details)}" if wrong else "none shown at systemd or logind"))


class Live:
    """The live view in a terminal of its own, which is only read here"""

    def __init__(self, program, user, *arguments):
        self.pid, self.terminal = pty.fork()
        if not self.pid:
            if user.pw_uid:
                os.initgroups(user.pw_name, user.pw_gid)
                os.setgid(user.pw_gid)
                os.setuid(user.pw_uid)
            os.execve(program, [program, *arguments], user_environment(user))
        self.size(34, 110)

    def size(self, rows, columns):
        fcntl.ioctl(self.terminal, termios.TIOCSWINSZ, struct.pack("HHHH", rows, columns, 0, 0))

    def shown(self, seconds):
        data, end = b"", time.time() + seconds
        while time.time() < end:
            if select.select([self.terminal], [], [], 0.05)[0]:
                try:
                    data += os.read(self.terminal, 65536)
                except OSError:
                    break
        return data.decode("utf8", "replace")

    def keys(self, keys, seconds):
        os.write(self.terminal, keys)
        return self.shown(seconds)

    def cpu(self):
        fields = read(f"/proc/{self.pid}/stat").rsplit(")", 1)[1].split()
        return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")

    def end(self):
        """The exit status, or None when it had to be killed"""
        for _ in range(30):
            pid, status = os.waitpid(self.pid, os.WNOHANG)
            if pid:
                return status
            time.sleep(0.1)
        os.kill(self.pid, signal.SIGKILL)
        os.waitpid(self.pid, 0)
        return None


def asleep(gpu, seconds, live=None):
    """How much of the time the GPU was runtime suspended, in %"""
    before, began = number(f"{gpu}/power/runtime_suspended_time"), time.monotonic()
    live.shown(seconds) if live else time.sleep(seconds)
    after = number(f"{gpu}/power/runtime_suspended_time")
    return None if before is None or after is None else (after - before) / (time.monotonic() - began) / 10


def idle(program, user, gpu):
    """In turns without and with adrenotop, which draws only into our own terminal"""
    print("Minimise all windows and do not touch anything. Starts in 20 s, takes a minute and a half, prints nothing until then.", flush=True)
    time.sleep(20)
    without, beside = [], []
    for _ in range(3):
        without.append(asleep(gpu, 15))
        live = Live(program, user)
        live.shown(2)
        beside.append(asleep(gpu, 15, live))
        live.keys(b"q", 0.5)
        live.end()
    if None in without + beside:
        return say("GPU goes idle beside it", "SKIP", "the kernel does not count the GPU's sleep")
    detail = f"asleep without it {[round(share) for share in without]}, with it {[round(share) for share in beside]} % of the time"
    if mean(without) < 20:
        say("GPU goes idle beside it", "SKIP", detail + "; too busy to tell: once more with the screen locked and dark")
    else:
        judge("GPU goes idle beside it", mean(beside) >= mean(without) - 25, detail)


def video_nodes():
    """The video unit's decoder and encoder: number and device directory"""
    found = {}
    for path in sorted(glob.glob("/sys/class/video4linux/video*")):
        kind = {"qcom-iris-decoder": "decode", "qcom-iris-encoder": "encode"}.get(read(f"{path}/name"))
        if kind:
            found[kind] = (os.path.basename(path), os.path.realpath(f"{path}/device"))
    return found


def video_line(program, user=None):
    """The words of adrenotop's line for the video unit"""
    more = as_user(user) if user else {}
    env = user_environment(user) if user else dict(os.environ, LC_ALL="C.UTF-8")
    text = subprocess.run([program, "-T"], capture_output=True, text=True, env=env, **more).stdout
    lines = [" ".join(re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", line).split()) for line in text.splitlines()]
    return next((line[line.index("Video o"):].split("\u2502")[0].strip() for line in lines if "Video o" in line), "")


def reads(line):
    """'Video on decode a encode b +1' as (on, {"decode": "a", "encode": "b +1"})"""
    parts = re.split(r"\b(decode|encode|dec|enc)\b", line)
    words = {"dec": "decode", "enc": "encode"}
    return line.startswith("Video on"), {words.get(key, key): value.strip() for key, value in zip(parts[1::2], parts[2::2])}


def video(program, user):
    nodes = video_nodes()
    if set(nodes) != {"decode", "encode"}:
        names = {os.path.basename(path): read(f"{path}/name") for path in glob.glob("/sys/class/video4linux/video*")}
        return say("video: the unit", "SKIP", f"no Iris decoder and encoder here: {names}")
    device = nodes["decode"][1]
    status = lambda: read(f"{device}/power/runtime_status")
    print(f"decoder {nodes['decode'][0]}, encoder {nodes['encode'][0]}, {device}; two and a half minutes, no other video please", flush=True)

    def until_off(limit=15):
        began = time.monotonic()
        while status() != "suspended" and time.monotonic() - began < limit:
            time.sleep(0.05)
        return time.monotonic() - began

    folder = tempfile.mkdtemp(prefix="adrenotop-video-")
    os.chmod(folder, 0o755)
    clip, ffmpeg = f"{folder}/clip.mp4", subprocess.run(["which", "ffmpeg"], capture_output=True, text=True).stdout.strip()
    if not ffmpeg:
        return say("video: the unit", "SKIP", "ffmpeg is missing")
    for name in ("vid-a", "vid-b", "vid-c"):  # a name of its own for each, in the list
        os.symlink(ffmpeg, f"{folder}/{name}")
    # 736 lines: the driver pads to 32, and ffmpeg reads past a smaller picture
    source = ["-f", "lavfi", "-i", "testsrc2=size=1280x736:rate=30"]
    subprocess.run([ffmpeg, "-nostdin", "-y", "-v", "error", *source, "-t", "90", "-c:v", "libx264", "-preset", "ultrafast",
                    "-pix_fmt", "yuv420p", clip], check=True)
    decode = ["-c:v", "h264_v4l2m2m", "-i", clip]
    encode = [*source, "-pix_fmt", "nv12", "-c:v", "h264_v4l2m2m", "-num_capture_buffers", "32", "-b:v", "4M"]
    programs, started = {}, []

    def start(name, root=False):
        """vid-b encodes, the others decode. What it says goes into a file, for a reason if it ends early"""
        more = {} if root else as_user(user)
        env = dict(os.environ) if root else user_environment(user)
        with open(f"{folder}/{name}.txt", "w") as said:
            programs[name] = subprocess.Popen([f"{folder}/{name}", "-nostdin", "-v", "error", "-re", *(encode if name == "vid-b" else decode),
                                               "-f", "null", "-"], stdout=subprocess.DEVNULL, stderr=said, env=env, **more)
        started.append(programs[name])
        time.sleep(3)

    def stop(*names):
        for name in names:
            if programs[name].poll() is None:
                programs[name].send_signal(signal.SIGINT)
        for name in names:
            try:
                programs[name].wait(timeout=8)
            except subprocess.TimeoutExpired:
                programs[name].kill()

    def files(name):
        """What the program has open"""
        try:
            return sorted({os.readlink(path) for path in glob.glob(f"/proc/{programs[name].pid}/fd/*")})
        except OSError:
            return []

    def works(name):
        """Still running, with the video unit's device open. adrenotop shows only such a program"""
        node = os.stat(f"/dev/{nodes['encode' if name == 'vid-b' else 'decode'][0]}").st_rdev
        if name not in programs or programs[name].poll() is not None:
            return False
        for path in glob.glob(f"/proc/{programs[name].pid}/fd/*"):
            try:
                if os.stat(path).st_rdev == node:
                    return True
            except OSError:
                pass
        return False

    def beside(names, look, root=False):
        """look() while all of them work, before and after it. A program that ended is started again; three tries.
        Returns (what look() returned, None) or (None, why not)"""
        for _ in range(3):
            for name in names:
                if not works(name):
                    if name in programs:
                        stop(name)
                    start(name, root)
            if all(works(name) for name in names):
                seen = look()
                if all(works(name) for name in names):
                    return seen, None
        why = []
        for name in names:
            if not works(name):
                last = (read(f"{folder}/{name}.txt") or "").splitlines()
                why.append(f"{name} did not keep running: exit code {programs[name].poll()}, {last[-1] if last else 'no message'}")
        return None, "; ".join(why) or "a program ended during each of three tries"

    def compare_line(name, wanted, names=(), of=None):
        seen, why = beside(names, lambda: (video_line(program, of), status()))
        if why:
            return say(f"video: {name}", "SKIP", why)
        line, state = seen
        judge(f"video: {name}", reads(line) == (True, wanted) if wanted else line.startswith("Video off"), f"'{line}', kernel {state}")

    try:
        until_off()
        compare_line("at rest", {})
        active = number(f"{device}/power/runtime_active_time")
        live = Live(program, user)
        live.shown(15)
        live.keys(b"q", 0.5)
        live.end()
        grown = number(f"{device}/power/runtime_active_time") - active
        judge("video: the live view leaves the unit off", grown == 0, f"{grown} ms on in 15 s")

        _, why = beside(["vid-a"], status)
        if why:
            return say("video: decoding", "SKIP", f"{why}; unit {status()}")
        compare_line("a decode", {"decode": "vid-a"}, ["vid-a"])
        compare_line("a decode, seen by the same user", {"decode": "vid-a"}, ["vid-a"], user)
        root = pwd.getpwuid(0)
        for who, label in ((root, "root"), (user, "the user")):
            def cpu():
                live = Live(program, who)
                live.shown(2)
                used, began = live.cpu(), time.monotonic()
                live.shown(10)
                used = 100 * (live.cpu() - used) / (time.monotonic() - began)
                live.keys(b"q", 0.5)
                live.end()
                return used

            used, why = beside(["vid-a"], cpu)
            if why:
                say(f"video: its CPU use during a decode, as {label}", "SKIP", why)
            else:
                judge(f"video: its CPU use during a decode, as {label}", used < 10, f"{used:.1f} % of one core")
        both = ["vid-a", "vid-c"]
        seen, why = beside(both, lambda: (video_line(program), status(), [(name, programs[name].pid, files(name)) for name in both]))
        if why:
            say("video: two decodes", "SKIP", why)
        else:
            line, state, opened = seen
            on, who = reads(line)
            good = on and who.get("decode", "").endswith("+1")
            judge("video: two decodes", good, f"'{line}', kernel {state}" + ("" if good else f"; both had the decoder open: {opened}"))
        stop("vid-c")
        compare_line("a decode and an encode", {"decode": "vid-a", "encode": "vid-b"}, ["vid-a", "vid-b"])
        stop("vid-a")
        compare_line("an encode", {"encode": "vid-b"}, ["vid-b"])
        if "vid-b" in programs:
            stop("vid-b")
        until_off()
        compare_line("after the programs", {})

        times = []
        for watched in (False, True):
            live = None

            def watch():
                nonlocal live
                if live:
                    live.end()
                live = Live(program, user) if watched else None
                if live:
                    live.shown(1)

            _, why = beside(["vid-a"], watch)
            if not why:
                stop("vid-a")
                times.append(until_off())
            if live:
                live.keys(b"q", 0.5)
                live.end()
            if why:
                break
        if why:
            say("video: goes off as fast beside it", "SKIP", why)
        else:
            judge("video: goes off as fast beside it", times[1] <= times[0] + 1, f"{times[0]:.1f} s without, {times[1]:.1f} s with it")

        line, why = beside(["vid-a"], lambda: video_line(program, user), root=True)
        if why:
            say("video: a decode of root, seen by the user", "SKIP", why)
        else:
            judge("video: a decode of root, seen by the user", line.startswith("Video on") and "no program seen" in line, f"'{line}'")
        stop("vid-a")
    finally:
        for one in started:
            if one.poll() is None:
                one.kill()
                one.wait()
        for path in glob.glob(f"{folder}/*"):
            os.unlink(path)
        os.rmdir(folder)


def cost(program, user, gpu):
    without = asleep(gpu, 8)
    live = Live(program, user)
    live.shown(2)
    used, began = live.cpu(), time.monotonic()
    share = asleep(gpu, 8, live)
    used = 100 * (live.cpu() - used) / (time.monotonic() - began)
    live.keys(b"q", 0.5)
    live.end()
    judge("its own CPU use", used < 10, f"{used:.1f} % of one core")
    if without is None or without < 20:
        say("GPU goes idle beside it", "SKIP", f"the GPU slept {without and round(without)} % of the time without it: too busy to tell")
    else:
        judge("GPU goes idle beside it", share >= without - 25, f"asleep {without:.0f} % of the time without, {share:.0f} % with it")


def keys(program, user, load):
    live = Live(program, user, "-d", "5")
    text = live.shown(2.5)
    judge("live view", all(part in text for part in ("adrenotop", "Adreno", "Processes")))
    judge("help", "end the selected process" in live.keys(b"h", 1))
    live.keys(b"h", 0.5)
    # s sorts by memory; S, one back, by load, which puts our load program first
    live.keys(b"s", 0.7)
    live.keys(b"S", 0.7)
    live.keys(b"g", 0.5)
    live.size(8, 30)
    live.shown(1)
    live.size(24, 80)
    judge("very small and back", "Processes" in live.shown(1.2))
    # y only when the question names our own load program
    live.keys(b"\x1bOA", 0.5)
    if load.poll() is None and f"({load.pid})?" in live.keys(b"k", 1):
        live.keys(b"n", 0.7)
        judge("k, then n: nothing ends", load.poll() is None)
        if f"({load.pid})?" in live.keys(b"k", 0.7):
            live.keys(b"y", 1)
            judge("k, then y: the program ends", load.poll() is not None)
    else:
        live.keys(b"n", 0.5)
        say("k on a process", "SKIP", "our own load program was not the selected one; nothing was ended")
    text = live.keys(b"q", 0.7)
    status = live.end()
    judge("q leaves the terminal clean", "\x1b[?1049l" in text and status == 0, f"exit status {status}")
    live = Live(program, user)
    live.shown(1.5)
    text = live.keys(b"\x03", 0.7)
    status = live.end()
    judge("Ctrl+C leaves the terminal clean", "\x1b[?1049l" in text and status is not None, f"exit status {status}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--program", default="/usr/local/bin/adrenotop")
    parser.add_argument("--load", default=LOAD, help="a program that keeps the GPU busy")
    parser.add_argument("--idle", action="store_true", help="only: does the GPU still go idle beside it")
    parser.add_argument("--video", action="store_true", help="only: the line for the video unit")
    parser.add_argument("--out", default="/var/log/glymur")
    options = parser.parse_args()
    if os.geteuid() or not os.environ.get("SUDO_USER"):
        sys.exit("run with sudo from your desktop user")
    user = pwd.getpwnam(os.environ["SUDO_USER"])
    if not os.path.exists(options.program):
        sys.exit(f"no {options.program}: run install-from-usb.sh first")
    devfreq, zone = gpu_devfreq(), energy_zone()
    if not devfreq:
        sys.exit("no Adreno in /sys/class/devfreq: boot an entry with the GPU on")
    gpu = os.path.realpath(f"{devfreq}/device")
    out = f"{options.out}/adrenotop-{time.strftime('%Y%m%dT%H%M%S')}"
    os.makedirs(out)

    def private(text):
        for name in {socket.gethostname(), user.pw_name} - {"root"}:
            text = text.replace(name, "<private>")
        return text

    def keep(name, devices):
        for device in devices:
            for process in device.get("processes", []):
                process["cmdline"] = os.path.basename((process.get("cmdline") or "").split(" ")[0])
        with open(f"{out}/{name}", "w") as file:
            file.write(private(json.dumps(devices, indent=1)) + "\n")

    def finish():
        failed = [name for name, verdict, _ in results if verdict == "FAIL"]
        line = f"RESULT: {'FAIL: ' + '; '.join(failed) if failed else 'PASS'} ({len(results)} checks, {sum(v == 'SKIP' for _, v, _ in results)} skipped)"
        with open(f"{out}/summary.txt", "w") as file:
            version = subprocess.run([options.program, "--version"], capture_output=True, text=True).stdout.splitlines()[0]
            source = read(os.path.join(os.path.dirname(options.program), "../share/doc/adrenotop/SOURCE"), "source unknown")
            file.write(f"{version}, kernel {os.uname().release}\n{source}\n")
            file.writelines(private(f"{verdict:5} {name}: {detail}\n") for name, verdict, detail in results)
            file.write(line + "\n")
        print(f"\n{line}\nlogs: {out}")
        return 1 if failed else 0

    if options.video:
        video(options.program, user)
        return finish()
    if options.idle:
        idle(options.program, user, gpu)
        return finish()
    print("Leave the laptop alone for a minute; a window with a landscape opens in between.\n")
    snapshot = subprocess.run([options.program, "-s", "-d", "10"], capture_output=True, text=True, env=user_environment(user), **as_user(user))
    try:
        devices = json.loads(snapshot.stdout)["devices"]
    except (ValueError, KeyError):
        devices = []
    judge("one GPU, with its name, as a normal user", len(devices) == 1 and "X2-85" in devices[0].get("device_name", ""),
          f"{[device.get('device_name') for device in devices]} {snapshot.stderr.strip()[:200]}")
    if not devices:
        sys.exit("nothing to compare; stopping")
    open_to_all = bool(zone) and bool(os.stat(f"{zone}/energy_uj").st_mode & 0o004)
    if not user.pw_uid or open_to_all:
        say("no power without root", "SKIP", "everyone may read the counter here")
    else:
        judge("no power without root, and not 0", "power_draw" not in devices[0], str(devices[0].get("power_draw", "absent")))
    keep("snapshot-user.json", devices)

    cost(options.program, user, gpu)
    devices, kernel = records(options.program, 6, devfreq, zone)
    rest = compare("at rest", devices, kernel)
    keep("rest.json", devices)

    load = subprocess.Popen(shlex.split(options.load), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=user_environment(user), **as_user(user))
    try:
        time.sleep(4)
        if load.poll() is not None:
            say("under load", "SKIP", f"{options.load.split()[0]} did not run (exit code {load.returncode})")
        else:
            devices, kernel = records(options.program, 6, devfreq, zone)
            busy = compare("under load", devices, kernel)
            keep("load.json", devices)
            judge("load rises", None not in (rest[0], busy[0]) and busy[0] > rest[0] + 20, f"{rest[0]} to {busy[0]} %")
            judge("power rises", None not in (rest[1], busy[1]) and busy[1] > rest[1], f"{rest[1]} to {busy[1]} mW")
            names = [process["cmdline"] for process in devices[-1].get("processes", []) if process["pid"] == load.pid] if devices else []
            judge("the program is in the list", bool(names), str(names))
            table = subprocess.run([options.program, "-T"], capture_output=True, text=True, env=dict(os.environ, LC_ALL="C.UTF-8"))
            judge("table (-T)", table.returncode == 0 and "Adreno" in table.stdout)
            table = subprocess.run([options.program, "-T", "-P"], capture_output=True, text=True, env=dict(os.environ, LC_ALL="C.UTF-8"))
            with open(f"{out}/table.txt", "w") as file:
                file.write(private(table.stdout))
        keys(options.program, user, load)
    finally:
        if load.poll() is None:
            load.terminate()

    return finish()


if __name__ == "__main__":
    sys.exit(main())
