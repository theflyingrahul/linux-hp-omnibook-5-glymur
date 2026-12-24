/* SPDX-License-Identifier: GPL-2.0-only */
#ifndef NPU_PROBE_H
#define NPU_PROBE_H

#define PROBE_ECHO		2
#define PROBE_GETSTATE		3
#define PROBE_VECTORS		4	/* IEEE instructions */
#define PROBE_VECTORS_QF	5	/* qf32 ones */

#define PROBE_KEY		0x5a5a1234u
#define PROBE_HANDLE		0x50524f42u
#define PROBE_NONE		0xffffffffu
/* vector units, VTCM bytes, resource result, HMX lock result, MHz, built for */
#define PROBE_STATE		6

#define PROBE_EBAD		0x0e
#define PROBE_EUNSUPPORTED	0x14
#define PROBE_EHVX		0x101

#endif
