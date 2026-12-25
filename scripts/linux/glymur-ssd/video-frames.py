#!/usr/bin/env python3
"""Helper of check-video.sh --late-core.

pack CODEC IN OUT      split a raw H.264/HEVC stream or a VP9 IVF file into
                       frames with the header v4l2-ctl --stream-from-hdr reads
compare SW HW W H      compare NV12 frames; HW frames may be padded in height
"""
import struct
import subprocess
import sys


def pack(codec, src, dst):
    data = open(src, "rb").read()
    frames = []
    if codec == "vp9":
        pos = struct.unpack_from("<H", data, 6)[0]
        while pos + 12 <= len(data):
            size = struct.unpack_from("<I", data, pos)[0]
            frames.append(data[pos + 12:pos + 12 + size])
            pos += 12 + size
    else:
        out = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "packet=size", "-of", "csv=p=0", src],
            check=True, capture_output=True, text=True).stdout
        sizes = [int(line.strip(",")) for line in out.split()]
        if sum(sizes) != len(data):
            sys.exit(f"packets do not cover the file: {sum(sizes)} of {len(data)} bytes")
        pos = 0
        for size in sizes:
            frames.append(data[pos:pos + size])
            pos += size
    with open(dst, "wb") as f:
        for frame in frames:
            f.write(struct.pack(">II", 0x72646856, len(frame)) + frame)


def compare(sw_path, hw_path, width, height):
    size = width * height * 3 // 2
    sw = open(sw_path, "rb").read()
    hw = open(hw_path, "rb").read()
    n = len(sw) // size
    best = (len(hw) // size, 0)
    for rows in dict.fromkeys((height, (height + 15) & ~15, (height + 31) & ~31)):
        full = width * rows * 3 // 2
        if len(hw) % full:
            continue
        got = len(hw) // full
        same = 0
        for i in range(min(n, got)):
            frame = hw[i * full:(i + 1) * full]
            luma = width * rows
            frame = frame[:width * height] + frame[luma:luma + width * height // 2]
            same += frame == sw[i * size:(i + 1) * size]
        if same > best[1] or best == (0, 0):
            best = (got, same)
    print(n, *best)


if sys.argv[1] == "pack":
    pack(*sys.argv[2:5])
else:
    compare(sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]))
