#!/usr/bin/env python3
"""Which side does the headset's left channel come out on, and what decides it?

    sudo python3 check-headset-sides.py

Hold the LEFT earpiece on the laptop's own microphone, not on your ear. The left
channel plays one tone, the right channel another, and the microphone tells which
one arrives. First eight new streams, as in normal use; then one stream whose port
or whose two halves are restarted in different ways, twelve times each.

It writes a few audio registers while the stream runs. The kernel sets its own
values again when the stream ends. Log: /var/log/glymur/headset-sides-*.txt
"""
import cmath
import math
import mmap
import os
import struct
import subprocess
import sys
import threading
import time

RATE = 48000
LEFT, RIGHT = 1000, 1600                    # Hz, whole cycles in every window
WINDOW = RATE // 20                         # 50 ms
TX, RX, MACRO = 0x07630000, 0x06A80000, None    # MACRO: from the device tree
ON = 3 << 24                                # both channels of the port


def level(samples, freq):
    """Amplitude of one frequency (Goertzel)."""
    c = 2 * math.cos(2 * math.pi * freq / RATE)
    a = b = 0.0
    for s in samples:
        a, b = s + c * a - b, a
    w = cmath.exp(-2j * math.pi * freq / RATE)
    return 2 * abs(a - b * w) / len(samples)


def side(samples):
    """L, R, ? (both or unclear) or - (silent) for a stretch of the microphone."""
    votes = []
    for i in range(0, len(samples) - WINDOW + 1, WINDOW):
        part = samples[i:i + WINDOW]
        left, right = level(part, LEFT), level(part, RIGHT)
        if max(left, right) < 12:
            votes.append('-')
        elif left > 2.5 * right:
            votes.append('L')
        elif right > 2.5 * left:
            votes.append('R')
        else:
            votes.append('?')
    if not votes:
        return '-'
    best = max(set(votes), key=votes.count)
    return best if votes.count(best) * 3 >= len(votes) * 2 else '?'


def tones(seconds, amplitude=2500):
    n = int(RATE * seconds)
    fade = RATE // 100
    return b''.join(struct.pack('<hh', *(int(amplitude * min(1, i / fade) * math.sin(2 * math.pi * f * i / RATE))
                                         for f in (LEFT, RIGHT))) for i in range(n))


def verdict(name, result):
    good = [r for r in result if r in 'LR']
    if len(good) < len(result) * 3 // 4:
        return 'cannot tell'
    if len(set(good)) == 1:
        return 'ALWAYS ' + {'L': 'LEFT (right)', 'R': 'RIGHT (swapped)'}[good[0]]
    if all(a != b for a, b in zip(good, good[1:])):
        return 'alternates'
    return 'random'


class Mic:
    """The built-in microphone, recording all the time."""

    def __init__(self, card):
        self.data = bytearray()
        self.lock = threading.Lock()
        self.p = subprocess.Popen(['arecord', '-q', '-D', f'hw:{card},1', '-f', 'S16_LE', '-r', str(RATE), '-c', '2',
                                   '-t', 'raw', '--buffer-time=100000', '--period-time=20000'], stdout=subprocess.PIPE)
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        while True:
            chunk = self.p.stdout.read(960)
            if not chunk:
                return
            with self.lock:
                self.data += chunk

    def hear(self, seconds):
        """Mono samples of the next so many seconds."""
        need = int(RATE * seconds) * 4
        with self.lock:
            start = len(self.data)
        end = time.time() + seconds + 2
        while len(self.data) < start + need and time.time() < end:
            time.sleep(.01)
        with self.lock:
            raw = bytes(self.data[start:start + need])
            del self.data[:start]
        pairs = struct.iter_unpack('<hh', raw[:len(raw) // 4 * 4])
        return [(a + b) / 2 for a, b in pairs]

    def close(self):
        self.p.terminate()
        self.p.wait()


class Player:
    def __init__(self, card, loop):
        self.p = subprocess.Popen(['aplay', '-q', '-D', f'hw:{card},4', '-f', 'S16_LE', '-r', str(RATE), '-c', '2', '-t', 'raw',
                                   '--buffer-time=200000'], stdin=subprocess.PIPE)
        self.loop = loop
        threading.Thread(target=self.feed, daemon=True).start()

    def feed(self):
        try:
            while True:
                self.p.stdin.write(self.loop)
        except (BrokenPipeError, ValueError, OSError):
            pass

    def close(self):
        self.p.terminate()
        self.p.wait()


class Regs:
    """Registers of blocks that are awake while the stream runs."""

    def __init__(self):
        self.fd = os.open('/dev/mem', os.O_RDWR | os.O_SYNC)
        self.pages = {}

    def word(self, addr):
        page = addr & ~0xfff
        if page not in self.pages:
            self.pages[page] = memoryview(mmap.mmap(self.fd, 0x1000, offset=page)).cast('I')
        return self.pages[page], (addr & 0xfff) // 4

    def get(self, addr):
        m, i = self.word(addr)
        return m[i]

    def set(self, addr, value):
        m, i = self.word(addr)
        m[i] = value


def experiments(r, port, value):
    """Name, what to do before, one restart, what to do after."""
    half = [MACRO + 0x400, MACRO + 0x4c0]   # the left and the right half: path control, bit 5 is the clock
    off = value & ~ON

    def restart(pause=.1, first=None):
        r.set(port, off)
        time.sleep(pause)
        if first:
            r.set(port, off | first)
            time.sleep(.005)
        r.set(port, value)

    def one_by_one():
        r.set(port, off | 1 << 24)
        time.sleep(.005)
        restart()

    def halves(order, port_last=False, port_too=False):
        old = [r.get(h) for h in half]
        if port_too:
            r.set(port, off)
        for h, v in zip(half, old):
            r.set(h, v & ~0x20)
        time.sleep(.05)
        if port_too and not port_last:
            r.set(port, value)
            time.sleep(.005)
        for n in order:
            r.set(half[n], old[n] | 0x20)
        if port_last:
            time.sleep(.005)
            r.set(port, value)

    def change(addrs, clear=0, put=None):
        old = [(a, r.get(a)) for a in addrs]
        for a, v in old:
            r.set(a, v & ~clear if put is None else put)
        return lambda: [r.set(a, v) for a, v in old]

    return [
        ('port off and on', None, restart),
        ('port off for a second', None, lambda: restart(1.0)),
        ('port on, left channel first', None, lambda: restart(first=1 << 24)),
        ('port on, right channel first', None, lambda: restart(first=2 << 24)),
        ('port off, right channel first', None, one_by_one),
        ('halves off and on, left first', None, lambda: halves((0, 1))),
        ('halves off and on, right first', None, lambda: halves((1, 0))),
        ('port on, then the halves', None, lambda: halves((0, 1), port_too=True)),
        ('halves on, then the port', None, lambda: halves((0, 1), port_last=True, port_too=True)),
        ('port, without bit 9 (as HP)', lambda: change((TX + 0x10, RX + 0x10), clear=0x200), restart),
        ('port, no sync period on RX (as HP)', lambda: change((RX + 0x101c, RX + 0x105c), clear=0xff0000), restart),
        ('port, its PCM gate open', lambda: change((RX + 0x1254,), put=3), restart),
    ]


def main():
    global MACRO
    if os.geteuid() != 0:
        sys.exit('run with sudo')
    card = next((line.split()[0] for line in open('/proc/asound/cards') if 'OmniBook' in line), None)
    macro = [d for d in os.listdir('/sys/bus/platform/drivers/rx_macro') if d.endswith('.codec')] \
        if os.path.isdir('/sys/bus/platform/drivers/rx_macro') else []
    if card is None or not macro:
        sys.exit('no HP sound card, or its playback block has no driver')
    MACRO = int(macro[0].split('.')[0], 16)
    power = ['/sys/bus/platform/devices/7630000.soundwire/power/', '/sys/bus/platform/devices/6a80000.soundwire/power/',
             f'/sys/bus/platform/devices/{macro[0]}/power/']
    os.makedirs('/var/log/glymur', exist_ok=True)
    log = open(time.strftime('/var/log/glymur/headset-sides-%Y%m%dT%H%M%S.txt'), 'w')

    def say(text):
        print(text, flush=True)
        log.write(text + '\n')
        log.flush()

    for name, value in (('MultiMedia2 Mixer VA_CODEC_DMA_TX_0', '1'), ('VA DEC0 MUX', 'VA_DMIC'), ('VA DMIC MUX0', 'DMIC0'),
                        ('VA_AIF1_CAP Mixer DEC0', '1'), ('VA DEC1 MUX', 'VA_DMIC'), ('VA DMIC MUX1', 'DMIC1'),
                        ('VA_AIF1_CAP Mixer DEC1', '1'), ('FU 6 Channel Volume', '27648,27648'), ('FU 6 Channel Switch', '1,1')):
        subprocess.run(['amixer', '-q', '-D', f'hw:{card}', 'cset', f'name={name}', value], stderr=subprocess.DEVNULL)

    input('Headset in and OFF your ears, all sound programs closed. Enter. ')
    say(f'{os.uname().release}')
    loop = tones(1.0)
    steady = loop[RATE // 100 * 4 * 2:] + loop[RATE // 100 * 4 * 2:]    # without the fade, whole cycles
    mic = Mic(card)
    play = Player(card, steady)
    try:
        print('Hold the LEFT earpiece on the laptop\'s microphone and move it until the line below stays at L or R.')
        good = 0
        for _ in range(120):
            s = side(mic.hear(.25))
            good = good + 1 if s in 'LR' else 0
            print(f'\r  {s}  {"#" * good:<12}', end='', flush=True)
            if good >= 12:
                break
        print()
        if good < 12:
            say('RESULT: not done: the microphone does not hear the earpiece')
            return
        print('Found. Keep it there for about two minutes, in a quiet room.')
        play.close()

        result = ''
        for _ in range(8):
            play = Player(card, steady)
            time.sleep(.6)
            result += side(mic.hear(.25))
            play.close()
            time.sleep(.3)
        say(f'{"new stream each time":36} {result:14} {verdict("", result)}')
        normal = verdict('', result)

        play = Player(card, steady)
        time.sleep(.6)
        if any(open(p + 'runtime_status').read().strip() != 'active' for p in power):
            say('RESULT: the rest not done: a block is asleep while it plays')
            return
        r = Regs()
        port = next((RX + a for a in (0x1224, 0x1264) if r.get(RX + a) & ON), None)
        if port is None:
            say('RESULT: the rest not done: the playback port is not on')
            return
        value = r.get(port)
        say(f'port {port:#x} is {value:#x}, halves {r.get(MACRO + 0x400):#x} {r.get(MACRO + 0x4c0):#x}')
        steady_ways = []
        for name, before, once in experiments(r, port, value):
            undo = before() if before else None
            result = ''
            for _ in range(12):
                once()
                time.sleep(.2)          # the recording lags behind
                result += side(mic.hear(.1))
            if undo:
                undo()
            r.set(port, value)
            time.sleep(.1)
            v = verdict(name, result)
            say(f'{name:36} {result:14} {v}')
            if v.startswith('ALWAYS'):
                steady_ways.append(name)
        if normal.startswith('ALWAYS LEFT'):
            say('RESULT: PASS: always left')
        elif steady_ways:
            say(f'RESULT: {normal}; steady with: {"; ".join(steady_ways)}')
        else:
            say(f'RESULT: FAIL: {normal}; nothing tried makes it steady')
    finally:
        play.close()
        mic.close()
        print('Log: ' + log.name)


if __name__ == '__main__':
    main()
