# Audio, 2026-12-25 (kernel -34, test device tree, battery)

Read-only session: nothing played or recorded, no setting or installed file changed. Sources: linux-next
(next-20261221), qcom-next at the -34 base `8f886faff6c7`, Patchwork, audioreach-topology `592149f`, alsa-ucm-conf
master, Srinivas Kandagatla's work trees. "Inferred" marks my reading; the rest was seen in a file, log or register.

**Built on this laptop:** seven topology compiles (`m4`/`alsatplg`) in scratch, none installed, and one `dtc` dump of
the running device tree to text. No kernel, module or DTB. Scratch, lost at reboot:
`/tmp/claude-1000/s/848841956492/scratchpad/audio/` (topologies in `tp/`).

## 1. A speaker-protection topology IS published (corrects two documents)

`hardware-gaps-2026-12-25.md` ("none is published") and `speaker-protection-2026-11-10.md` are out of date. The v6
cover letter links three trees, branch `glymur`, under `github.com/Srinivas-Kandagatla/`:
- `audioreach-topology` `b94d118` (2026-10-23): T14s Gen 7 with protection (SP) and feedback (SP_VI), 2 speakers;
  it compiles here;
- `alsa-ucm-conf` `3bb58a6`: T14s profile with V/I sense, headset, DisplayPort;
- `linux` (2026-12-16): v6 plus unposted SoundWire fixes.

**Do not load that topology here unchanged.** Its records against HP's (`acdb-extract.py`, subgraph `0xB0000001`,
instances `0x411a` and `0x4121`):

| Record | T14s file | HP |
| --- | --- | --- |
| `0x08001532` maximum excursion | **0.45 / 0.60 mm** | **0.38 / 0.38 mm** |
| same, coil temperature target | 90 / 90 C | 90 / 90 C |
| `0x080011e8` static config, bits | 24 | 16 |
| SP records | 17 | 19 (also `0x08001aeb`, `0x08001aec`) |
| SP_VI records | 9 | 10 (`0x08001ae9`, `0x08001aea` instead of `0x08001384`) |

Its limits let the cones travel further than HP allows. The 17 SP records have the same IDs and sizes in both sets,
so HP's values can replace them. The T14s file leaves HP's two extra SP records out on purpose; start the same way.

## 2. Speaker protection: state and safest order

- Latest is **v6, 2026-12-16, 25 patches**, not merged. An automatic review raises several "High" points (a possible
  deadlock when the DSP callback reads the temperature; T0 stored as 0 C if unreadable). On 2026-12-18 the author
  said a SoundWire fix for the V/I ports is still to be posted (probably work tree `ab8bdbc65760`).
- v6 does not touch `snd_soc_limit_volume`: **the volume cap stays**, so the series alone makes nothing louder.
- T14s part (patch 24): speakers get `#sound-dai-cells = <1>`; the WSA link's codecs become `<&left_spkr 0>,
  <&right_spkr 0>, <&swr0 0>, <&lpass_wsamacro 0>, <&left_spkr 1>, <&right_spkr 1>, <&swr0 12>, <&swr0 13>,
  <&lpass_wsamacro 2>`. Our speakers have the same port mapping, and the bus and macro DAIs exist here (inferred: it fits).
- That link has 9 codec DAIs; the -34 base allows 8 (`MAX_DEFAULT_CH_MAP_SIZE`), so patch 1 is required.
- Trial apply to the -34 base files: 11 of 25 apply. 1, 4, 11-16 and 19-24 do not; some only because an earlier
  one failed. Two of these (23, 24) are for other boards.
- "Speaker Protection R0T0" is writable: R0 in ohms x 2^24, T0 in degrees x 64. HP's factory values (7.197 / 7.299
  ohm, 25.0 C) are in range. Inferred: a boot service can set them from the UEFI variable without a calibration run.
- UCM trap: `SpeakerSeq.conf` turns `VISENSE Switch` off at every speaker enable, leaving protection blind.
  `3bb58a6` fixes it for the T14s. PR 930 adds the V/I files, but its profiles do not use them.
- Our speaker filter (MSIIR) has module ID `0x6053`, also used in the SP subgraph: move it when merging.

Order (cap on until the last step):
1. v6 plus `ab8bdbc65760`, test tree only, **present topology**. Check the speakers still work.
2. Topology with SP and SP_VI, HP's records, V/I sense on. Check both channels report.
3. Set R0/T0 from the UEFI variable; run one calibration and compare with 7.197 / 7.299 ohm.
4. Quiet tone, then a topology with a low temperature target, to see it limit.
5. Establish HP's amplifier gain staging (unknown), then lift the cap for this card only.

## 3. DisplayPort/HDMI audio: the plan holds; four additions

| Plan item | Result |
| --- | --- |
| Device-tree links | same as the T14s Gen 7 in linux-next; both DP nodes have `#sound-dai-cells = <0>` in the running tree |
| "recheck in the -34 tree" | done: `x1e80100.c` makes `DP<n> Jack`; `q6apm-lpass-dais.c` equals linux-next |
| Instance IDs | **no collision** in either variant: subgraph, container and module IDs all unique |
| Topology | both variants compile; ours unmodified equals the installed file, `dcb4ae9c...` |
| `If` with `ControlExists` | works: `alsaucm` with a scratch profile kept the existing jack's device, dropped `DP0 Jack`'s |

To add or change:
- **Mono fails:** `sound/core/pcm_drm_eld.c` offers 1 channel, which HDMI cannot carry (`Not able to map channels to
  speakers (-22)`). Unfixed in -34 and linux-next; one-line fix in the work tree, `125053b2e50d`. Mostly hits `aplay`.
- **Condition text:** `Control "iface=CARD,name='DP0 Jack'"`; the jack is a CARD control, not a mixer one.
- **Give the headset its own streams in the same build** by taking the T14s IDs whole (`MultiMedia5`/`6`; headset at
  `0x4011/0x6110` and `0x4012/0x6120`; DP at `0x4006/0x6060` and `0x4007/0x6070`). PCMs 0-3 stay as planned and UCM
  PR 930's `T14sGen7-HiFi.conf` then fits. That layout also compiles with HP's speaker filter added, with no ID
  collision (`tp/merged-eq.m4`). PR 881 is a second T14s profile; both are open.
- **Behaviour:** HDMI has priority 200, speakers 100, so sound will probably move to a monitor when plugged in.

Unknown: whether HP's ADSP firmware accepts the DP sink, and whether index 0/1 match left/right.

## 4. Headset

- **-34 already has part of the jack patch:** `set_jack`, the re-arm step, `DEVICE_DET = 3`. It **lacks
  `interrupt_callback`**, which clears the latched `SDCA_CASCADE` bit, and the "unplugged" entry of the mode table. So
  "needs porting" in `not-wired-up-2026-12-25.md` means two small pieces, not the series.
- The posted text describes our fault: interrupt registers 0, `DP0_INT` stuck at `0x08`, `MAX_RETRY on alert read`.
  v1 is under review and the hooks will be redesigned, so expect a v2.
- Multi-master is in linux-next; -34 has an equivalent, with the superframe period and channel masks. Inferred:
  switching drivers will probably not cure the left/right swap by itself.
- Microphone: the T14s feeds `vdd-mic-bias` from `vreg_bob1_e0`; ours has no supply ("using dummy regulator"). HP's
  ACPI does not evidence the rail, so it is only a candidate for the white noise.
- This boot: nothing plugged in, no `MAX_RETRY`, `GE 35 Detected Mode` 0.

## 5. "7630000.soundwire: link failed to disconnect"

Seen: 2 lines this boot (10.9 and 16.5 s), 2 on the previous one, 2 and 16 on two -33 boots; never the speaker bus.
The bus's 9.7 s of active time fits just two active periods, so probably **every** suspend of it fails.

Likely cause (inferred, not proved): `ClockStopNow` is a SoundWire **broadcast**. The driver's own comment says that on a
paired master broadcasts never complete "and peripherals do not act on it"; it works around that for frame control
only. The stop times out as `-ENODATA`, which suspend ignores; the link runs on and its clock is gated anyway.
linux-next has the same gap.

Harm: none seen. A risk remains for the first headset sound after idle. Next: in a test build, send the stop command per
device on the paired master; if the line goes away, report it upstream.

Other audio lines this boot look harmless: `swrm_wait_for_frame_gen_enabled` on `6a80000` (the dependent bus), `Unsorted
reg_defaults`, `no matching ACPI device`, `SWFT not available`, `card binding deferred`. No bus clash or parity error.
`spa.alsa: poll fd error/hangup` at 06:39:48 came as a USB hub with a DAC was unplugged.

## 6. PipeWire and power

- PipeWire 1.6.8: one sink (Internal Speakers), one source (Microphone Array, muted), 48 kHz only, quantum 1024. No
  xrun logged in this or the last three boots (PipeWire may not log all of them).
- Volume 1.00 with the hardware at its cap (PA 6/6, digital 81/81): **100% already is the cap.**
- **Everything sleeps when idle:** PCMs closed, SoundWire buses, codecs and macros suspended, LPASS clocks at 0, and the
  ADSP asleep for a whole 20 s sample. No power to save here.

## 7. Build steps

1. Device tree (Windows side): add the plan's two `displayport-*-dai-link` nodes to `mahua-hp-omnibook-5-bf1xxx.dts`.
2. Kernel (Windows side): add `125053b2e50d`; add `wcd9378_sdca_interrupt_callback()` with its hook in `wcd9378-sdw.c`
   and the mode-0 table change (Patchwork series 1232978, patch 2); try the per-device `ClockStopNow`. New suffix.
3. Topology (either side), with audioreach-topology `592149f12d16` as `$ART`, from the board's `audio/` folder:
   `m4 -I . -I $ART NAME.m4 > NAME.conf`, then `alsatplg -c NAME.conf -o NAME-tplg.bin`. "undefined source/sink
   widget" lines are normal. My sha256: unmodified `dcb4ae9c...`; plan's IDs `08e9d1a5...` (plain), `94cb8a95...`
   (speaker-eq); T14s IDs `0026e687...` (plain), `5e6ddcaf...` (speaker-eq).
4. UCM: `HDMI0`/`HDMI1` in `If` blocks as above. Refresh the kit's `SHA256SUMS`, run `install-audio.sh`, reboot.
5. Speaker protection step 1 goes in a later build of its own.
