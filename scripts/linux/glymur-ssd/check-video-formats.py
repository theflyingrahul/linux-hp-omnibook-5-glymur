#!/usr/bin/env python3
"""Decode and encode test of every format the Iris video core offers.

Needs the late core ID (notes/docs/video-late-core-2026-12-25.md) for real results:
qcom_iris.diag_core_id=4, diag_start_core_id=2, and for encoding on -36
diag_enc_arp_size=360448 (notes/docs/video-encoder-works-2026-12-26.md; -37 needs no
option for it). The parameters are not changed here. Runs without root if the user may open the video devices and read the
kernel log. Stops at the first fault or hang.

    check-video-formats.py [--list] [--prepare] [NAME...]
"""
import hashlib
import os
import re
import struct
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

TMP = "/tmp/glymur-video-lab"
TROUBLE = re.compile(r"failed to suspend|error booting up|SMMU may be deadlocked|"
                     r"Unhandled context fault|Internal error|Oops|power on failed")
X264 = ["-c:v", "libx264"]
X265 = ["-c:v", "libx265", "-x265-params", "log-level=error"]
VP9 = ["-c:v", "libvpx-vp9", "-deadline", "realtime", "-cpu-used", "8", "-b:v", "4M"]
AV1 = ["-c:v", "libsvtav1", "-preset", "10"]
# name: codec, encoder, width, height, bits
DEC = {}
for codec, enc, depths in (("h264", X264, (8,)), ("hevc", X265, (8, 10)),
                           ("vp9", VP9, (8, 10)), ("av1", AV1, (8, 10))):
    for bits in depths:
        for w, h in ((1280, 720), (1920, 1080), (3840, 2160)):
            DEC[f"dec-{codec}-{bits}bit-{h}p"] = (codec, enc, w, h, bits)
DEC["dec-h264-8bit-odd"] = ("h264", X264, 1366, 768, 8)
DEC["dec-h264-8bit-small"] = ("h264", X264, 320, 240, 8)
# name: codec, width, height, extra controls
ENC = {
    "enc-h264-720p": ("h264", 1280, 720, ""),
    "enc-hevc-720p": ("hevc", 1280, 720, ""),
    "enc-h264-1080p": ("h264", 1920, 1080, ""),
    "enc-hevc-1080p": ("hevc", 1920, 1080, ""),
    "enc-h264-2160p": ("h264", 3840, 2160, ""),
    "enc-hevc-2160p": ("hevc", 3840, 2160, ""),
    "enc-h264-odd": ("h264", 1366, 768, ""),
    "enc-hevc-odd": ("hevc", 1366, 768, ""),
    "enc-h264-small": ("h264", 320, 240, ""),
    "enc-h264-720p-cbr": ("h264", 1280, 720, "video_bitrate_mode=1,video_bitrate=4000000"),
    "enc-hevc-720p-cbr": ("hevc", 1280, 720, "video_bitrate_mode=1,video_bitrate=4000000"),
    "enc-h264-720p-bframes": ("h264", 1280, 720, "video_b_frames=1"),
    "enc-h264-720p-baseline": ("h264", 1280, 720, "h264_profile=0,h264_entropy_mode=0"),
}
V4L2 = {"h264": "H264", "hevc": "HEVC", "vp9": "VP90", "av1": "AV01"}
FRAMES = 30


def run(cmd, **kw):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **kw)


def ffmpeg(*args):
    r = run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *args], text=True)
    if r.returncode:
        raise RuntimeError(r.stdout.strip()[-300:])


def klog(since):
    out = run(["journalctl", "-k", "-b", "--no-pager", "-o", "short-monotonic"], text=True).stdout
    lines = []
    for line in out.splitlines():
        m = re.match(r"\[\s*([\d.]+)\] \S+ kernel: (.*)", line)
        if m and float(m[1]) >= since and re.search(r"iris|smmu|Oops|Internal error", m[2]):
            lines.append(re.sub(r"^qcom-iris \S+ ", "", m[2]))
    return lines


def pack(codec, src, dst):
    data = open(src, "rb").read()
    frames = []
    if codec in ("vp9", "av1"):
        pos = struct.unpack_from("<H", data, 6)[0]
        while pos + 12 <= len(data):
            size = struct.unpack_from("<I", data, pos)[0]
            frames.append(data[pos + 12:pos + 12 + size])
            pos += 12 + size
    else:
        out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "packet=size",
                              "-of", "csv=p=0", src], capture_output=True, text=True).stdout
        pos = 0
        for size in (int(x.strip(",")) for x in out.split()):
            frames.append(data[pos:pos + size])
            pos += size
        if pos != len(data):
            raise RuntimeError("packets do not cover the file")
    with open(dst, "wb") as f:
        for frame in frames:
            f.write(struct.pack(">II", 0x72646856, len(frame)) + frame)


def compare(want, hw_path, w, h, bits):
    """Frames expected, frames in the hardware file, identical ones, layout."""
    row = w * (2 if bits > 8 else 1)
    n = len(want)
    total = os.path.getsize(hw_path)
    best = (0, 0, "")
    seen = set()
    for stride in (row, (row + 15) & ~15, (row + 127) & ~127, (row + 255) & ~255):
        for rows in (h, (h + 15) & ~15, (h + 31) & ~31):
            for align in (1, 4096):
                full = (stride * rows * 3 // 2 + align - 1) // align * align
                if (stride, rows, full) in seen or not total or total % full:
                    continue
                seen.add((stride, rows, full))
                got, same = total // full, 0
                with open(hw_path, "rb") as f:
                    for i in range(min(n, got)):
                        have = memoryview(f.read(full))
                        md5 = hashlib.md5()
                        if stride == row:
                            md5.update(have[:row * h])
                            md5.update(have[row * rows:row * rows + row * h // 2])
                        else:
                            for y in [*range(h), *range(rows, rows + h // 2)]:
                                md5.update(have[y * stride:y * stride + row])
                        same += md5.hexdigest() == want[i]
                if (same, got) > (best[1], best[0]) and (same or not best[2]):
                    best = (got, same, f"stride {stride}, rows {rows}")
    return n, *best


def device(name):
    out = run(["v4l2-ctl", "--list-devices"], text=True).stdout
    m = re.search(rf"^Iris {name}.*\n\s*(/dev/video\d+)", out, re.M)
    return m[1] if m else None


def stream(dev, args, log):
    start = time.clock_gettime(time.CLOCK_MONOTONIC)
    with open(log, "wb") as f:
        rc = subprocess.call(["timeout", "-k", "5", "30", "v4l2-ctl", "-d", dev, *args,
                              "--stream-mmap", "--stream-out-mmap"], stdout=f, stderr=f)
    took = time.clock_gettime(time.CLOCK_MONOTONIC) - start
    time.sleep(0.3)
    return rc, took, klog(start)


def source(w, h):
    return ["-f", "lavfi", "-i", f"testsrc2=size={w}x{h}:rate=30", "-frames:v", str(FRAMES)]


def prepare(name):
    base = f"{TMP}/{name}"
    if name in DEC:
        codec, enc, w, h, bits = DEC[name]
        clip = f"{base}.{'ivf' if codec in ('vp9', 'av1') else codec}"
        if not os.path.exists(base + ".in"):
            ffmpeg(*source(w, h), *enc, "-pix_fmt", "yuv420p10le" if bits > 8 else "yuv420p", clip)
            pack(codec, clip, base + ".in")
        if not os.path.exists(base + ".md5"):
            ffmpeg("-i", clip, "-pix_fmt", "p010le" if bits > 8 else "nv12", "-f", "framemd5", base + ".tmp")
            os.replace(base + ".tmp", base + ".md5")
    else:
        _, w, h, _ = ENC[name]
        if not os.path.exists(base + ".sw"):
            ffmpeg(*source(w, h), "-pix_fmt", "nv12", "-f", "rawvideo", base + ".sw")
        if not os.path.exists(base + ".pad"):
            # v4l2-ctl fills whole driver buffers; iris pads them to 128x32.
            ffmpeg("-f", "rawvideo", "-pix_fmt", "nv12", "-s", f"{w}x{h}", "-i", base + ".sw", "-vf",
                   f"pad={(w + 127) & ~127}:{(h + 31) & ~31}", "-pix_fmt", "nv12", "-f", "rawvideo", base + ".pad")


def wanted(name):
    with open(f"{TMP}/{name}.md5") as f:
        return [x.split(",")[-1].strip() for x in f if not x.startswith("#")]


def one(name):
    base = f"{TMP}/{name}"
    out = base + ".hw"
    open(out, "wb").close()
    os.sync()
    if name in DEC:
        codec, _, w, h, bits = DEC[name]
        rc, took, log = stream(device("Decoder"), [
            f"--set-fmt-video-out=width={w},height={h},pixelformat={V4L2[codec]}",
            f"--set-fmt-video=pixelformat={'P010' if bits > 8 else 'NV12'}",
            "--stream-from-hdr", base + ".in", "--stream-to", out], base + ".log")
        n, got, same, layout = compare(wanted(name), out, w, h, bits)
        ok = same == n == got
        text = f"{same} of {n} frames identical, {got} received, {took:.2f} s" + (f" ({layout})" if not ok else "")
    else:
        codec, w, h, ctrls = ENC[name]
        # At its default size iris reports the picture without padding.
        raw = base + (".sw" if (w, h) == (320, 240) else ".pad")
        rc, took, log = stream(device("Encoder"), [
            f"--set-fmt-video-out=width={w},height={h},pixelformat=NV12",
            f"--set-fmt-video=width={w},height={h},pixelformat={V4L2[codec]}", *(["--set-ctrl", ctrls] if ctrls else []),
            "--stream-from", raw, "--stream-to", out], base + ".log")
        psnr = run(["ffmpeg", "-nostdin", "-hide_banner", "-f", codec, "-i", out, "-f", "rawvideo",
                    "-pix_fmt", "nv12", "-s", f"{w}x{h}", "-i", base + ".sw", "-lavfi", "psnr",
                    "-f", "null", "-"], text=True).stdout
        m = re.search(r"average:(\S+)", psnr)
        frames = re.findall(r"frame=\s*(\d+)", psnr)
        got = int(frames[-1]) if frames else 0
        ok = got == FRAMES and m is not None and (m[1] == "inf" or float(m[1]) > 25)
        size = run(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "stream=width,height",
                    "-of", "csv=p=0:s=x", "-f", codec, out], text=True).stdout.strip()
        text = f"{size.splitlines()[0] if size else 'no size'}, {os.path.getsize(out)} bytes, {got} of {FRAMES} frames, PSNR {m[1] if m else 'none'}, {took:.2f} s"
    print(f"{'PASS' if ok else 'FAIL'}  {name:24} {text}" + (f", v4l2-ctl exit {rc}" if rc else ""), flush=True)
    if not ok:
        with open(base + ".log", errors="replace") as f:
            print("      v4l2-ctl: " + " | ".join(f.read().split("\n")[-6:])[-300:])
        seen = {}
        for line in log:
            if re.search(r"error|not support|VFW_[EF]|fault", line, re.I):
                line = re.sub(r"<VFW_(.):[^>]*>", r"[fw \1]", line)
                seen[line] = seen.get(line, 0) + 1
        for line, count in list(seen.items())[:12]:
            print(f"      {count}x {line[:200]}")
    if ok or os.path.getsize(out) > 100e6:
        os.unlink(out)
    if rc in (124, 137) or any(TROUBLE.search(x) for x in log):
        print("STOP: the video core faulted or hung; restart before more video tests")
        sys.exit(2)
    return ok


def main():
    names = [a for a in sys.argv[1:] if not a.startswith("--")]
    every = [*DEC, *ENC]
    names = [n for n in every if any(n.startswith(x) for x in names)] if names else every
    if "--list" in sys.argv:
        print("\n".join(names))
        return
    os.makedirs(TMP, exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(prepare, names))
    if "--prepare" in sys.argv:
        print(f"{len(names)} clips ready")
        return
    p = "/sys/module/qcom_iris/parameters/"
    print("settings: " + ", ".join(f"{x}={open(p + x).read().strip()}" for x in
                                   ("diag_core_id", "diag_start_core_id", "diag_partial_av1_only", "diag_enc_arp_size")
                                   if os.path.exists(p + x)))
    began = time.clock_gettime(time.CLOCK_MONOTONIC)
    results = [one(name) for name in names]
    # The power-down comes a few seconds later and can fail too.
    time.sleep(3)
    late = [x for x in klog(began) if TROUBLE.search(x)]
    print("late fault: " + "; ".join(late[:3]) if late else "no fault up to the power-down")
    print(f"RESULT: {sum(results)} of {len(results)} pass")


if __name__ == "__main__":
    main()
