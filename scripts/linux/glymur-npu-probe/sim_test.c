// SPDX-License-Identifier: GPL-2.0-only
/* Calls the module as the DSP's loader does, on hexagon-sim. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <hexagon_standalone.h>
#include <remote.h>
#include "npu_probe.h"

int npu_probe_skel_handle_invoke(remote_handle64, uint32_t, remote_arg *);

/* what the shell provides on the laptop */
int qurt_hvx_get_units(void) { return 4; }
int qurt_hvx_lock(int m) { return m != 1; }
int qurt_hvx_unlock(void) { return 0; }
static int held, locked;
int compute_resource_attr_init(void *a) { (void)a; return 0; }
int compute_resource_attr_init_v2(void *a, uint32_t n, uint32_t v) { (void)a; (void)n; (void)v; return 0; }
int compute_resource_attr_set_vtcm_param(void *a, uint32_t n, uint8_t s) { (void)a; (void)s; return n != 1 << 20; }
int compute_resource_attr_set_hmx_param(void *a, uint8_t e) { (void)a; return e != 1; }
unsigned int compute_resource_acquire(void *a, uint32_t us) { (void)a; (void)us; held++; return 77; }
int compute_resource_release(uint32_t c) { held--; return c != 77; }
int compute_resource_hmx_lock(uint32_t c) { locked++; return c != 77; }
int compute_resource_hmx_unlock(uint32_t c) { locked--; return c != 77; }
int compute_resource_query_VTCM(uint8_t app, unsigned int *t, void *tl, unsigned int *a, void *al)
{ (void)app; (void)tl; (void)al; *t = *a = 8 << 20; return 0; }

static int bad;
static void check(const char *what, int ok) { printf("%s %s\n", ok ? "ok  " : "FAIL", what); bad |= !ok; }

int main(void)
{
	/* one float off alignment: buffers need not be aligned */
	static float a[65], b[65], o[66];
	const char name[] = "x";
	int len = 2, ok = 1;
	uint32_t x = 7, y = 0, st[PROBE_STATE] = { 0 };
	remote_arg g[3];

	SIM_ACQUIRE_HVX;
	SIM_SET_HVX_DOUBLE_MODE;
	memset(g, 0, sizeof(g));
	g[0].buf.pv = &len; g[0].buf.nLen = 4; g[1].buf.pv = (void *)name; g[1].buf.nLen = 2;
	check("open", !npu_probe_skel_handle_invoke(0, 0x00020001, g) && g[2].h64 == PROBE_HANDLE);
	g[0].buf.pv = &x; g[0].buf.nLen = 4; g[1].buf.pv = &y; g[1].buf.nLen = 4;
	check("echo", !npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(2, 1, 1), g) && y == (7 ^ PROBE_KEY));
	g[1].buf.nLen = 3;
	check("short buffer refused", npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(2, 1, 1), g) == PROBE_EBAD);
	g[0].buf.pv = st; g[0].buf.nLen = sizeof(st);
	check("state", !npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(3, 0, 1), g) && st[0] == 4 && st[1] == 8 << 20 && !st[2] && !st[3]);
	check("resources given back", !held && !locked);
	printf("     %u units, vtcm %u, res %#x, hmx %#x, %u MHz, v%u\n", (unsigned)st[0], (unsigned)st[1],
	       (unsigned)st[2], (unsigned)st[3], (unsigned)st[4], (unsigned)st[5]);
	for (int i = 0; i < 65; i++) { a[i] = i * 0.5f; b[i] = 1.5f - i * 0.02f; }
	o[65] = 42;
	g[0].buf.pv = a + 1; g[1].buf.pv = b + 1; g[2].buf.pv = o + 1;
	g[0].buf.nLen = g[1].buf.nLen = g[2].buf.nLen = 256;
	for (int m = 4; m <= 5; m++) {
		memset(o + 1, 0, 256);
		check(m == 4 ? "IEEE vectors run" : "qf32 vectors run",
		      !npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(m, 2, 1), g));
		for (int i = 1; i < 65; i++) {
			float w = a[i] * b[i] + a[i], d = o[i] - w;
			if (d > 1e-4f || d < -1e-4f) ok = 0;
		}
		check("  right, nothing written past the end", ok && o[65] == 42 && o[0] == 0);
	}
	g[1].buf.nLen = 128;
	check("unequal buffers refused", npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(4, 2, 1), g) == PROBE_EBAD);
	check("unknown method refused", npu_probe_skel_handle_invoke(PROBE_HANDLE, REMOTE_SCALARS_MAKE(9, 0, 0), g) == PROBE_EUNSUPPORTED);
	check("close", !npu_probe_skel_handle_invoke(PROBE_HANDLE, 0x01000010, g));
	printf("%s\n", bad ? "SIM FAILED" : "SIM OK");
	return bad;
}
