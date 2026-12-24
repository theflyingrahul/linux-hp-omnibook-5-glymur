// SPDX-License-Identifier: GPL-2.0-only
/*
 * One-shot, read-only look at the firmware TPM (the secure app qcom.tz.tpm).
 * See README.md and check-tpm-read.sh. Only the fixed commands below can be
 * sent, and no TPM device is registered. Everything is done at load time.
 */

#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/delay.h>
#include <linux/err.h>
#include <linux/firmware/qcom/qcom_scm.h>
#include <linux/firmware/qcom/qcom_tzmem.h>
#include <linux/io.h>
#include <linux/ioport.h>
#include <linux/mm.h>
#include <linux/module.h>
#include <linux/sizes.h>
#include <linux/unaligned.h>

#define APP_NAME		"qcom.tz.tpm"

/* Messages Windows' driver sends to the app */
#define MSG_VERSION		0x1000
#define MSG_GET_WINDOW		0x4012
#define MSG_RUN_COMMAND		0x4008

/* Control area at the start of the shared window (TPM 2.0 ACPI layout) */
#define WINDOW_SIZE		0x3000
#define CTRL_REQUEST		0x00
#define CTRL_STATUS		0x04
#define CTRL_CANCEL		0x08
#define CTRL_START		0x0c
#define CTRL_CMD_SIZE		0x18
#define CTRL_CMD_ADDR		0x1c
#define CTRL_RSP_SIZE		0x24
#define CTRL_RSP_ADDR		0x28
#define CTRL_SIZE		0x30

#define RSP_MAX			1024

static unsigned int stage = 1;
module_param(stage, uint, 0400);
MODULE_PARM_DESC(stage, "1: look the app up, 2: also version and window, 3: also read the window's header, 4: also send the read-only TPM commands");

static unsigned long window = 0x81d10000;
module_param(window, ulong, 0400);
MODULE_PARM_DESC(window, "Window address in the ACPI TPM2 table; stop if the app names another");

struct run_req {
	__le32 id;
	__le32 len;
	u8 data[0x400];
} __packed;

struct run_rsp {
	__le32 status;
	u8 data[0x400];
} __packed;

struct tpm_cmd {
	const char *name;
	u8 len;
	u8 buf[22];
};

static const struct tpm_cmd cmds[] = {
	{ "GetCapability(fixed properties)", 22,
	  { 0x80, 0x01, 0, 0, 0, 22, 0, 0, 0x01, 0x7a, 0, 0, 0, 6, 0, 0, 0x01, 0x00, 0, 0, 0, 16 } },
	{ "GetCapability(variable properties)", 22,
	  { 0x80, 0x01, 0, 0, 0, 22, 0, 0, 0x01, 0x7a, 0, 0, 0, 6, 0, 0, 0x02, 0x00, 0, 0, 0, 24 } },
	{ "GetCapability(PCR banks)", 22,
	  { 0x80, 0x01, 0, 0, 0, 22, 0, 0, 0x01, 0x7a, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 1 } },
	{ "PCR_Read(SHA-256, 0 to 7)", 20,
	  { 0x80, 0x01, 0, 0, 0, 20, 0, 0, 0x01, 0x7e, 0, 0, 0, 1, 0x00, 0x0b, 3, 0xff, 0, 0 } },
	/* Again, to see that nothing moved */
	{ "GetCapability(variable properties)", 22,
	  { 0x80, 0x01, 0, 0, 0, 22, 0, 0, 0x01, 0x7a, 0, 0, 0, 6, 0, 0, 0x02, 0x00, 0, 0, 0, 24 } },
};

static struct qcom_tzmem_pool *pool;
/* A failed message may leave the app waiting with our buffers: keep them. */
static bool keep_memory;

/* One message to the app; request and response in one block, as Windows does. */
static int app_send(u32 app, const void *req, size_t req_len, void *rsp, size_t rsp_len)
{
	size_t rsp_off = ALIGN(req_len, 8);
	void *buf;
	int ret;

	buf = qcom_tzmem_alloc(pool, rsp_off + rsp_len, GFP_KERNEL);
	if (!buf)
		return -ENOMEM;

	memset(buf, 0, rsp_off + rsp_len);
	memcpy(buf, req, req_len);
	ret = qcom_scm_qseecom_app_send(app, buf, req_len, buf + rsp_off, rsp_len);
	if (ret) {
		keep_memory = true;
		return ret;
	}
	memcpy(rsp, buf + rsp_off, rsp_len);
	qcom_tzmem_free(buf);

	return 0;
}

static void show_response(const struct tpm_cmd *cmd, const u8 *rsp, u32 len)
{
	u32 i, n, off;

	/* TPM2_GetCapability: moreData, capability, count, then the list */
	if (cmd->buf[9] == 0x7a && len >= 19) {
		n = get_unaligned_be32(rsp + 15);
		if (cmd->buf[13] == 6) {
			for (i = 0, off = 19; i < n && off + 8 <= len; i++, off += 8)
				pr_info("  property 0x%x = 0x%08x\n", get_unaligned_be32(rsp + off),
					get_unaligned_be32(rsp + off + 4));
		} else {
			for (i = 0, off = 19; i < n && off + 3 <= len; i++) {
				u8 size = rsp[off + 2];

				if (off + 3 + size > len)
					break;
				pr_info("  bank %#06x, PCR mask %*ph\n", get_unaligned_be16(rsp + off),
					min_t(int, size, 8), rsp + off + 3);
				off += 3 + size;
			}
		}
		return;
	}

	/* TPM2_PCR_Read: updateCounter, one selection of 3 octets, digests */
	if (cmd->buf[9] == 0x7e && len >= 28) {
		pr_info("  update counter %u, PCRs returned %*ph\n", get_unaligned_be32(rsp + 10),
			3, rsp + 21);
		n = get_unaligned_be32(rsp + 24);
		for (i = 0, off = 28; i < n && off + 2 <= len; i++) {
			u16 size = get_unaligned_be16(rsp + off);

			if (off + 2 + size > len || size < 4)
				break;
			/* The start only: whole values describe this machine */
			pr_info("  digest %u: %u bytes, %*phN...\n", i, size, 4, rsp + off + 2);
			off += 2 + size;
		}
	}
}

static int run_command(u32 app, void __iomem *win, u32 cmd_size, const struct tpm_cmd *cmd)
{
	struct run_req *req;
	struct run_rsp *rsp;
	u8 *out;
	u32 len, rc;
	int ret, i;

	req = kzalloc(sizeof(*req), GFP_KERNEL);
	rsp = kzalloc(sizeof(*rsp), GFP_KERNEL);
	out = kzalloc(RSP_MAX, GFP_KERNEL);
	if (!req || !rsp || !out) {
		ret = -ENOMEM;
		goto free;
	}

	if (readl(win + CTRL_START)) {
		pr_err("the window is busy, not sending\n");
		ret = -EBUSY;
		goto free;
	}

	pr_info("sending %s\n", cmd->name);
	memset_io(win + CTRL_SIZE + cmd_size, 0, 10);
	memcpy_toio(win + CTRL_SIZE, cmd->buf, cmd->len);
	writel(0, win + CTRL_CANCEL);
	writel(1, win + CTRL_START);
	/* Read back, so that the write-combined data is out before the call */
	readl(win + CTRL_START);
	mb();

	req->id = cpu_to_le32(MSG_RUN_COMMAND);
	req->len = cpu_to_le32(sizeof(req->data));
	ret = app_send(app, req, sizeof(*req), rsp, sizeof(*rsp));
	if (ret) {
		pr_err("message failed: %d\n", ret);
		goto free;
	}

	for (i = 0; i < 200 && readl(win + CTRL_START); i++)
		msleep(20);
	pr_info("  app status %#x, start %u, control status %#x\n", le32_to_cpu(rsp->status),
		readl(win + CTRL_START), readl(win + CTRL_STATUS));
	if (readl(win + CTRL_START)) {
		pr_err("no response after 4 s\n");
		keep_memory = true;
		ret = -ETIMEDOUT;
		goto free;
	}

	memcpy_fromio(out, win + CTRL_SIZE + cmd_size, 10);
	len = get_unaligned_be32(out + 2);
	rc = get_unaligned_be32(out + 6);
	if (get_unaligned_be16(out) != 0x8001 || len < 10 || len > RSP_MAX) {
		pr_err("no TPM response: %*ph\n", 10, out);
		ret = -EPROTO;
		goto free;
	}
	pr_info("  response code %#x, %u bytes\n", rc, len);
	if (rc) {
		ret = -EIO;
		goto free;
	}
	memcpy_fromio(out, win + CTRL_SIZE + cmd_size, len);
	show_response(cmd, out, len);

free:
	kfree(out);
	kfree(rsp);
	kfree(req);

	return ret;
}

static int use_window(u32 app, phys_addr_t base)
{
	void __iomem *win;
	u32 cmd_size, rsp_size;
	u64 cmd_addr, rsp_addr, bridge = 0;
	int ret, i;

	/* The firmware must have kept this memory from Linux. */
	ret = region_intersects(base, WINDOW_SIZE, IORESOURCE_SYSTEM_RAM, IORES_DESC_NONE);
	if (ret != REGION_DISJOINT) {
		pr_err("the window is Linux's own memory (%d): not touching it\n", ret);
		return -EFAULT;
	}

	win = ioremap_wc(base, WINDOW_SIZE);
	if (!win)
		return -ENOMEM;

	cmd_size = readl(win + CTRL_CMD_SIZE);
	cmd_addr = readl(win + CTRL_CMD_ADDR) | (u64)readl(win + CTRL_CMD_ADDR + 4) << 32;
	rsp_size = readl(win + CTRL_RSP_SIZE);
	rsp_addr = readl(win + CTRL_RSP_ADDR) | (u64)readl(win + CTRL_RSP_ADDR + 4) << 32;
	pr_info("window: request %#x, status %#x, start %#x, command %#x at %#llx, response %#x at %#llx\n",
		readl(win + CTRL_REQUEST), readl(win + CTRL_STATUS), readl(win + CTRL_START),
		cmd_size, cmd_addr, rsp_size, rsp_addr);
	ret = 0;
	if (stage < 4)
		goto unmap;

	/* Windows' driver relies on this layout: header, command, response. */
	if (cmd_size < 64 || cmd_size > WINDOW_SIZE || rsp_size < RSP_MAX || rsp_size > WINDOW_SIZE ||
	    CTRL_SIZE + cmd_size + rsp_size > WINDOW_SIZE ||
	    cmd_addr != base + CTRL_SIZE || rsp_addr != base + CTRL_SIZE + cmd_size) {
		pr_err("unexpected window layout: not sending any command\n");
		ret = -EPROTO;
		goto unmap;
	}

	ret = qcom_tzmem_shm_bridge_create(base, WINDOW_SIZE, &bridge);
	pr_info("bridge for the window: %d\n", ret);
	if (ret)
		goto unmap;

	for (i = 0; i < ARRAY_SIZE(cmds); i++) {
		ret = run_command(app, win, cmd_size, &cmds[i]);
		if (ret)
			break;
	}
	if (bridge && !keep_memory)
		qcom_tzmem_shm_bridge_delete(bridge);

unmap:
	iounmap(win);

	return ret;
}

static int look(void)
{
	__le32 req, rsp[3] = {};
	phys_addr_t base;
	u32 app;
	int ret;

	ret = qcom_scm_qseecom_app_get_id(APP_NAME, &app);
	pr_info("lookup of %s: %d\n", APP_NAME, ret);
	if (ret || stage < 2)
		return ret;

	req = cpu_to_le32(MSG_VERSION);
	ret = app_send(app, &req, sizeof(req), rsp, sizeof(rsp));
	pr_info("version: %d, status %#x, version %#x\n", ret, le32_to_cpu(rsp[0]),
		le32_to_cpu(rsp[2]));
	if (ret)
		return ret;
	/* The only version Windows' driver accepts without a warning */
	if (rsp[0] || le32_to_cpu(rsp[2]) != 0x10000) {
		pr_err("unknown version: stopping\n");
		return -EPROTO;
	}

	memset(rsp, 0, sizeof(rsp));
	req = cpu_to_le32(MSG_GET_WINDOW);
	ret = app_send(app, &req, sizeof(req), rsp, sizeof(rsp));
	base = le32_to_cpu(rsp[1]) | (u64)le32_to_cpu(rsp[2]) << 32;
	pr_info("window: %d, first word %#x, address %pa\n", ret, le32_to_cpu(rsp[0]), &base);
	if (ret)
		return ret;
	if (base != window) {
		pr_err("not the address in the ACPI table (%#lx): stopping\n", window);
		return -EPROTO;
	}
	if (stage < 3)
		return 0;

	return use_window(app, base);
}

static int __init tpm_read_init(void)
{
	struct qcom_tzmem_pool_config config = {
		.initial_size = SZ_16K,
		.policy = QCOM_TZMEM_POLICY_STATIC,
	};
	int ret;

	if (stage < 1 || stage > 4)
		return -EINVAL;

	if (!qcom_scm_is_available())
		return -ENODEV;

	pool = qcom_tzmem_pool_new(&config);
	if (IS_ERR(pool))
		return PTR_ERR(pool);

	ret = look();
	pr_info("stage %u: %s (%d)\n", stage, ret ? "FAILED" : "done", ret);
	if (!keep_memory)
		qcom_tzmem_pool_free(pool);

	/* Never stays loaded; the script tells success from the log. */
	return ret ? ret : -ECANCELED;
}
module_init(tpm_read_init);

MODULE_DESCRIPTION("Read-only look at Qualcomm's firmware TPM");
MODULE_LICENSE("GPL");
