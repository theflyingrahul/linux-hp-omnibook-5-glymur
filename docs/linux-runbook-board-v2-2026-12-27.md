# Linux runbook: the second version of the upstream device tree, December 27, 2026

One boot of linux-next, about 15 minutes. It answers two questions before the second version
goes to the kernel developers:

1. Are the pins that are no longer reserved really open? (`docs/reserved-pins-2026-12-27.md`)
2. Does everything run without the nine power rails that were always kept on?

The daily kernel and its device tree are not touched. This tree has no EC and no Bluetooth
node, as linux-next has no driver for them yet: no fan reading, no mute LEDs, no Bluetooth is right.

## 1. Install

In Ubuntu, from `glymur-tools/board-v2/` on the stick:

    sudo bash test-board-v2.sh install

Restart into **"Ubuntu on SSD: linux-next, upstream device tree (test)"**.

## 2. Check

Save your work first. If a pin is locked after all, the laptop restarts during this; then note
that it did, and go on with step 4.

    sudo bash ~/test-board-v2.sh check

## 3. By hand

Write down what fails. The rail is the one to suspect.

| Do | Good is | Rail |
| --- | --- | --- |
| let the screen turn off, wake it; three times | the picture comes back | LDO1_C, LDO4_C, LDO2_F_E0, LDO3_F |
| copy a large file on the SSD | no error, no freeze | LDO3_F |
| a few minutes of Wi-Fi | it stays connected | LDO2_F_E1, LDO4_F |
| both USB-C ports empty: a USB 2 device (mouse or receiver, behind a hub) in the USB-A port | it works | LDO7_B |
| a USB stick in each USB-C port, in and out | it appears each time | |
| touchscreen, brightness keys | they work | |
| charger in, charger out | the battery icon follows | |
| one sleep of 2 minutes on battery, lid open; wake it with the power key | it sleeps and comes back, with Wi-Fi | all |

## 3a. The rail the first boot could not test (added after it, 5 minutes)

HP powers the SSD from LDO3_F, but in this tree only the two USB-C ports hold that rail. Linux keeps
those ports awake by default, so in the first boot the rail never went off while the laptop ran
(`regulator_summary`: three users, all USB-C). A power-saving tool that lets the ports sleep would
turn it off. LDO7_B is always on again: the USB-A port needs it, and nothing else says so to Linux.

`install` again (the device tree changed), boot the same entry on battery, unplug both USB-C ports,
**save your work**, then:

    sudo bash ~/test-board-v2.sh idle

It lets both ports sleep, reads the SSD three times over a minute and asks about the picture.
A freeze means LDO3_F must stay on too: hold the power key, start "Ubuntu on SSD", run `restore`.

## 4. Afterwards

    sudo bash ~/test-board-v2.sh restore

Then start "Ubuntu on SSD" as usual. Bring back `/var/log/glymur/board-v2-*.txt` and the notes.
If the entry does not start at all, "Ubuntu on SSD" still does; run `restore` there.
