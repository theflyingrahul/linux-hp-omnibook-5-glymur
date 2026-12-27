#!/usr/bin/env python3
"""The CPU speed table that HP's firmware leaves in memory, as Windows reads it.

    sudo python3 check-pdp-table.py          read and print it, nothing else
    sudo python3 check-pdp-table.py --try    also ask for three speeds per cluster
                                             the way Windows does, measure, put back

--try writes only to the registers that the table names, only values from the
table, and refuses if anything in it looks odd. docs/windows-answers-2026-12-27.md
"""
import ctypes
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


def speed(cpu):
    err = subprocess.run(["perf", "stat", "-x,", "-C", str(cpu), "-e", "cycles", "--", "taskset", "-c", str(cpu),
                          "timeout", "0.5", "sh", "-c", "while :; do :; done"], capture_output=True, text=True).stderr
    for line in err.splitlines():
        if "cycles" in line and line.split(",")[0].isdigit():
            return round(int(line.split(",")[0]) / 5e5)
    return None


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

    if "--try" not in sys.argv:
        return 0

    print("== asking for speeds as Windows does")
    failed = 0
    for d in range(2):
        n, freq, perf, masks = doms[d]
        cores = [d * PER_CLUSTER + i for i in range(PER_CLUSTER)]
        why = None
        if not 2 <= n <= LEVELS:
            why = "number of levels"
        elif not all(good_mask(m) for m in masks) or masks[0] & masks[1] or masks[0] & masks[2] or masks[1] & masks[2]:
            why = "masks"
        elif any(p > masks[i] >> shift(masks[i]) for p in perf for i in range(3)):
            why = "a level does not fit its mask"
        elif any(c not in regs or not allowed(regs[c]) for c in cores) or len({regs[c] for c in cores}) != PER_CLUSTER:
            why = "register addresses"
        if why:
            print(f"cluster {d}: not tried, odd table: {why}")
            failed = 1
            continue
        reg = {c: Phys(regs[c], 4, write=True) for c in cores}
        before = speed(cores[0])
        print(f"cluster {d}: registers read " + " ".join(f"{reg[c].read():#x}" for c in cores) + f"; cpu{cores[0]} runs at {before} MHz")
        if not before:
            print("  not tried: the speed cannot be measured, so it could not be put back")
            failed = 1
            continue
        order = sorted(range(n), key=lambda i: freq[i])
        try:
            for i in (order[0], order[n // 2], order[-1]):
                # The wanted, lowest and highest level alike, as at Windows' start
                val = sum(perf[i] << shift(m) & m for m in masks)
                for c in cores:
                    reg[c].write(val)
                time.sleep(0.3)
                print(f"  asked {freq[i]}, wrote {val:#x}, reads {reg[cores[0]].read():#x}: cpu{cores[0]} {speed(cores[0])} MHz, cpu{cores[-1]} {speed(cores[-1])} MHz")
        finally:
            # The registers do not read back what is in force (always 0xf), so
            # go back to the level nearest to the speed measured before.
            i = min(range(n), key=lambda i: abs(freq[i] - before))
            for c in cores:
                reg[c].write(sum(perf[i] << shift(m) & m for m in masks))
        print(f"  put back; cpu{cores[0]} runs at {speed(cores[0])} MHz")
    print(f"log: {out}")
    return failed


sys.exit(main())
