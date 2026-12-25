// SPDX-License-Identifier: GPL-2.0-only
/*
 * Test of the hardware-wrapped key calls (SMC service 0x10, 8, 9 and 7)
 * through the kernel's ICE driver. See README.md and check-hwkey.sh.
 * The derived secret never leaves the module; only its SHA-256 does.
 */

#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <crypto/sha2.h>
#include <linux/blk-crypto.h>
#include <linux/debugfs.h>
#include <linux/io.h>
#include <linux/ioport.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/pm_runtime.h>
#include <linux/seq_file.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/uaccess.h>
#include <soc/qcom/ice.h>

#define KEY_MAX		BLK_CRYPTO_MAX_HW_WRAPPED_KEY_SIZE

static bool allow_unpowered;
module_param(allow_unpowered, bool, 0400);
MODULE_PARM_DESC(allow_unpowered, "Allow turning the ICE clocks and power domain off (may hang the machine)");

static struct platform_device *test_pdev;
static struct device *ice_dev;
static struct qcom_ice *ice;
static struct dentry *dir;
static void __iomem *regs;
static DEFINE_MUTEX(lock);
static bool clocks_off, domain_off;

static u8 lt_key[KEY_MAX];
static size_t lt_size;

/* Reading "generate" makes a new key each time and returns its long-term blob. */
static int generate_open(struct inode *inode, struct file *file)
{
	u8 *buf;
	int ret;

	buf = kzalloc(KEY_MAX + sizeof(int), GFP_KERNEL);
	if (!buf)
		return -ENOMEM;

	mutex_lock(&lock);
	pr_info("generate: calling\n");
	ret = qcom_ice_generate_key(ice, buf);
	pr_info("generate: %d\n", ret);
	mutex_unlock(&lock);
	if (ret <= 0) {
		kfree(buf);
		return ret ? ret : -EIO;
	}

	*(int *)(buf + KEY_MAX) = ret;
	file->private_data = buf;

	return 0;
}

static ssize_t generate_read(struct file *file, char __user *ubuf, size_t count, loff_t *ppos)
{
	u8 *buf = file->private_data;

	return simple_read_from_buffer(ubuf, count, ppos, buf, *(int *)(buf + KEY_MAX));
}

static int generate_release(struct inode *inode, struct file *file)
{
	kfree_sensitive(file->private_data);

	return 0;
}

static const struct file_operations generate_fops = {
	.owner = THIS_MODULE,
	.open = generate_open,
	.read = generate_read,
	.release = generate_release,
};

/* Write a long-term blob to "derive", then read the result of prepare and derive. */
static ssize_t derive_write(struct file *file, const char __user *ubuf, size_t count, loff_t *ppos)
{
	if (!count || count > KEY_MAX || *ppos)
		return -EINVAL;

	guard(mutex)(&lock);
	lt_size = 0;
	if (copy_from_user(lt_key, ubuf, count))
		return -EFAULT;
	lt_size = count;

	return count;
}

static int derive_show(struct seq_file *s, void *unused)
{
	u8 eph[KEY_MAX] = {}, secret[BLK_CRYPTO_SW_SECRET_SIZE] = {}, hash[SHA256_DIGEST_SIZE];
	int eph_size, ret;

	guard(mutex)(&lock);
	if (!lt_size)
		return -ENODATA;

	pr_info("prepare: calling with %zu bytes\n", lt_size);
	eph_size = qcom_ice_prepare_key(ice, lt_key, lt_size, eph);
	pr_info("prepare: %d\n", eph_size);
	seq_printf(s, "prepare %d\n", eph_size);
	if (eph_size <= 0)
		return 0;

	pr_info("derive: calling\n");
	ret = qcom_ice_derive_sw_secret(ice, eph, eph_size, secret);
	pr_info("derive: %d\n", ret);
	seq_printf(s, "derive %d\n", ret);
	if (!ret) {
		sha256(eph, eph_size, hash);
		seq_printf(s, "ephemeral_sha256 %*phN\n", SHA256_DIGEST_SIZE, hash);
		seq_printf(s, "secret_zero %d\n", !memchr_inv(secret, 0, sizeof(secret)));
		sha256(secret, sizeof(secret), hash);
		seq_printf(s, "secret_sha256 %*phN\n", SHA256_DIGEST_SIZE, hash);
	}
	memzero_explicit(secret, sizeof(secret));
	memzero_explicit(eph, sizeof(eph));

	return 0;
}

static int derive_open(struct inode *inode, struct file *file)
{
	return single_open(file, derive_show, NULL);
}

static const struct file_operations derive_fops = {
	.owner = THIS_MODULE,
	.open = derive_open,
	.read = seq_read,
	.write = derive_write,
	.llseek = seq_lseek,
	.release = single_release,
};

static int power_on(void)
{
	int ret = 0;

	if (domain_off) {
		ret = pm_runtime_resume_and_get(ice_dev);
		if (ret)
			return ret;
		pm_runtime_disable(ice_dev);
		pm_runtime_put_noidle(ice_dev);
		domain_off = false;
	}
	if (clocks_off) {
		ret = qcom_ice_resume(ice);
		if (!ret)
			clocks_off = false;
	}

	return ret;
}

/* "enable": the ICE setup a storage driver does; "clocks-off", "domain-off", "on". */
static ssize_t power_write(struct file *file, const char __user *ubuf, size_t count, loff_t *ppos)
{
	char cmd[16] = {};
	int ret;

	if (!count || count >= sizeof(cmd))
		return -EINVAL;
	if (copy_from_user(cmd, ubuf, count))
		return -EFAULT;
	strim(cmd);

	guard(mutex)(&lock);
	if (!strcmp(cmd, "enable")) {
		if (clocks_off)
			return -EBUSY;
		ret = qcom_ice_enable(ice);
	} else if (!strcmp(cmd, "on")) {
		ret = power_on();
	} else if (!strcmp(cmd, "clocks-off")) {
		if (!allow_unpowered)
			return -EPERM;
		ret = clocks_off ? 0 : qcom_ice_suspend(ice);
		if (!ret)
			clocks_off = true;
	} else if (!strcmp(cmd, "domain-off")) {
		if (!allow_unpowered)
			return -EPERM;
		if (!clocks_off || domain_off)
			return -EBUSY;
		ret = pm_runtime_set_active(ice_dev);
		if (ret)
			return ret;
		pm_runtime_enable(ice_dev);
		ret = pm_runtime_suspend(ice_dev);
		if (ret < 0) {
			pm_runtime_disable(ice_dev);
		} else {
			domain_off = true;
			ret = 0;
		}
	} else {
		return -EINVAL;
	}
	pr_info("power %s: %d\n", cmd, ret);

	return ret ? ret : count;
}

static int power_show(struct seq_file *s, void *unused)
{
	guard(mutex)(&lock);
	seq_printf(s, "hwkm_mode %d\nclocks %s\ndomain %s\n",
		   qcom_ice_get_supported_key_type(ice) == BLK_CRYPTO_KEY_TYPE_HW_WRAPPED,
		   clocks_off ? "off" : "on", domain_off ? "off" : "on");

	return 0;
}

static int power_open(struct inode *inode, struct file *file)
{
	return single_open(file, power_show, NULL);
}

static const struct file_operations power_fops = {
	.owner = THIS_MODULE,
	.open = power_open,
	.read = seq_read,
	.write = power_write,
	.llseek = seq_lseek,
	.release = single_release,
};

/* "status": registers the kernel's ICE driver reads too; no firmware call, no write. */
static const struct {
	const char *name;
	u32 offset;
} status_regs[] = {
	{ "version", 0x0008 },
	{ "bist_status", 0x0070 },
	{ "control", 0x0000 },
	{ "hwkm_ctl", 0x9000 },
	{ "hwkm_status", 0x9004 },
};

static int status_show(struct seq_file *s, void *unused)
{
	unsigned int i;
	u32 val;

	guard(mutex)(&lock);
	if (clocks_off)
		return -EBUSY;

	for (i = 0; i < ARRAY_SIZE(status_regs); i++) {
		pr_info("status: reading %s\n", status_regs[i].name);
		val = readl(regs + status_regs[i].offset);
		pr_info("status: %s %#x\n", status_regs[i].name, val);
		seq_printf(s, "%s 0x%08x\n", status_regs[i].name, val);
	}

	return 0;
}
DEFINE_SHOW_ATTRIBUTE(status);

/*
 * devm_of_qcom_ice_get() takes the engine from the consumer's "qcom,ice"
 * phandle. The only consumer in the device tree is the UFS host this laptop
 * does not have, so give our device a node of its own for that one call.
 */
static int hwkey_probe(struct platform_device *pdev)
{
	static struct device_node node = { .name = "glymur-hwkey", .full_name = "glymur-hwkey" };
	static struct property prop = { .name = "qcom,ice", .length = sizeof(__be32) };
	static __be32 phandle;
	struct platform_device *ice_pdev;
	struct device_node *np;
	struct resource *res;

	np = of_find_compatible_node(NULL, NULL, "qcom,inline-crypto-engine");
	if (!np)
		return -ENODEV;
	ice_pdev = of_find_device_by_node(np);
	phandle = cpu_to_be32(np->phandle);
	of_node_put(np);
	if (!ice_pdev)
		return -ENODEV;
	ice_dev = &ice_pdev->dev;
	if (!phandle || !ice_dev->driver) {
		put_device(ice_dev);
		return -ENODEV;
	}

	prop.value = &phandle;
	node.properties = &prop;
	pdev->dev.of_node = &node;
	ice = devm_of_qcom_ice_get(&pdev->dev);
	pdev->dev.of_node = NULL;
	if (IS_ERR(ice)) {
		put_device(ice_dev);
		return PTR_ERR(ice);
	}

	/* The ICE driver holds the region, so map it without requesting it. */
	res = platform_get_resource(ice_pdev, IORESOURCE_MEM, 0);
	if (res && resource_size(res) >= 0xa000)
		regs = ioremap(res->start, resource_size(res));
	if (!regs) {
		put_device(ice_dev);
		return -ENOMEM;
	}

	dir = debugfs_create_dir("glymur-hwkey", NULL);
	debugfs_create_file("generate", 0400, dir, NULL, &generate_fops);
	debugfs_create_file("derive", 0600, dir, NULL, &derive_fops);
	debugfs_create_file("power", 0600, dir, NULL, &power_fops);
	debugfs_create_file("status", 0400, dir, NULL, &status_fops);

	return 0;
}

static void hwkey_remove(struct platform_device *pdev)
{
	debugfs_remove(dir);
	if (power_on())
		dev_err(&pdev->dev, "could not turn ICE on again\n");
	iounmap(regs);
	memzero_explicit(lt_key, sizeof(lt_key));
	put_device(ice_dev);
}

static struct platform_driver hwkey_driver = {
	.probe = hwkey_probe,
	.remove = hwkey_remove,
	.driver = {
		.name = "glymur-hwkey",
		.suppress_bind_attrs = true,
	},
};

static int __init hwkey_init(void)
{
	int ret;

	ret = platform_driver_register(&hwkey_driver);
	if (ret)
		return ret;

	test_pdev = platform_device_register_simple("glymur-hwkey", PLATFORM_DEVID_NONE, NULL, 0);
	if (IS_ERR(test_pdev)) {
		platform_driver_unregister(&hwkey_driver);
		return PTR_ERR(test_pdev);
	}
	if (!dir) {
		platform_device_unregister(test_pdev);
		platform_driver_unregister(&hwkey_driver);
		return -ENODEV;
	}

	return 0;
}
module_init(hwkey_init);

static void __exit hwkey_exit(void)
{
	platform_device_unregister(test_pdev);
	platform_driver_unregister(&hwkey_driver);
}
module_exit(hwkey_exit);

MODULE_DESCRIPTION("Hardware-wrapped key test for Glymur and Mahua");
MODULE_LICENSE("GPL");
