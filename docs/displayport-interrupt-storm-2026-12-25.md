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

## Proposed change (not built, not tested)

```diff
--- a/drivers/gpu/drm/msm/dp/dp_display.c
+++ b/drivers/gpu/drm/msm/dp/dp_display.c
@@ msm_dp_bridge_detect()
 	guard(mutex)(&priv->plugged_lock);
+	was_plugged = priv->plugged;
@@ end:
 	/*
 	 * If we detected the DPRX, leave the controller on so that it doesn't
-	 * lose the state.
+	 * lose the state. One reference is enough: drop this one if the sink
+	 * was known already.
 	 */
 	if (!priv->plugged) {
 		...
 		pm_runtime_put_sync(&dp->pdev->dev);
+	} else if (was_plugged) {
+		pm_runtime_put_sync(&dp->pdev->dev);
 	}
```

Check at the same time: a sink that was known and then fails to answer sets
`plugged` to false and gives back only the reference of this call, so the one of
the plug handler leaks too. As a second line of defence, mask `STATUS2` in
`msm_dp_ctrl_off_link()`. Compare with drm-msm and with the posted series
182542 ("power down the sink before turning off the link") first.

## Test

Note `usage` in `/sys/devices/platform/soc@0/ae00000.*/af54000.*/power/` and
line `dp_display_isr` in `/proc/interrupts`: with the monitor connected, after
opening the display settings a few times (each may call detect), and after
unplugging. Expected without the fix: `usage` grows and does not return to 0.

Until it is fixed: restart after unplugging a hub or dock with a monitor.
Whether plugging the monitor in again stops the storm is not tested.
