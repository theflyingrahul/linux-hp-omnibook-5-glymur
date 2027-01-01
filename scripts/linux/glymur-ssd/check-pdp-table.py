#!/usr/bin/env python3
"""The CPU speed table that HP's firmware leaves in memory, as Windows reads it.

    sudo python3 check-pdp-table.py          read and print it, nothing else
    sudo python3 check-pdp-table.py --try    also ask for three speeds per cluster
                                             the way Windows does, measure, put back
    sudo python3 check-pdp-table.py --votes  what counts if the cores of a cluster ask
                                             for different speeds, and which field limits
    sudo python3 check-pdp-table.py --load   all cores busy, one level after the other up to
                                             the highest: speed, heat, battery; stops at 90 C or 65 W
    sudo python3 check-pdp-table.py --set 2000,2000   MHz for the two clusters, left so
    sudo python3 check-pdp-table.py --speed           only measure

Everything but the plain call and --speed writes only to the registers that the
table names, only values from the table, and refuses if anything in it looks odd. notes/docs/windows-answers-2026-12-27.md
"""
import ctypes
import glob
import mmap
import os
import subprocess
import sys
import time

TABLE, SIZE = 0x81E00000, 0x10000
CORES, CLUSTERS, PER_CLUSTER = 18, 3, 6
SUB, SUB_SIZE = 0x30, 0x3E
DOM, DOM_SIZE, LEVELS = 0x48C, 0xD8, 24
# Where the CPU clusters' controllers live on Glymur and Mahua
WINDOWS = ((0x17000000, 0x18000000), (0x18800000, 0x1C000000))


class Phys:
    """Aligned 32-bit access: memory of this kind faults on anything else."""

    def __init__(self, addr, size, write=False):
        page = addr & ~0xFFF
        fd = os.open("/dev/mem", (os.O_RDWR if write else os.O_RDONLY) | os.O_SYNC)
        length = (addr - page + size + 0xFFF) & ~0xFFF
        prot = mmap.PROT_READ | (mmap.PROT_WRITE if write else 0)
        self.libc = ctypes.CDLL(None, use_errno=True)
        self.libc.mmap.restype = ctypes.c_void_p
        self.libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
        p = self.libc.mmap(None, length, prot, mmap.MAP_SHARED, fd, page)
        err = ctypes.get_errno()
        os.close(fd)
        if p in (None, ctypes.c_void_p(-1).value):
            raise OSError(err, f"cannot map {addr:#x}: {os.strerror(err)}")
        self.base = p + addr - page

    def read(self, off=0):
        return ctypes.c_uint32.from_address(self.base + off).value

    def write(self, val, off=0):
        ctypes.c_uint32.from_address(self.base + off).value = val


def le(b, off, n=4):
    return int.from_bytes(b[off:off + n], "little")


def shift(mask):
    return (mask & -mask).bit_length() - 1 if mask else 0


def good_mask(mask):
    m = mask >> shift(mask)
    return mask and m & (m + 1) == 0


def allowed(addr):
    return addr % 4 == 0 and any(a <= addr < b for a, b in WINDOWS)


def hexdump(b, at, start=0):
    for i in range(0, len(b), 16):
        if any(b[i:i + 16]):
            print(f"  {at + start + i:08x}  " + " ".join(f"{le(b, i + j):08x}" for j in range(0, 16, 4)))


def speed(cpu, busy=False):
    """MHz while the core works; busy: something else keeps it busy already."""
    work = ["sleep", "0.5"] if busy else ["taskset", "-c", str(cpu), "timeout", "0.5", "sh", "-c", "while :; do :; done"]
    err = subprocess.run(["perf", "stat", "-x,", "-C", str(cpu), "-e", "cycles", "--"] + work, capture_output=True, text=True).stderr
    for line in err.splitlines():
        if "cycles" in line and line.split(",")[0].isdigit():
            return round(int(line.split(",")[0]) / 5e5)
    return None


def checked(d, doms, regs):
    """The cores and registers of a cluster, or why the table is not to be trusted."""
    n, freq, perf, masks = doms[d]
    cores = [d * PER_CLUSTER + i for i in range(PER_CLUSTER)]
    if not 2 <= n <= LEVELS:
        return None, "number of levels"
    if not all(good_mask(m) for m in masks) or masks[0] & masks[1] or masks[0] & masks[2] or masks[1] & masks[2]:
        return None, "masks"
    if any(p > masks[i] >> shift(masks[i]) for p in perf for i in range(3)):
        return None, "a level does not fit its mask"
    if any(c not in regs or not allowed(regs[c]) for c in cores) or len({regs[c] for c in cores}) != PER_CLUSTER:
        return None, "register addresses"
    return {c: Phys(regs[c], 4, write=True) for c in cores}, None


def value(perf, masks, wanted, low, high):
    return sum(perf[i] << shift(m) & m for i, m in zip((wanted, low, high), masks))


def nearest(freq, mhz):
    return min(range(len(freq)), key=lambda i: abs(freq[i] - mhz))


def burn(cpus):
    return [subprocess.Popen(["taskset", "-c", str(c), "sh", "-c", "while :; do :; done"]) for c in cpus]


def stop(procs):
    for p in procs:
        p.kill()
        p.wait()


def hottest():
    t = []
    for z in glob.glob("/sys/class/thermal/thermal_zone*"):
        try:
            if "cpu" in open(z + "/type").read():
                t.append(int(open(z + "/temp").read()) / 1000)
        except (OSError, ValueError):
            pass
    return max(t, default=None)


def votes(d, dom, reg):
    n, freq, perf, masks = dom
    cores = sorted(reg)
    a, b = cores[0], cores[-1]
    order = sorted(range(n), key=lambda i: freq[i])
    lo, mid, top = order[0], order[n // 2], order[-1]
    print(f"cluster {d}: low {freq[lo]}, middle {freq[mid]}, high {freq[top]}; the fields are taken as wanted, lowest, highest")

    def ask(rest, first, text):
        for c in cores:
            reg[c].write(value(perf, masks, *(first if c == a else rest)))
        time.sleep(0.3)
        alone = speed(b)
        p = burn([a])
        time.sleep(0.2)
        both = speed(b)
        stop(p)
        print(f"  {text}: cpu{a} {speed(a)}, cpu{b} {alone}, cpu{b} with cpu{a} busy {both} MHz")

    ask((lo,) * 3, (mid,) * 3, "all low, one core middle  ")
    ask((mid,) * 3, (lo,) * 3, "all middle, one core low  ")
    ask((lo, mid, top), (lo, mid, top), "wanted low, lowest middle ")
    ask((top, lo, mid), (top, lo, mid), "wanted high, highest middle")
    ask((mid, lo, top), (mid, lo, top), "wanted middle, free range ")


def load(doms, regs):
    """All cores busy, from the middle level up. Whether the firmware limits itself."""
    if (hottest() or 0) <= 0:
        print("not run: no CPU temperature")
        return 1
    order = [sorted(range(doms[d][0]), key=lambda i: doms[d][1][i]) for d in (0, 1)]
    steps = max(len(o) for o in order) // 2 + 1
    procs = burn(range(2 * PER_CLUSTER))
    try:
        for k in range(steps - 1, -1, -1):
            asked = []
            for d in (0, 1):
                n, freq, perf, masks = doms[d]
                i = order[d][max(0, n - 1 - k)]
                asked.append(freq[i])
                for r in regs[d].values():
                    r.write(value(perf, masks, i, i, i))
            for _ in range(2):
                time.sleep(1)
                s0, s1, t = speed(0, busy=True), speed(PER_CLUSTER, busy=True), hottest()
                try:
                    w = -int(open("/sys/class/power_supply/qcom-battmgr-bat/power_now").read()) / 1e6
                except (OSError, ValueError):
                    w = 0
                print(f"  asked {asked[0]}/{asked[1]}: {s0}/{s1} MHz, {t:.0f} C, battery {w:.1f} W")
                if t >= 90 or w >= 65:
                    print("  stopped: 90 C or 65 W")
                    return 0
    finally:
        stop(procs)
    return 0


def main():
    if os.geteuid():
        sys.exit("run with sudo")
    if b"omnibook-5-16-bf1xxx" not in open("/proc/device-tree/compatible", "rb").read():
        sys.exit("only for the HP OmniBook 5 16")
    out = time.strftime("/var/log/glymur/pdp-table-%Y%m%dT%H%M%S.txt")
    os.makedirs("/var/log/glymur", exist_ok=True)
    tee = subprocess.Popen(["tee", out], stdin=subprocess.PIPE)
    os.dup2(tee.stdin.fileno(), 1)
    os.dup2(1, 2)
    tee.stdin.close()
    sys.stdout.reconfigure(line_buffering=True)
    print(os.uname().release)

    mem = Phys(TABLE, SIZE)
    raw = b"".join(mem.read(i).to_bytes(4, "little") for i in range(0, SIZE, 4))
    print(f"== {SIZE // 1024} KB at {TABLE:#x}, lines of zeros left out")
    hexdump(raw, TABLE)

    print(f"== signature {raw[:4]!r}, length {le(raw, 4)}")
    regs = {}
    for c in range(CORES):
        s = raw[SUB + c * SUB_SIZE:SUB + (c + 1) * SUB_SIZE]
        base, length, bell = le(s, 8), le(s, 16, 8), le(s, 0x1C, 8)
        text = f"core {c}: type {s[0]} length {s[1]}, shared memory {base:#x} + {length:#x}, doorbell {bell:#x}"
        off = base - TABLE
        if base % 4 == 0 and 0 <= off <= SIZE - 0x20:
            regs[c] = le(raw, off + 0x1C)
            text += f", speed register {regs[c]:#x}"
        print(text)

    doms = []
    for d in range(CLUSTERS):
        b = raw[DOM + d * DOM_SIZE:DOM + (d + 1) * DOM_SIZE]
        n = le(b, 0)
        k = min(n, LEVELS)
        freq = [le(b, 4 + 4 * i) for i in range(k)]
        perf = [le(b, 0x64 + 4 * i) for i in range(k)]
        masks = [le(b, 0xC8 + 4 * i) for i in range(3)]
        doms.append((n, freq, perf, masks))
        print(f"cluster {d}: {n} levels, masks " + " ".join(f"{m:#x}" for m in masks) + f", register {le(b, 0xD4):#x}")
        print("  speed:level " + " ".join(f"{f}:{p}" for f, p in zip(freq, perf)))

    mode = next((a for a in sys.argv[1:] if a.startswith("--")), None)
    if mode == "--speed":
        print(f"measured: cluster 0 {speed(0)}, cluster 1 {speed(PER_CLUSTER)} MHz")
        return 0
    if mode is None:
        return 0
    if mode not in ("--try", "--votes", "--load", "--set"):
        sys.exit(__doc__)

    print("== asking for speeds as Windows does")
    use, before = {}, {}
    for d in range(2):
        use[d], why = checked(d, doms, regs)
        before[d] = speed(d * PER_CLUSTER)
        if why or not before[d]:
            print(f"nothing tried, cluster {d}: " + (f"odd table: {why}" if why else "its speed cannot be measured"))
            return 1
        print(f"cluster {d} runs at {before[d]} MHz")

    def everywhere(d, i):
        _, _, perf, masks = doms[d]
        for r in use[d].values():
            r.write(value(perf, masks, i, i, i))

    if mode == "--set":
        try:
            want = [int(x) for x in sys.argv[sys.argv.index("--set") + 1].split(",")]
            assert len(want) == 2
        except (IndexError, ValueError, AssertionError):
            sys.exit("--set needs two speeds in MHz, as in --set 2000,2000")
        for d in range(2):
            i = nearest(doms[d][1], want[d])
            everywhere(d, i)
            time.sleep(0.3)
            print(f"cluster {d}: asked {doms[d][1][i]}, runs at {speed(d * PER_CLUSTER)} MHz; left so")
        return 0

    failed = 0
    try:
        if mode == "--load":
            failed = load(doms, use)
        else:
            for d in range(2):
                if mode == "--votes":
                    votes(d, doms[d], use[d])
                    continue
                n, freq, perf, masks = doms[d]
                order = sorted(range(n), key=lambda i: freq[i])
                a, b = min(use[d]), max(use[d])
                for i in (order[0], order[n // 2], order[-1]):
                    # The wanted, lowest and highest level alike, as at Windows' start
                    everywhere(d, i)
                    time.sleep(0.3)
                    print(f"  asked {freq[i]}, reads {use[d][a].read():#x}: cpu{a} {speed(a)} MHz, cpu{b} {speed(b)} MHz")
    finally:
        # The registers do not read back what is in force (always 0xf), so
        # go back to the level nearest to the speed measured before.
        for d in range(2):
            everywhere(d, nearest(doms[d][1], before[d]))
        time.sleep(0.3)
        for d in range(2):
            print(f"put back; cluster {d} runs at {speed(d * PER_CLUSTER)} MHz")
    print(f"log: {out}")
    return failed


sys.exit(main())
