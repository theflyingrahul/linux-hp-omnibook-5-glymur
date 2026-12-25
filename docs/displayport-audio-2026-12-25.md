# DisplayPort (HDMI) audio, 2026-12-25

The owner reports no sound over HDMI. This is not a fault in `-34`: the
sound path to the USB-C ports' DisplayPort controllers was left out
(`docs/external-display-2026-10-20.md`, "Not yet: DisplayPort audio") and
never added. This note is the evidence and the change list for the
Windows-side build. Nothing here is applied, built or tested yet.

## State on the laptop

Kernel `7.4.0-glymur-34`, test device tree, monitor on a hub's HDMI output:

| Layer | Found |
| --- | --- |
| Monitor | `DP-1` connected. Its EDID announces audio: LPCM, 2 channels, 48 kHz included, 16/20/24 bit |
| DP driver | `mdss_dp0` (`af54000`) and `mdss_dp1` (`af5c000`) each registered an `hdmi-audio-codec`, driver bound |
| Device tree | the `sound` node has WSA, VA and WCD links only; **no DisplayPort link** |
| ALSA card | PCMs 0 (`MultiMedia1`, playback) and 1 (`MultiMedia2`, capture); no `DISPLAY_PORT_RX_*` mixer, no `DP0 Jack` or `DP1 Jack` |
| Topology | the plain one (sha256 `dcb4ae9c...`), without DisplayPort streams or sinks |
| UCM | `Speaker` and `Mic` only |

No kernel code seems to be missing. The laptop's source copy (older base
`a47c4c5aa`; recheck in the `-34` tree) has:

- `sound/soc/qcom/x1e80100.c`, which binds `qcom,glymur-sndcard`, creates
  `DP<n> Jack` for a `DISPLAY_PORT_RX_<n>` link;
- `q6apm-lpass-dais.c`, which sets the DSP's `dp_idx` from the same number;
- `glymur.dtsi`, which gives `mdss_dp0` and `mdss_dp1`
  `#sound-dai-cells = <0>` (also in the running device tree);
- `dp_display.c`, which reports the jack only if the EDID has audio.

## Precedent

`linux-msm/audioreach-topology`, commit `592149f` (2026-11-27):

- `glymur/MAHUA-LENOVO-ThinkPad-T14s-Gen7.m4`, the file ours is based on:
  `MultiMedia3` for DP0, `MultiMedia4` for DP1, one stream per port;
- `glymur/GLYMUR-CRD.m4`: one dedicated stream per port as well.

Device-tree links: `displayport-<n>-dai-link` in
`x1e78100-lenovo-thinkpad-t14s.dtsi`. Srinivas Kandagatla's Glymur series in
linux-next also enables DisplayPort audio (`066500bcc1` on the Mahua T14s
Gen 7, `a22a0b50b1` on the CRD, `docs/upstream-check-2026-12-15.md`);
compare with it. UCM: `Qualcomm/x1e80100/T14s-HiFi.conf` has the
`HDMI0`/`HDMI1` devices. alsa-ucm-conf `master` has no T14s Gen 7 profile.

## Changes to make

### 1. Device tree

In `mahua-hp-omnibook-5-bf1xxx.dts`, in `sound`. DisplayPort is in the daily
tree, and the test tree inherits it. The minimal tree already disables
`sound`.

```dts
		displayport-0-dai-link {
			link-name = "DisplayPort0 Playback";

			cpu {
				sound-dai = <&q6apmbedai DISPLAY_PORT_RX_0>;
			};

			codec {
				sound-dai = <&mdss_dp0>;
			};

			platform {
				sound-dai = <&q6apm>;
			};
		};

		displayport-1-dai-link {
			link-name = "DisplayPort1 Playback";

			cpu {
				sound-dai = <&q6apmbedai DISPLAY_PORT_RX_1>;
			};

			codec {
				sound-dai = <&mdss_dp1>;
			};

			platform {
				sound-dai = <&q6apm>;
			};
		};
```

Side effect: the whole card, speakers included, now waits for the display
driver's codecs. If `mdss_dp0` or `mdss_dp1` does not bind, there is no sound.

### 2. Topology

In both `MAHUA-HP-OmniBook-5-16-bf1xxx.m4` and its `-speaker-eq` variant.
The T14s's instance IDs for the DP0 sink (`0x4006`, `0x6060`) belong to our
headset, so the sinks move. The IDs below are free in both files.

After the `MultiMedia2` stream:

```m4
dnl Playback MultiMedia3 - DP0
STREAM_SG_PCM_ADD(audioreach/subgraph-stream-vol-playback.m4, FRONTEND_DAI_MULTIMEDIA3,
	`S16_LE', 48000, 48000, 2, 2,
	0x00004002, 0x00004002, 0x00006030, `110000')
dnl Playback MultiMedia4 - DP1
STREAM_SG_PCM_ADD(audioreach/subgraph-stream-vol-playback.m4, FRONTEND_DAI_MULTIMEDIA4,
	`S16_LE', 48000, 48000, 2, 2,
	0x00004004, 0x00004004, 0x00006040, `110000')
```

After the last `DEVICE_SG_ADD`:

```m4
dnl DisplayPort 0 and 1 playback, as on MAHUA-LENOVO-ThinkPad-T14s-Gen7.m4
DEVICE_SG_ADD(audioreach/subgraph-device-display-port-playback.m4, `DISPLAY_PORT_RX_0', DISPLAY_PORT_RX_0,
	`S16_LE', 48000, 48000, 2, 2,
	LPAIF_INTF_TYPE_LPAIF, 0, 0, DATA_FORMAT_FIXED_POINT,
	0x00004007, 0x00004007, 0x00006070, `DISPLAY_PORT_RX_0')
DEVICE_SG_ADD(audioreach/subgraph-device-display-port-playback.m4, `DISPLAY_PORT_RX_1', DISPLAY_PORT_RX_1,
	`S16_LE', 48000, 48000, 2, 2,
	LPAIF_INTF_TYPE_LPAIF, 0, 0, DATA_FORMAT_FIXED_POINT,
	0x00004008, 0x00004008, 0x00006080, `DISPLAY_PORT_RX_1')
```

With the playback mixers and routes:

```m4
STREAM_DEVICE_PLAYBACK_MIXER(DISPLAY_PORT_RX_0, ``DISPLAY_PORT_RX_0'', ``MultiMedia3'')
STREAM_DEVICE_PLAYBACK_ROUTE(DISPLAY_PORT_RX_0, ``DISPLAY_PORT_RX_0 Audio Mixer'', ``MultiMedia3, stream2.logger1'')
STREAM_DEVICE_PLAYBACK_MIXER(DISPLAY_PORT_RX_1, ``DISPLAY_PORT_RX_1'', ``MultiMedia4'')
STREAM_DEVICE_PLAYBACK_ROUTE(DISPLAY_PORT_RX_1, ``DISPLAY_PORT_RX_1 Audio Mixer'', ``MultiMedia4, stream3.logger1'')
```

The PCM ID in the topology is the stream index, so DP0 should be `hw:0,2` and
DP1 `hw:0,3`; PCMs 0 and 1 stay as they are. `alsatplg` prints "undefined
source/sink widget" for the DSP's own streams (`VA_CODEC_DMA_TX_0 Capture`
and others); the installed topology gives the same messages. An unmodified
rebuild from that repository commit is byte-identical to the installed file.

### 3. UCM

In `ucm2/HP/OmniBook-5-16-bf1xxx/HiFi.conf`, and the same again as `HDMI1`
with `DISPLAY_PORT_RX_1`, `MultiMedia4`, PCM `,3`, `DP1 Jack` and "right
USB-C port". `DP-1` is the left port and `DP-2` the right one
(`docs/runbook-results-33-2026-12-24.md`).

```
SectionDevice."HDMI0" {
	Comment "HDMI / DisplayPort (left USB-C port)"

	EnableSequence [
		cset "name='DISPLAY_PORT_RX_0 Audio Mixer MultiMedia3' 1"
	]

	DisableSequence [
		cset "name='DISPLAY_PORT_RX_0 Audio Mixer MultiMedia3' 0"
	]

	Value {
		PlaybackChannels 2
		PlaybackPriority 200
		PlaybackPCM "hw:${CardId},2"
		JackControl "DP0 Jack"
	}
}
```

No `ConflictingDevice` is needed, because each output has its own stream.
The profile must still load with the older device trees (previous kernel),
which lack these controls: wrap each device in a UCM `If` with a
`ControlExists` condition on the jack, and check that with `alsaucm`.

Optional: WirePlumber names for `hw:MAHUAHPOmniBook,2` and `,3` in
`51-hp-omnibook-5-16-audio.conf`, like the two rules there.

### 4. Kit

Topology and UCM go in with `install-audio.sh`, the device tree with the
kernel package. Install both before the reboot.

## Test after the reboot

With the monitor connected and its volume up:

    aplay -l
    amixer -c0 contents | grep -A2 'DP[01] Jack'
    wpctl status
    speaker-test -D hw:0,2 -c 2 -r 48000 -F S16_LE -t sine -l 1

Expected: PCMs 2 and 3, `DP0 Jack` on, an HDMI sink in PipeWire. Stop
playback from PipeWire before `speaker-test`, or the PCM is busy. Then the
right port (`hw:0,3`), and unplug the cable **while sound is playing**: the
driver waits for the audio side to stop before it turns the clocks off, and
`audio comp timeout` or `CMD timeout` in the kernel log would be a fault.
Also recheck the speakers, the microphones and one suspend.

## Not known

- Whether HP's ADSP firmware accepts the DisplayPort sink module on this
  laptop. The T14s Gen 7 uses the same die, but its own firmware.
- Whether DSP index 0 and 1 match the left and right port here.
- More than two channels: the topology is stereo, as on the T14s.
