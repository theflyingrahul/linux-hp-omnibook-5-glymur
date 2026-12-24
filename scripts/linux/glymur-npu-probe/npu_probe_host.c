// SPDX-License-Identifier: GPL-2.0-only
/*
 * Load libnpu_probe.so into an unsigned process on the CDSP and call it.
 * See README.md. Exit: 0 all right, 1 something failed.
 */
#include <dlfcn.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <remote.h>
#include "npu_probe.h"

#define COUNT	(64 * 1024)
#define URI	"file:///libnpu_probe.so?npu_probe_skel_handle_invoke&_modver=1.0&_dom=cdsp"

static double now_us(void)
{
	struct timespec t;

	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec * 1e6 + t.tv_nsec / 1e3;
}

int main(void)
{
	int (*control)(uint32_t, void *, uint32_t);
	int (*open64)(const char *, remote_handle64 *);
	int (*invoke)(remote_handle64, uint32_t, remote_arg *);
	int (*close64)(remote_handle64);
	struct remote_rpc_control_unsigned_module u = { .domain = 3, .enable = 1 };
	uint32_t x, y, st[PROBE_STATE] = { 0 };
	void *lib = dlopen("libcdsprpc.so", RTLD_NOW);
	size_t wrong = 0, differ = 0;
	remote_handle64 h = 0;
	remote_arg a[3];
	int rc, bad = 0;
	double t;
	float *f, *ieee;

	setvbuf(stdout, NULL, _IOLBF, 0);
	if (!lib) {
		printf("no FastRPC library: %s\n", dlerror());
		return 1;
	}
	control = dlsym(lib, "remote_session_control");
	open64 = dlsym(lib, "remote_handle64_open");
	invoke = dlsym(lib, "remote_handle64_invoke");
	close64 = dlsym(lib, "remote_handle64_close");
	if (!control || !open64 || !invoke || !close64) {
		printf("the FastRPC library lacks a function\n");
		return 1;
	}

	rc = control(DSPRPC_CONTROL_UNSIGNED_MODULE, &u, sizeof(u));
	printf("ask for an unsigned process: %#x\n", rc);
	if (rc)
		return 1;
	t = now_us();
	rc = open64(URI, &h);
	printf("load our module: %#x, %.0f ms\n", rc, (now_us() - t) / 1000);
	if (rc)
		return 1;

	a[0].buf.pv = &x;
	a[0].buf.nLen = sizeof(x);
	a[1].buf.pv = &y;
	a[1].buf.nLen = sizeof(y);
	t = now_us();
	for (x = 1, rc = 0; x <= 1000 && !rc; x++) {
		y = 0;
		rc = invoke(h, REMOTE_SCALARS_MAKE(PROBE_ECHO, 1, 1), a);
		if (!rc && y != (x ^ PROBE_KEY))
			wrong++;
	}
	printf("1000 echoes: %#x, %zu wrong, %.0f us each\n", rc, wrong, (now_us() - t) / 1000);
	bad |= rc || wrong;

	a[0].buf.pv = st;
	a[0].buf.nLen = sizeof(st);
	rc = invoke(h, REMOTE_SCALARS_MAKE(PROBE_GETSTATE, 0, 1), a);
	printf("state: %#x: %u vector units, %u KiB VTCM, resources %#x, matrix unit lock %#x, %u MHz, module for v%u\n",
	       rc, st[0], st[1] >> 10, st[2], st[3], st[4], st[5]);
	bad |= rc || !st[0] || st[2] || st[3];

	f = calloc(4 * COUNT, sizeof(*f));
	if (!f)
		return 1;
	ieee = f + 3 * COUNT;
	for (int i = 0; i < COUNT; i++) {
		f[i] = i * 0.001f;
		f[COUNT + i] = 1.5f - (i & 1023) * 0.002f;
	}
	for (int i = 0; i < 3; i++) {
		a[i].buf.pv = f + i * COUNT;
		a[i].buf.nLen = COUNT * sizeof(*f);
	}
	for (int m = PROBE_VECTORS; m <= PROBE_VECTORS_QF; m++) {
		t = now_us();
		rc = invoke(h, REMOTE_SCALARS_MAKE(m, 2, 1), a);
		t = now_us() - t;
		wrong = 0;
		for (int i = 0; i < COUNT; i++) {
			float want = f[i] * f[COUNT + i] + f[i], got = f[2 * COUNT + i];

			wrong += !(fabsf(got - want) <= 1e-5f * (fabsf(want) + fabsf(f[i]) + 1e-3f));
			if (m == PROBE_VECTORS)
				ieee[i] = got;
			else
				differ += got != ieee[i];
			f[2 * COUNT + i] = 0;
		}
		printf("%d floats, %s: %#x, %zu wrong, %.2f ms\n", COUNT,
		       m == PROBE_VECTORS ? "IEEE" : "qf32", rc, wrong, t / 1000);
		bad |= rc || wrong;
	}
	printf("IEEE and qf32 differ in the last bits: %zu of %d\n", differ, COUNT);

	rc = close64(h);
	printf("unload: %#x\n", rc);
	bad |= !!rc;
	printf("probe: %s\n", bad ? "FAILED" : "all right");
	return bad;
}
