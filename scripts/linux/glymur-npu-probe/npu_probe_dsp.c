// SPDX-License-Identifier: GPL-2.0-only
/*
 * The smallest useful module for the compute DSP. Loaded without a
 * signature by HP's fastrpc_shell_unsigned_3. See README.md.
 *   0, 1: open and close, called by the DSP's loader
 *   2: in {u32 x}            out {x ^ PROBE_KEY}
 *   3:                       out {u32 state[PROBE_STATE]}
 *   4: in float a[], b[]     out a * b + a, IEEE vector instructions
 *   5: the same with the qf32 ones
 */
#include <stdint.h>
#include <hexagon_types.h>
#include <hexagon_protos.h>
#include <remote.h>
#include <qurt_hvx.h>
#include <HAP_perf.h>
#include <HAP_compute_res.h>
#include "npu_probe.h"

#define VEC 128u
#ifndef PROBE_WAIT_US
#define PROBE_WAIT_US 2000u
#endif

static uint32_t core_mhz(void)
{
	uint64_t t0 = HAP_perf_get_time_us(), c0 = HAP_perf_get_pcycles();
	uint64_t t, c;
	uint32_t mhz = 0, tries = PROBE_WAIT_US * 500;

	/* counted, so that it also ends when the clocks stand still */
	do {
		t = HAP_perf_get_time_us() - t0;
		c = HAP_perf_get_pcycles() - c0;
	} while (t < PROBE_WAIT_US && --tries);
	if (!t)
		return 0;
	/* no division: that would need a runtime library */
	for (; c >= t && mhz < 10000; c -= t)
		mhz++;
	return mhz;
}

static void state(uint32_t *out)
{
	compute_res_attr_t attr;
	unsigned int total = 0, avail = 0, ctx;

	out[0] = (uint32_t)qurt_hvx_get_units();
	out[2] = out[3] = PROBE_NONE;
	HAP_compute_res_query_VTCM(0, &total, NULL, &avail, NULL);
	out[1] = total;
	if (!HAP_compute_res_attr_init(&attr) &&
	    !HAP_compute_res_attr_set_vtcm_param(&attr, 1 << 20, 0) &&
	    !HAP_compute_res_attr_set_hmx_param(&attr, 1)) {
		ctx = HAP_compute_res_acquire(&attr, 100000);
		out[2] = ctx ? 0 : 1;
		if (ctx) {
			out[3] = (uint32_t)HAP_compute_res_hmx_lock(ctx);
			if (!out[3])
				HAP_compute_res_hmx_unlock(ctx);
			HAP_compute_res_release(ctx);
		}
	}
	out[4] = core_mhz();
	out[5] = __HEXAGON_ARCH__;
}

static int vectors(const void *pa, const void *pb, void *po, uint32_t bytes, int qf)
{
	const HVX_UVector *a = pa, *b = pb;
	HVX_UVector *o = po;

	if (qurt_hvx_lock(QURT_HVX_MODE_128B))
		return PROBE_EHVX;
	for (uint32_t i = 0; i < bytes / VEC; i++) {
		if (qf)
			o[i] = Q6_Vsf_equals_Vqf32(Q6_Vqf32_vadd_Vqf32Vsf(
				Q6_Vqf32_vmpy_VsfVsf(a[i], b[i]), a[i]));
		else
			o[i] = Q6_Vsf_vadd_VsfVsf(Q6_Vsf_vmpy_VsfVsf(a[i], b[i]), a[i]);
	}
	return qurt_hvx_unlock() ? PROBE_EHVX : 0;
}

/* The loader passes a 64-bit handle with "_modver=1.0". */
int npu_probe_skel_handle_invoke(remote_handle64 h, uint32_t sc, remote_arg *arg)
{
	uint32_t n;

	(void)h;
	switch (sc) {
	case REMOTE_SCALARS_MAKEX(0, 0, 2, 0, 0, 1):
		arg[2].h64 = PROBE_HANDLE;
		return 0;
	case REMOTE_SCALARS_MAKEX(0, 1, 0, 0, 1, 0):
		return 0;
	case REMOTE_SCALARS_MAKE(PROBE_ECHO, 1, 1):
		if (arg[0].buf.nLen < 4 || arg[1].buf.nLen < 4)
			return PROBE_EBAD;
		*(uint32_t *)arg[1].buf.pv = *(uint32_t *)arg[0].buf.pv ^ PROBE_KEY;
		return 0;
	case REMOTE_SCALARS_MAKE(PROBE_GETSTATE, 0, 1):
		if (arg[0].buf.nLen < 4 * PROBE_STATE)
			return PROBE_EBAD;
		state(arg[0].buf.pv);
		return 0;
	case REMOTE_SCALARS_MAKE(PROBE_VECTORS, 2, 1):
	case REMOTE_SCALARS_MAKE(PROBE_VECTORS_QF, 2, 1):
		n = arg[0].buf.nLen;
		if (!n || n % VEC || arg[1].buf.nLen != n || arg[2].buf.nLen != n)
			return PROBE_EBAD;
		return vectors(arg[0].buf.pv, arg[1].buf.pv, arg[2].buf.pv, n,
			       REMOTE_SCALARS_METHOD(sc) == PROBE_VECTORS_QF);
	}
	return PROBE_EUNSUPPORTED;
}
