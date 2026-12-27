# The audio DSP stall: what is stuck, December 27, 2026

Looked at live on `-38`, boot `41b476ff`, while the DSP did not answer (first at 639.5 s, after
a volume change). How it came to that: `docs/runbook-results-38-2026-12-27.md`, part 3.
Logs, the decoded log of the DSP and the scripts: `captures/2026-12-27-k38/dsp-stall/`. The memory
dump (60,813,447 bytes, sha256 `fabc63ee6c2ee9de…`) holds HP's firmware and stays on the laptop.

## Seen

| Question | Answer | How |
| --- | --- | --- |
| Did the DSP crash? | No | state `running`; no fatal, watchdog or stop interrupt |
| Is its system alive? | **Yes: 11 of 11 services answer an empty request in 0.1 to 0.2 ms**, 10 with a proper error | QMI over QRTR, node 5 |
| What is dead? | the audio software: both the graph manager (APM) and the clock manager (PRM) | `CMD timeout` for both |
| Is it asleep? | No. It last woke at 634.048 s and has not slept since, for more than 200 s; before that it slept 136 times | `qcom_stats/adsp`, 19.2 MHz counter |
| When did it get stuck? | about 0.3 s after that wake: the unanswered `GRAPH_START` was sent at about 634.4 s; opening and preparing the graph just before was answered | 5 s before the time-out |

So it is **one part of the DSP that stops answering**, in the protection domain
`msm/adsp/audio_pd`. That the DSP stays awake says little: the opened stream holds a request for
40 us of latency, as it should.

## What it means

- **Restarting only this domain is refused.** The DSP's service registry (QMI service 66) takes
  such a request, which is what `pdr_restart_pd()` sends. Sent by hand in the stalled state,
  with all sound programs stopped: result 1, error `0x45`, "disabled". HP's firmware does not
  allow it, so the audio drivers cannot use it either.
- **Restarting the whole DSP works, but Linux does not recover the sound.** See below.
- The kernel sends graph commands one at a time (one lock in `q6apm`), but a graph's settings go
  under another lock and can overlap with them.

## Restarting the whole DSP in the stalled state

`remoteproc`'s `crash` file, with `coredump` enabled and all sound programs stopped: the DSP was
stopped, dumped (60 MB) and up again within 1.4 s. The laptop kept running and the sound card came
back. **No stream opened, though:** the LPASS pin controller still held clocks of the clock
driver from before (`failed to enable clk ..., error -6`), so everything behind it refused.

Unbinding and binding the LPASS drivers by hand to renew them **reset the laptop**, at the first
SoundWire controller (`6c80000`), right after the card. Do not repeat it. Probably a register
access with the audio clocks off; there is no message.

## What the DSP's own logs say

HP's firmware keeps its log texts, and the file's program headers give the addresses, so the
internal logs (ULog) in the dump can be read. Around the stall, in kernel time:

| Time, s | In the DSP |
| --- | --- |
| 634.046 to 634.048 | eight commands within 2.3 ms; the client `AUD_ab400000`, taken to be the graph manager, asks for processing power at each |
| 634.0487 | the stream's own request for 40 us of latency |
| 634.0925 | the graph manager gives its request back, 44 ms after the last command |
| 634.09268 | its last bus request completes. **No audio entry after this** |
| about 634.34 | Linux sends `GRAPH_START`. **No request for processing power, so the manager never began with it** |

- **It does not wait for a clock, power or bus request:** the last one of each was completed.
  That was the first guess and is wrong for this stall.
- Either the command did not get from the message layer (GLINK, GPR) to the manager, or the
  manager stopped just after giving its request back. PRM, a separate service, went silent too,
  which speaks for the message layer. **Not proven.** The dump holds no message packets.

## Next

1. **Record the messages:** the kernel's `qcom_glink` trace events show whether the DSP takes
   each command (`rx_done`). Left on in a small ring buffer, the next stall decides between the
   two.
2. Reproduce it **without the speakers**: open and close the headphone and microphone streams
   with pauses of 40 to 300 ms, the time at which the manager gives its request back.
3. The same loop on `-37`, to see whether `-38` made it worse.
4. For a recovery without restarting the laptop: the LPASS drivers must take their clocks anew
   after a DSP restart.
