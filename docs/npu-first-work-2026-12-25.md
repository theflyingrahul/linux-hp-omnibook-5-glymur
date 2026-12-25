# NPU: A Language Model Runs on It, December 25, 2026

`7.4.0-glymur-34`, test device tree, CDSP firmware as on `-21`
(`CDSP.HT.3.3-00304-GLYMUR`), Ubuntu's FastRPC 1.0.6-2, `check-npu-run.sh`.

## Result

**With a patched FastRPC library and 64-bit DMA off, llama.cpp runs on the NPU**
(`npu-run-20261225T064404.txt`): `ADD` 121 of 121, `MUL_MAT` 83 of 83 and
`SOFT_MAX` 237 of 237 equal to the CPU within the test's tolerance. Qwen3 0.6B
in 4 bits, tokens a second:

| | CPU | NPU |
| --- | --- | --- |
| Reading (256 tokens) | 112 | 11033 |
| Writing (32 tokens) | 26 | 211 |

- **The text needs a closer look.** Both answer "Paris" and begin alike. Then
  the CPU repeats a whole sentence and the NPU falls into "of the country of
  the country". Small rounding differences can do that to a small model without
  sampling, but so can a loss of accuracy. Not decided yet.
- The CPU's writing speed looks low for this chip, so the ratio may flatter the
  NPU. Threads and build were not tuned.
- NPU sensor 45 degrees C afterwards. No crash of either DSP.

The runs before it, in order:

| Test | Result |
| --- | --- |
| Unsigned process on the CDSP | works |
| Our own module (`glymur-npu-probe`) | loads in 57 ms; 1000 of 1000 calls right, 315 us each |
| Vector unit: `a * b + a` over 65536 floats, IEEE and qf32 | every value equal to the CPU's |
| Local memory (VTCM) | 8 MiB reserved |
| Matrix unit (HMX) lock from our module | **refused, `0x4`**; not explained |
| llama.cpp's Hexagon backend | hangs with Ubuntu's library; **runs with a patched one** (below) |

The first two runs failed before any of this (next section).

## The configuration folder

Every module failed to load with `0x8000044f`. FastRPC could not find HP's
`fastrpc_shell_unsigned_3`: Ubuntu's library reads `/usr/share/hexagon-dsp`,
`setup-npu.sh` had written the configuration to `/usr/share/qcom` only. It now
writes both; `sudo bash setup-npu.sh --config` does only that, offline. A
configuration file must not be a link: the library skips those.

## llama.cpp: the queue

- llama.cpp hands its work over through a queue in shared memory (`dspqueue`).
  The NPU never takes the first packet out.
- Not the reason: the matrix unit (`GGML_HEXAGON_NHMX=0`), the number of vector
  units, the power mode, DMA64, polling. All hang the same way.
- The refused call `method 3 ... 0x80000414` is harmless: the library tries a
  wrong version first, on purpose.
- The DSP logs `Queue Monitor supported. Importing Queue ... requires
  packet_callback`.

This is qualcomm/fastrpc issue 377, open, reported on an ASUS X2 Elite laptop
with the same firmware version. According to it, in Queue Monitor mode the DSP
takes packets out only while the CPU makes one more call (`dspqueue_rpc`
method 9), which the Linux library does not have. Three people there report
llama.cpp running after a small change to the library; no kernel change is
needed. Qualcomm's answer there is newer DSP firmware without the mode, which
needs an HP signature here.

### With the patch

`0003-dspqueue-add-Queue-Monitor-support-for-newer-CDSP-fi.patch` from
`n1c0la84/book4-edge-linux`, on FastRPC `a56e9d4`, built with
`--with-config-base-dir=/usr/share/hexagon-dsp`. It adds methods 9 and 10 and a
thread for each queue, in the queue code only. The library is a private copy in
`~/glymur-npu/rpc`; Ubuntu's own is unchanged. `test-backend-ops` compares with
the CPU:

| Operation | Right | Wrong | |
| --- | --- | --- | --- |
| `SOFT_MAX` | 237 of 237 | 0 | |
| `MUL_MAT`, `q4_0` by `f32` | 83 of 83 | 0 | |
| `ADD` | 108 | 0 | then the program aborted |

`ADD` stopped when the library refused a memory mapping:
`fastrpc_mmap failed ... flags 0x12`, error `0xe`.

### The language model

Qwen3 0.6B in 4 bits (`npu-run-20261225T064242.txt`). On the CPU: 119 tokens a
second read, 25 written, right answer. On the NPU the same refused mapping
stopped it (368 MB, flag `0x12`), so **there is no speed or text from the NPU
yet**.

`0x12` is `FASTRPC_MAP_FD_DELAYED_EXTENDED`, new in FastRPC 1.0.10. llama.cpp
uses it only with 64-bit DMA, its default on v81. `GGML_HEXAGON_DMA64=0` avoids
it, for about 3.5 GB per session. `check-npu-run.sh` sets that with
`NPU_RPC=1`, and the next run passed (top).

## Next

1. Accuracy: perplexity of the same model on CPU and NPU over a longer text, and
   a larger model.
2. The queue patch on FastRPC 1.0.10, for models above 3.5 GB. It applies, but
   1.0.10 keeps its queues in a hash table where the patch reads an array, so it
   needs a small change. Whether the kernel driver accepts these mappings is
   also open.
3. The matrix unit lock in our own module.
