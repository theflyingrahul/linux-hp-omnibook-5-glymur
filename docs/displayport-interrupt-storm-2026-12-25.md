# DisplayPort Interrupt Storm After Unplugging a Hub, December 25, 2026

`7.4.0-glymur-34`. At 06:39:48 a USB-C hub with a monitor was unplugged. From
06:39:51 on, `dp_display_isr` of DP0 (`af54000`) ran about 70,000 times a
second on CPU 0, which kept about 4% of its speed, for the rest of the boot.
Seen once; nobody has tried to repeat it.

## Observed

- The interrupt is **"video ready"** (`DP_INTR_READY_FOR_VIDEO`): the handler
  logs `dp_video_ready` each time, 802 times in 10 ms, and returns "handled"
  (`captures/2026-12-25-k34/dp-storm-trace.txt`). The handler acknowledges it
  on every pass; it comes back.
- It is not "PLL unlocked", as `reports/power.md` there supposed: that branch
  of the handler does not call `complete()`, which the trace shows every time.
- DP0 is runtime-active with a usage count of 2, and no connector is connected.
  Its link and pixel clocks are off. DP1, never used with a monitor in this
  boot, is suspended with a count of 0.
- The one kernel message is `msm_dp_ctrl_push_idle: PUSH_IDLE pattern timedout`.

## Cause

Read in the source at the base of `-34` (`qcom-next-7.4-20261224.1`), not proved
by a test:

1. `msm_dp_bridge_detect()` takes a runtime PM reference and returns without
   giving it back while a sink is there, "so that it doesn't lose the state".
   It does this **also when the sink was known already**, although
   `msm_dp_hpd_plug_handle()` holds a reference for that. Each such call leaks
   one.
2. Unplugging gives back one reference in `msm_dp_hpd_unplug_handle()` and one
   in `msm_dp_display_unprepare()`. The leaked ones stay, so the controller
   never suspends.
3. Only `msm_dp_display_host_deinit()`, in runtime suspend, masks the
   interrupts. They stay enabled while link clock and PHY are off.
4. In that state "video ready" stays set and the acknowledgement does not clear
   it. Why (probably the missing link clock) is an inference.

A leak without a storm would still keep DP0 powered after an unplug.

## Fix (written and compiled on December 25, not booted)

`patches/kernel/upstream/qcom-next/0016`. The leak has three ways in, all read
in the source:

- `msm_dp_bridge_detect()` keeps a reference on every call that finds a sink,
  also one that was known already (step 1 above);
- `msm_dp_hpd_plug_handle()` returns early only if the sink is plugged **and**
  MST is active, so a second plug event of an ordinary monitor takes another
  reference. That check comes from the MST series in qcom-next, probably because
  detect can see an MST sink first and the handler still has to turn MST on;
  mainline returns for any known sink;
- if a known sink stops answering, detect clears `plugged`, and the unplug
  handler then returns without giving anything back.

The change first proposed here covered only the first. The patch notes in a new
flag whether the sink's reference is held, takes it once and gives it back on
unplug, also for a sink that no longer answered. Mainline and linux-next
(December 24 and 21) have the same code in detect; no posted fix was found.

**It also touches the internal panel.** Its unplug handler runs whenever the
display is disabled, so its controller (`af6c000`) can now suspend while the
screen is blank, where the leak used to keep it on. Resume is the path that
system sleep already uses, but a blank and wake has to be checked.

Masking `STATUS2` in `msm_dp_ctrl_off_link()`, as a second line of defence, is
left out until a test shows that it is needed.

## Test

Note `usage` in `/sys/devices/platform/soc@0/ae00000.*/af54000.*/power/` and
line `dp_display_isr` in `/proc/interrupts`: with the monitor connected, after
opening the display settings a few times (each may call detect), and after
unplugging. Expected without the fix: `usage` grows and does not return to 0.
With it: 0 and `suspended` a moment after unplugging, and the interrupt count
stands still. Then blank and wake the internal panel a few times, reading
`af6c000.*/power/runtime_status`; the picture has to come back at 24 bpp.

Until it is fixed: restart after unplugging a hub or dock with a monitor.
Whether plugging the monitor in again stops the storm is not tested.
