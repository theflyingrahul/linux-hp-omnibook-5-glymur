# Linux runbook: does the USB-A port need LDO7_B? December 27, 2026

HP's power tables list LDO7_B (3.072 V) for the USB-A port, but Linux knows only the two USB-C
ports as its users. The device trees therefore keep it always on. That was never tested. This test
does, with one boot of `-39` whose device tree lacks that one setting (`regulator-always-on` and
`regulator-boot-on` of `ldo7`).

Not on linux-next: the receiver does not work there when plugged in directly.

**Before:** `-39` is installed from the stick and its own test is done
(`docs/linux-runbook-39-2026-12-27.md`). Have the mouse with the USB receiver ready.

1. In Ubuntu, from `glymur-tools/usb-a-rail/` on the stick:

       sudo bash test-usb-a-rail.sh install

2. Restart into **"Ubuntu on SSD"**. At the desktop:

       sudo bash ~/test-usb-a-rail.sh run

It says when to plug and when to move the mouse, about 5 minutes. Answer with the laptop's own
keyboard. Both USB-C ports stay empty.

| Result | Meaning |
| --- | --- |
| `NEEDED` | the mouse stops with the rail off and works with it on: the setting stays, now with a test behind it |
| `NOT NEEDED` | the mouse works, also after plugging in again, with no Linux user on the rail: the setting can go. Whether other firmware keeps the rail on is not visible to Linux |
| `UNCLEAR` or `FAIL` | nothing is decided; the line says why |

The test adds one file that the boot menu prefers and removes it at the start of `run`, so the
start after it is a normal one. Log: `/var/log/glymur/usb-a-rail-*.txt`.
