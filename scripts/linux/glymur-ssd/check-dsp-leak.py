#!/usr/bin/env python3
"""Does the audio DSP lose message buffers when a stream is opened, prepared and
closed without a start, as PipeWire does when it looks at the card?

    sudo python3 check-dsp-leak.py [ROUNDS]        default 40

The DSP has 100 buffers. Up to -38 each such round on a microphone keeps one per
period for good: about 13 rounds make the DSP deaf until a restart. Sound programs
must be stopped (test-39.sh does it). Then the same with a little silence written to
the headphone stream. The speakers are not used. notes/docs/kernel-39-2026-12-27.md
"""
import ctypes
import subprocess
import sys
import time

A = ctypes.CDLL("libasound.so.2")
A.snd_strerror.restype = ctypes.c_char_p
A.snd_pcm_writei.restype = ctypes.c_long
PLAYBACK, CAPTURE, S16_LE, RW = 0, 1, 2, 3


def card():
    for line in open("/proc/asound/cards"):
        if "OmniBook" in line:
            return line.split()[0]
    sys.exit("no sound card")


def once(dev, direction, start):
    pcm = ctypes.c_void_p()
    r = A.snd_pcm_open(ctypes.byref(pcm), dev.encode(), direction, 0)
    if r < 0:
        return f"open: {A.snd_strerror(r).decode()}"
    try:
        # Sets the parameters and prepares the stream; 8 periods or so
        r = A.snd_pcm_set_params(pcm, S16_LE, RW, 2, 48000, 1, 200000)
        if r < 0:
            return f"prepare: {A.snd_strerror(r).decode()}"
        if direction == PLAYBACK:
            # Less than the start threshold, so it does not start
            r = A.snd_pcm_writei(pcm, bytes(4 * 4800), ctypes.c_ulong(4800))
            if r < 0:
                return f"write: {A.snd_strerror(r).decode()}"
        if start:
            r = A.snd_pcm_start(pcm)
            if r < 0:
                return f"start: {A.snd_strerror(r).decode()}"
            time.sleep(0.2)
            A.snd_pcm_drop(pcm)
    finally:
        A.snd_pcm_close(pcm)
    return None


def main():
    rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    c, t0, bad = card(), time.time(), []
    for name, dev, direction in (("microphone", f"plughw:{c},1", CAPTURE), ("headphones", f"plughw:{c},4", PLAYBACK)):
        for n in range(1, rounds + 1):
            t = time.time()
            e = once(dev, direction, False)
            if e or time.time() - t > 3:
                bad.append(f"{name}: round {n}: {e or 'took %.0f s' % (time.time() - t)}")
                break
        else:
            e = once(dev, direction, True)
            print(f"{name}: {rounds} rounds without a start, then a real one: {e or 'works'}")
            if e:
                bad.append(f"{name}: real stream after them: {e}")
        if bad:
            break
    log = subprocess.run(["journalctl", "-k", "-o", "cat", "--no-pager", "--since", f"@{int(t0)}"],
                         capture_output=True, text=True).stdout
    dead = log.count("CMD timeout")
    flush = [s for s in log.splitlines() if "1001005" in s]
    for s in flush[:3]:
        print("flush:", s)
    if dead:
        bad.append(f"{dead} commands without an answer: restart the laptop")
    print("RESULT: " + ("FAIL: " + "; ".join(bad) if bad else "PASS"))


main()
