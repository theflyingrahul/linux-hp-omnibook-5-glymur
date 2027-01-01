#!/usr/bin/env python3
"""Every option of the Iris encoder, and many kinds of video in the decoder.

Beyond check-video-formats.py, which must lie beside it. Needs root and the late
core ID (qcom_iris.diag_core_id=4, diag_start_core_id=2).

    check-video-options.py enc-sweep | effects | dec-kinds [NAME...] | compressed
"""
import importlib.util
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("formats", HERE + "/check-video-formats.py")
f = importlib.util.module_from_spec(spec)
spec.loader.exec_module(f)
T = f.TMP
X4, X5 = ["-c:v", "libx264", "-preset", "fast"], ["-c:v", "libx265", "-preset", "fast"]
V9 = ["-c:v", "libvpx-vp9", "-deadline", "realtime", "-cpu-used", "8", "-b:v", "6M"]
A1 = ["-c:v", "libsvtav1", "-preset", "10"]


def x5(params):
    return X5 + ["-x265-params", "log-level=error:" + params]


# name: codec, encoder, width, height, bits, frames
KINDS = {
    "h264-baseline": ("h264", X4 + ["-profile:v", "baseline"], 1280, 720, 8, 30),
    "h264-main-cavlc": ("h264", X4 + ["-profile:v", "main", "-coder", "0"], 1280, 720, 8, 30),
    "h264-8-slices": ("h264", X4 + ["-x264-params", "slices=8"], 1280, 720, 8, 30),
    "h264-bpyramid-5refs": ("h264", X4 + ["-bf", "4", "-refs", "5", "-x264-params", "b-pyramid=normal:weightp=2"], 1280, 720, 8, 30),
    "h264-16refs": ("h264", X4 + ["-refs", "16", "-bf", "0"], 640, 480, 8, 30),
    "h264-intra-only": ("h264", X4 + ["-g", "1"], 1280, 720, 8, 30),
    "h264-constrained-intra": ("h264", X4 + ["-x264-params", "constrained-intra=1"], 1280, 720, 8, 30),
    "h264-intra-refresh": ("h264", X4 + ["-x264-params", "intra-refresh=1"], 1280, 720, 8, 30),
    "h264-open-gop": ("h264", X4 + ["-g", "10", "-bf", "3", "-x264-params", "open-gop=1"], 1280, 720, 8, 30),
    "h264-interlaced": ("h264", X4 + ["-x264-params", "tff=1"], 1920, 1080, 8, 30),
    "h264-96x96": ("h264", X4, 96, 96, 8, 30),
    "h264-1918x1078": ("h264", X4, 1918, 1078, 8, 30),
    "h264-portrait": ("h264", X4, 1080, 1920, 8, 30),
    "h264-8k": ("h264", ["-c:v", "libx264", "-preset", "ultrafast"], 7680, 4320, 8, 8),
    "hevc-4-slices": ("hevc", x5("slices=4"), 1280, 720, 8, 30),
    "hevc-no-wpp": ("hevc", x5("no-wpp=1"), 1280, 720, 8, 30),
    # With both filters on, ffmpeg itself decodes the colours of 16-pixel blocks
    # wrong (notes/docs/video-encoder-more-2026-12-27.md): no reference for the full case.
    "hevc-ctu16-no-sao": ("hevc", x5("ctu=16:no-sao=1"), 1280, 720, 8, 30),
    "hevc-ctu32-amp": ("hevc", x5("ctu=32:rect=1:amp=1"), 1280, 720, 8, 30),
    "hevc-tskip": ("hevc", x5("tskip=1"), 1280, 720, 8, 30),
    "hevc-lossless": ("hevc", x5("lossless=1"), 1280, 720, 8, 10),
    "hevc-scaling-list": ("hevc", x5("scaling-list=default"), 1280, 720, 8, 30),
    "hevc-8-bframes": ("hevc", x5("bframes=8:ref=5:weightb=1"), 1280, 720, 8, 30),
    "hevc-still-picture": ("hevc", X5 + ["-profile:v", "mainstillpicture", "-x265-params", "log-level=error"], 1280, 720, 8, 1),
    "hevc-10bit-1918x1078": ("hevc", x5("no-info=1"), 1918, 1078, 10, 30),
    "hevc-10bit-8k": ("hevc", ["-c:v", "libx265", "-preset", "ultrafast", "-x265-params", "log-level=error"], 7680, 4320, 10, 8),
    "vp9-16-tiles": ("vp9", V9 + ["-tile-columns", "4", "-tile-rows", "2"], 3840, 2160, 8, 10),
    "vp9-error-resilient": ("vp9", V9 + ["-error-resilient", "1", "-frame-parallel", "1"], 1280, 720, 8, 30),
    "vp9-lossless": ("vp9", V9 + ["-lossless", "1"], 1280, 720, 8, 10),
    "vp9-altref": ("vp9", ["-c:v", "libvpx-vp9", "-cpu-used", "5", "-auto-alt-ref", "1", "-lag-in-frames", "16", "-b:v", "3M"], 1280, 720, 8, 30),
    "vp9-1918x1078": ("vp9", V9, 1918, 1078, 8, 30),
    "vp9-8k": ("vp9", V9, 7680, 4320, 8, 8),
    "av1-tiles": ("av1", A1 + ["-svtav1-params", "tile-columns=2:tile-rows=1"], 3840, 2160, 8, 10),
    "av1-film-grain": ("av1", A1 + ["-svtav1-params", "film-grain=10"], 1280, 720, 8, 30),
    "av1-screen-content": ("av1", A1 + ["-svtav1-params", "scm=1"], 1280, 720, 8, 30),
    "av1-libaom": ("av1", ["-c:v", "libaom-av1", "-cpu-used", "8", "-b:v", "2M"], 1280, 720, 8, 30),
    "av1-1918x1078": ("av1", A1, 1918, 1078, 8, 30),
    "av1-10bit-8k": ("av1", A1 + ["-preset", "12"], 7680, 4320, 10, 8),
}


def prep(name):
    codec, enc, w, h, bits, n = KINDS[name]
    base = f"{T}/k-{name}"
    clip = f"{base}.{'ivf' if codec in ('vp9', 'av1') else codec}"
    if not os.path.exists(base + ".md5"):
        f.ffmpeg("-f", "lavfi", "-i", f"testsrc2=size={w}x{h}:rate=30", "-frames:v", str(n), *enc,
                 "-pix_fmt", "yuv420p10le" if bits > 8 else "yuv420p", clip)
        f.pack(codec, clip, base + ".in")
        f.ffmpeg("-i", clip, "-pix_fmt", "p010le" if bits > 8 else "nv12", "-f", "framemd5", base + ".tmp")
        os.replace(base + ".tmp", base + ".md5")


def dec_kinds(names):
    def quiet(n):
        try:
            prep(n)
        except Exception as e:
            return n, str(e)[-150:]
    with ThreadPoolExecutor(5) as pool:
        broken = dict(x for x in pool.map(quiet, names) if x)
    good = 0
    for n in names:
        if n in broken:
            print(f"NOT RUN  {n}: no test clip: {broken[n]}", flush=True)
            continue
        codec, _, w, h, bits, _ = KINDS[n]
        base = f"{T}/k-{n}"
        rc, took, log = f.stream(f.device("Decoder"), [
            f"--set-fmt-video-out=width={w},height={h},pixelformat={f.V4L2[codec]}",
            f"--set-fmt-video=pixelformat={'P010' if bits > 8 else 'NV12'}",
            "--stream-from-hdr", base + ".in", "--stream-to", base + ".hw"], base + ".log")
        want, got, same, layout = f.compare(f.wanted("k-" + n), base + ".hw", w, h, bits)
        os.unlink(base + ".hw")
        ok = same == want == got
        good += ok
        why = [re.sub(r"<VFW_(.):[^>]*>", r"[fw \1]", x)[:130] for x in log if re.search(r"error|not support|unsupported|VFW_[EF]", x, re.I) and "ParseC2Sys" not in x]
        print(f"{'PASS' if ok else 'FAIL'}  {n:24} {same} of {want} identical, {got} received, exit {rc}" + ("" if ok else " | " + " | ".join(why[:3])), flush=True)
        if rc in (124, 137) or any(f.TROUBLE.search(x) for x in log):
            print("STOP: the video core faulted or hung"); sys.exit(2)
    print(f"RESULT: {good} of {len(names)} kinds pass")


def controls():
    out = f.run(["v4l2-ctl", "-d", f.device("Encoder"), "--list-ctrls-menus"], text=True).stdout
    cur, found = None, {}
    for line in out.splitlines():
        m = re.match(r"\s*(\w+) 0x\w+ \((\w+)\)\s*:(.*)", line)
        if m:
            cur, kind, rest = m[1], m[2], m[3]
            v = {k: int(x, 0) for k, x in re.findall(r"(min|max|default)=(-?\w+)", rest) if re.match(r"-?(0x)?[0-9a-f]+$", x)}
            if "read-only" in rest:
                cur = None
            elif kind == "menu":
                found[cur] = []
            elif kind == "bool":
                found[cur] = [1 - v.get("default", 0)]
            elif kind == "bitmask":
                found[cur] = [1, v["max"]]
            elif kind == "button":
                found[cur] = [1]
            else:
                lo, hi = v["min"], v["max"]
                mid = 2000000 if "bitrate" in cur else 30 if hi > 1000 else (lo + hi) // 2
                found[cur] = [90, 180, 270] if cur == "rotate" else sorted({lo, mid, hi})
            continue
        m = re.match(r"\s+(\d+): ", line)
        if m and cur:
            found[cur].append(int(m[1]))
    return found


def enc_one(job):
    codec, ctrl, val, i = job
    base = f"{T}/enc-h264-720p"
    out = f"{T}/s{i}.{codec}"
    pre = ""
    if "_qp_value" in ctrl and "imum" not in ctrl:
        pre = "frame_level_rate_control_enable=0,"
    elif "slice" in ctrl and ctrl != "slice_partitioning_method":
        pre = f"slice_partitioning_method={1 if 'mbs' in ctrl else 2},"
        val = max(val, 1200 if "bytes" in ctrl else 400)
    elif "b_frame" in ctrl and ctrl != "video_b_frames":
        pre = "video_b_frames=1,"
    elif "hierarchical" in ctrl and "enable" not in ctrl and codec == "h264":
        pre = "enable_h264_hierarchical_coding=1,"
    f.run(["timeout", "-k", "5", "20", "v4l2-ctl", "-d", DEV, "--set-fmt-video-out=width=1280,height=720,pixelformat=NV12",
           f"--set-fmt-video=width=1280,height=720,pixelformat={f.V4L2[codec]}", "--set-ctrl", f"{pre}{ctrl}={val}",
           "--stream-mmap", "--stream-out-mmap", "--stream-from", base + ".pad", "--stream-to", out])
    size = os.path.getsize(out) if os.path.exists(out) else 0
    vf = {"horizontal_flip": "hflip", "vertical_flip": "vflip"}.get(ctrl, "null")
    if ctrl == "rotate":
        vf = {90: "transpose=1", 180: "hflip,vflip", 270: "transpose=2"}[val]
    txt = f.run(["ffmpeg", "-nostdin", "-hide_banner", "-r", "30", "-f", codec, "-i", out, "-r", "30", "-f", "rawvideo", "-pix_fmt", "nv12",
                 "-s", "1280x720", "-i", base + ".sw", "-lavfi", f"[1:v]{vf}[r];[0:v][r]psnr", "-f", "null", "-"], text=True).stdout
    m = re.search(r"average:(\S+)", txt)
    n = re.findall(r"frame=\s*(\d+)", txt)
    if size:
        os.unlink(out)
    return codec, ctrl, val, size, int(n[-1]) if n else 0, float(m[1]) if m else 0.0


def nals(path, codec):
    """Types of the stream's units, and the profile and level it claims."""
    data = open(path, "rb").read()
    at = [m.end() for m in re.finditer(b"\0\0\1", data)]
    kinds = [data[i] & 31 if codec == "h264" else data[i] >> 1 & 63 for i in at]
    slices = [1 <= k <= 5 if codec == "h264" else k < 32 for k in kinds]
    # The first slice of a picture starts with a set bit.
    first = sum(1 for i, s in zip(at, slices) if s and data[i + (1 if codec == "h264" else 2)] & 128)
    key = sum(1 for i, s, k in zip(at, slices, kinds) if s and (k == 5 if codec == "h264" else 16 <= k < 24) and data[i + (1 if codec == "h264" else 2)] & 128)
    sps = [data[i + 1:i + 4].hex() for i, k in zip(at, kinds) if codec == "h264" and k == 7]
    return f"{len(data) // 1024}k, slices/picture {sum(slices) / max(first, 1):.1f}, key {key}, headers {sum(k == (7 if codec == 'h264' else 33) for k in kinds)}" + (f", profile/level {sps[0]}" if sps else "")


def effects():
    """Do the options that changed nothing in the sweep work at a constant bit rate?"""
    base = f"{T}/enc-h264-720p"
    f.prepare("enc-h264-720p")
    cbr = "video_bitrate_mode=1,video_bitrate=4000000"
    for codec in ("h264", "hevc"):
        for c in ("", "slice_partitioning_method=1,number_of_mbs_in_a_slice=" + ("400" if codec == "h264" else "100"), "slice_partitioning_method=2,maximum_bytes_in_a_slice=3000",
                  "intra_refresh_period=10,intra_refresh_period_type=0", "intra_refresh_period=10,intra_refresh_period_type=1", "ltr_count=2",
                  "ltr_count=2,use_ltr_frames=1", "video_gop_size=9,prepend_sps_and_pps_to_idr=1", "video_gop_size=9,prepend_sps_and_pps_to_idr=0", "sequence_header_mode=0",
                  "frame_skip_mode=1,video_bitrate=200000", "video_bitrate=200000", "frame_level_rate_control_enable=0",
                  *(["enable_h264_hierarchical_coding=1,h264_number_of_hc_layers=3", "h264_level=11", "h264_level=8", "h264_loop_filter_mode=1"] if codec == "h264" else
                    ["hevc_hierarchical_coding_layer=3", "hevc_level=5", "hevc_loop_filter=0"])):
            out = f"{T}/fx.{codec}"
            f.run(["timeout", "-k", "5", "20", "v4l2-ctl", "-d", f.device("Encoder"), "--set-fmt-video-out=width=1280,height=720,pixelformat=NV12",
                   f"--set-fmt-video=width=1280,height=720,pixelformat={f.V4L2[codec]}", "--set-ctrl", ",".join(x for x in (cbr, c) if x),
                   "--stream-mmap", "--stream-out-mmap", "--stream-from", base + ".pad", "--stream-to", out])
            txt = f.run(["ffmpeg", "-nostdin", "-hide_banner", "-r", "30", "-f", codec, "-i", out, "-r", "30", "-f", "rawvideo", "-pix_fmt", "nv12",
                         "-s", "1280x720", "-i", base + ".sw", "-lavfi", "psnr", "-f", "null", "-"], text=True).stdout
            print(f"{codec} {c or 'constant bit rate alone':70} {nals(out, codec)}, frames {re.findall(r'frame= *([0-9]+)', txt)[-1:]}, dB {re.findall(r'average:([0-9.]{4})', txt)}", flush=True)
            os.unlink(out)


def enc_sweep():
    global DEV
    DEV = f.device("Encoder")
    f.prepare("enc-h264-720p")
    jobs = []
    for ctrl, vals in controls().items():
        for codec in ("h264", "hevc"):
            other = "hevc" if codec == "h264" else "h264"
            if other not in ctrl:
                jobs += [(codec, ctrl, v, len(jobs) + k) for k, v in enumerate(vals)]
    jobs = [(c, a, v, i) for i, (c, a, v, _) in enumerate(jobs)]
    began = time.clock_gettime(time.CLOCK_MONOTONIC)
    with ThreadPoolExecutor(5) as pool:
        res = list(pool.map(enc_one, jobs))
    # A failure among several at once is only believed if it repeats alone.
    again = []
    for job, r in zip(jobs, res):
        if r[4] != f.FRAMES or r[5] < 25:
            r = enc_one(job)
            t = r[4] != f.FRAMES or r[5] < 25
            if t:
                again.append(r)
    table = {}
    for c, a, v, size, n, p in res:
        table.setdefault((a, c), []).append(f"{v}: {size // 1024}k/{p:.0f}")
    for (a, c), cells in table.items():
        print(f"{a:32} {c}  " + "  ".join(cells))
    for r in again:
        print("LOW or FAIL alone: %s %s=%s, %d bytes, %d frames, %.1f dB" % r)
    log = {}
    for x in f.klog(began):
        if re.search(r"VFW_[EF]|error", x) and "ParseC2Sys" not in x:
            x = re.sub(r"<VFW_(.):[^>]*>", r"[fw \1]", x)
            log[x] = log.get(x, 0) + 1
    for x, k in sorted(log.items(), key=lambda y: -y[1])[:15]:
        print(f"  {k}x {x[:170]}")
    print(f"RESULT: {len(jobs)} settings of {len(set(j[1] for j in jobs))} controls, {len(again)} below 25 dB or not {f.FRAMES} frames")


def compressed():
    dec, enc = f.device("Decoder"), f.device("Encoder")
    for bits, src, pix in ((8, "dec-h264-8bit-1080p", "Q08C"), (10, "dec-hevc-10bit-1080p", "Q10C")):
        f.prepare(src)
        raw = f"{T}/ubwc-{bits}"
        rc, _, log = f.stream(dec, [f"--set-fmt-video-out=width=1920,height=1080,pixelformat={f.V4L2[f.DEC[src][0]]}",
                                    f"--set-fmt-video=pixelformat={pix}", "--stream-from-hdr", f"{T}/{src}.in", "--stream-to", raw], raw + ".log")
        size = os.path.getsize(raw)
        print(f"decode to {pix}: exit {rc}, {size} bytes, {size / f.FRAMES:.0f} a frame", flush=True)
        if bits == 8 and size:
            f.prepare("enc-h264-1080p")
            for codec in ("h264", "hevc"):
                out = raw + "." + codec
                rc, _, log = f.stream(enc, ["--set-fmt-video-out=width=1920,height=1080,pixelformat=Q08C",
                                            f"--set-fmt-video=width=1920,height=1080,pixelformat={f.V4L2[codec]}",
                                            "--stream-from", raw, "--stream-to", out], raw + ".log")
                txt = f.run(["ffmpeg", "-nostdin", "-hide_banner", "-r", "30", "-f", codec, "-i", out, "-r", "30", "-f", "rawvideo", "-pix_fmt", "nv12", "-s",
                             "1920x1080", "-i", f"{T}/enc-h264-1080p.sw", "-lavfi", "psnr", "-f", "null", "-"], text=True).stdout
                print(f"  encode from Q08C to {codec}: exit {rc}, frames {re.findall(r'frame= *([0-9]+)', txt)[-1:]}, {re.findall(r'average:([^ ]+)', txt)} dB", flush=True)
        os.unlink(raw)


os.makedirs(T, exist_ok=True)
what = sys.argv[1] if len(sys.argv) > 1 else ""
if what == "enc-sweep":
    enc_sweep()
elif what == "effects":
    effects()
elif what == "dec-kinds":
    dec_kinds([n for n in KINDS if not sys.argv[2:] or any(x in n for x in sys.argv[2:])])
elif what == "compressed":
    compressed()
else:
    sys.exit(__doc__)
