# For the Windows Side: Speaker Pops and CPU Speed, December 27, 2026

Read HP's Windows drivers to learn how they start and stop the amplifiers without a
pop, and compare with Linux. Logs: `captures/2026-12-27-k36-k37/`.

**Do not provoke a pop, on Windows or Linux** (the owner's decision): no loud starts,
no repeated opening of the speakers, no register writes to the amplifiers. Static
analysis and read-only queries are enough for all of this.

## What is known

- The owner heard several pops on `-37` while a test opened and closed the speakers
  about 60 times with digital silence, over 30 practice sleeps. The slider was at
  100 %, which is `PA Volume` 6, 0 dB, the cap.
- 30 more such rounds at 25 % were silent to the owner, and four openings at 25 %
  made no click in the microphones. **It is a bug at any volume all the same.**
- No amplifier or SoundWire error in the kernel log. Both speakers sound right since.
- Not known: whether a start, a stop, or the suspend with an open stream pops.

## What Linux does (`sound/soc/codecs/wsa884x.c`)

- **Start:** `POST_PMU` sets gain, delay (`DRE_CTL_0`) and current limits. The stream's
  start trigger then sets `DRE_CTL_1.CSR_GAIN_EN` = 1 and at once
  `PA_FSM_EN.GLOBAL_PA_EN` = 1.
- **Stop:** the trigger clears `CSR_GAIN_EN`, then `GLOBAL_PA_EN`, with **no wait**.
  The SoundWire ports, the WSA macro and the clocks go down after it.
- **Bus suspend:** the register cache is marked dirty and written back at resume.
- The mixer setup has the amplifier's compander on (`SpkrLeft/Right COMP Switch` 1) but
  the macro's off in its boot sequence (`WSA_COMP1/2 Switch` 0). Not known whether that
  pair is right. (`boards/hp-omnibook-5-16-bf1xxx/audio/ucm2/`)

Suspects, none proven: clocks or data stopping before the amplifier has ramped down;
the gain changing in one step; the amplifier starting before valid silence arrives; the
compander mismatch; the order in a suspend with an open stream.

## Speaker questions

In HP's pack: `qcaucd8480.sys` (contains `wsa884x_configure_pa_fsm`, `GetWSAData`,
`kundu_wsa_enable`), `QCASCD8480.sys` (SoundWire), `qcadcm8480` and the ACDB.

1. **Start:** the exact order and values of register writes from "stream opens" to
   "sound", with every wait: `PA_FSM_EN`, `PA_FSM_BYP*` (`D_UNMUTE` too), `DRE_CTL_0/1`,
   `GAIN_RAMPING_CTL/MIN`, `CDC_PATH_MODE`, `PDM_WD_CTL`.
2. **Stop and power down:** the same. Does it wait for the amplifier (a time, or a
   status such as `PA_FSM_STA`) before SoundWire ports, macro and clocks go off?
3. **Gain:** is it ramped, in what steps, and what is the full-volume value? Is
   `DRE_CTL_1` 0 (compander controls the gain), as on the Vivobook? This also answers
   step 4 of `docs/speaker-protection-2026-11-10.md`.
4. **Compander:** on or off, in the amplifier and in the macro?
5. **Idle:** how long do the amplifiers stay on after the last sound, and is silence
   played before they go off?
6. **Sleep with a stream open:** what is muted first, and in which driver?
7. **Initial register table** for WSA8840/8845/8845H, against `wsa884x_reg_init` in Linux.
8. **DSP:** the soft pause and "popless" modules' settings in the ACDB, and whether
   Linux' graph has a volume ramp at start and stop at all.

**Wanted:** a table "step, Windows, Linux", the binary's version and hash with function
addresses, and a draft patch for `-38`, marked untested. HP's files stay out of commits
except as `CLAUDE.md` allows; no long decompiled listings. How it will be tested on
Linux without risk needs the owner's agreement first.

## CPU speed questions

The firmware ignores the SCMI fast channel. Cores 0-5 follow the same request sent as a
message; cores 6-11 follow neither (`cpu-scmi/results.txt`).

1. Which driver sets the CPU speed on Windows, and how: SCMI, the CPUCP mailbox, or
   registers? Windows idles at 355 MHz, so it works there.
2. Does it write to `0x19980118` / `0x1a980118` and ring `0x1998011c` / `0x1a98011c`, and
   with which values? Is there an enabling step first?
3. What is different for the second cluster on Mahua?
4. In qcom-next and on the lists: does any Glymur or Mahua board report working speeds,
   measured and not only requested?
