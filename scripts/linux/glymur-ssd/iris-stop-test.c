// SPDX-License-Identifier: MIT
// Does ending an encode lock up the Iris firmware? A stop while a drain is
// unfinished did, every time, on -37 (notes/docs/video-encoder-more-2026-12-27.md).
//   gcc -O2 -o iris-stop-test iris-stop-test.c
//   ./iris-stop-test DEVICE NBUF HOLD DRAIN ORDER WAITMS     exit 0: quick stops
//   locks up:  ./iris-stop-test /dev/video1 4 0 1 o 0        does not: DRAIN 0
// It needs a core ID that works (0006, or the qcom_iris options). After a lock-up
// all video hangs until: modprobe -r qcom_iris; modprobe qcom_iris
// NBUF capture buffers; HOLD=1 keeps them back at the end, with input pending;
// DRAIN=1 sends V4L2_ENC_CMD_STOP; ORDER o or c: which queue stops first; WAITMS
// before that. Environment: HEVC=1; GIVE=n hands n held buffers back before the
// stop, SETTLE=ms waits after it; LATE=1 drains once all input is back, 2 once
// all packets are out too; HOLDAT=n keeps buffers back from packet n on.
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include <linux/videodev2.h>
#define OUT V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE
#define CAP V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE
static int fd;
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static int io(unsigned long r, void *a, const char *n) { int e; do e = ioctl(fd, r, a); while (e && errno == EINTR); if (e && errno != EAGAIN) fprintf(stderr, "%s: %s\n", n, strerror(errno)); return e; }
static int q(int type, int i, unsigned used) {
	struct v4l2_plane p = { .bytesused = used, .length = 0 };
	struct v4l2_buffer b = { .type = type, .memory = V4L2_MEMORY_MMAP, .index = i, .length = 1, .m.planes = &p };
	if (ioctl(fd, VIDIOC_QUERYBUF, &b)) return -1;
	p.bytesused = used; b.flags = 0;
	return io(VIDIOC_QBUF, &b, type == OUT ? "qbuf out" : "qbuf cap");
}
static int dq(int type, struct v4l2_buffer *b) {
	static struct v4l2_plane p;
	memset(b, 0, sizeof *b); b->type = type; b->memory = V4L2_MEMORY_MMAP; b->length = 1; b->m.planes = &p;
	return ioctl(fd, VIDIOC_DQBUF, b);
}
int main(int c, char **v) {
	if (c < 7) return 9;
	int nbuf = atoi(v[2]), hold = atoi(v[3]), drain = atoi(v[4]), wait = atoi(v[6]), done = 0, last = 0, held = 0, idx[64], nh = 0, ind = 0, holdat = getenv("HOLDAT") ? atoi(getenv("HOLDAT")) : 1000;
	unsigned codec = getenv("HEVC") ? V4L2_PIX_FMT_HEVC : V4L2_PIX_FMT_H264;
	int give = getenv("GIVE") ? atoi(getenv("GIVE")) : 0, settle = getenv("SETTLE") ? atoi(getenv("SETTLE")) : 0;
	fd = open(v[1], O_RDWR | O_NONBLOCK); if (fd < 0) { perror("open"); return 9; }
	struct v4l2_format f = { .type = CAP };
	f.fmt.pix_mp.width = 1280; f.fmt.pix_mp.height = 736; f.fmt.pix_mp.pixelformat = codec; f.fmt.pix_mp.num_planes = 1; f.fmt.pix_mp.plane_fmt[0].sizeimage = 2 << 20;
	if (io(VIDIOC_S_FMT, &f, "fmt cap")) return 9;
	memset(&f, 0, sizeof f); f.type = OUT;
	f.fmt.pix_mp.width = 1280; f.fmt.pix_mp.height = 736; f.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12; f.fmt.pix_mp.num_planes = 1;
	if (io(VIDIOC_S_FMT, &f, "fmt out")) return 9;
	unsigned size = f.fmt.pix_mp.plane_fmt[0].sizeimage;
	struct v4l2_requestbuffers ro = { .count = 16, .type = OUT, .memory = V4L2_MEMORY_MMAP }, rc = { .count = nbuf, .type = CAP, .memory = V4L2_MEMORY_MMAP };
	if (io(VIDIOC_REQBUFS, &ro, "reqbufs out") || io(VIDIOC_REQBUFS, &rc, "reqbufs cap")) return 9;
	for (unsigned i = 0; i < ro.count; i++) {
		struct v4l2_plane p = { 0 };
		struct v4l2_buffer b = { .type = OUT, .memory = V4L2_MEMORY_MMAP, .index = i, .length = 1, .m.planes = &p };
		io(VIDIOC_QUERYBUF, &b, "querybuf");
		unsigned char *m = mmap(0, p.length, PROT_READ | PROT_WRITE, MAP_SHARED, fd, p.m.mem_offset);
		if (m == MAP_FAILED) { perror("mmap"); return 9; }
		for (unsigned k = 0; k < size; k += 64) memset(m + k, (k / 97 + i * 13) & 255, 64);
	}
	for (unsigned i = 0; i < rc.count; i++) q(CAP, i, 0);
	int t = CAP; io(VIDIOC_STREAMON, &t, "on cap"); t = OUT; io(VIDIOC_STREAMON, &t, "on out");
	struct v4l2_buffer b;
	// 20 frames, one each 33 ms, then a burst of 10
	for (int n = 0; n < 30; n++) {
		if (n == 20) held = hold;
		q(OUT, n % ro.count, size);
		for (double e = now() + (n < 20 ? 33 : 0); ;) {
			while (!dq(OUT, &b)) ind++;
			while (!dq(CAP, &b)) { done++; if (!held && done <= holdat) q(CAP, b.index, 0); else idx[nh++ & 63] = b.index; }
			if (now() >= e) break;
			usleep(500);
		}
	}
	// LATE=1: drain only once every input is back; 2: once every packet is out too
	int late = getenv("LATE") ? atoi(getenv("LATE")) : 0;
	for (double e = now() + 300; late && now() < e && !(late == 1 ? ind >= 30 : ind >= 30 && done >= 30); usleep(200)) {
		while (!dq(OUT, &b)) ind++;
		while (!dq(CAP, &b)) { done++; if (!held && done <= holdat) q(CAP, b.index, 0); else idx[nh++ & 63] = b.index; }
	}
	if (late) fprintf(stderr, "inputs back %d, packets %d at the drain\n", ind, done);
	if (drain) { struct v4l2_encoder_cmd e = { .cmd = V4L2_ENC_CMD_STOP }; io(VIDIOC_ENCODER_CMD, &e, "drain"); }
	for (double e = now() + wait; now() < e; usleep(500)) {
		while (!dq(OUT, &b));
		while (!dq(CAP, &b)) { done++; if (b.flags & V4L2_BUF_FLAG_LAST) last = 1; if (!held && !last && done <= holdat) q(CAP, b.index, 0); else idx[nh++ & 63] = b.index; }
	}
	// hand back GIVE of the held buffers just before the stop, wait SETTLE ms
	for (int i = 0; i < give && i < nh; i++) q(CAP, idx[i], 0);
	for (double e = now() + settle; now() < e; usleep(500)) { while (!dq(OUT, &b)); while (!dq(CAP, &b)) { done++; if (b.flags & V4L2_BUF_FLAG_LAST) last = 1; else if (give) q(CAP, b.index, 0); } }
	double a = now(); t = v[5][0] == 'o' ? OUT : CAP; io(VIDIOC_STREAMOFF, &t, "off first");
	double m = now(); t = v[5][0] == 'o' ? CAP : OUT; io(VIDIOC_STREAMOFF, &t, "off second");
	double z = now(); close(fd);
	printf("buffers %u, %d packets, last %d, stops %.0f and %.0f ms\n", rc.count, done, last, m - a, z - m);
	return m - a > 500 || z - m > 500;
}
