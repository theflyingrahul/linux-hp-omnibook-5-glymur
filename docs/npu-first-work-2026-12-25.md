# NPU: A Language Model Runs on It, December 25, 2026

`7.4.0-glymur-34`, test device tree, CDSP firmware as on `-21`
(`CDSP.HT.3.3-00304-GLYMUR`), Ubuntu's FastRPC 1.0.6-2, `check-npu-run.sh`.

## Result

**With a patched FastRPC library and 64-bit DMA off, llama.cpp runs on the NPU**
(`npu-run-20261225T064404.txt`): `ADD` 121 of 121, `MUL_MAT` 83 of 83 and
`SOFT_MAX` 237 of 237 equal to the CPU within the test's tolerance. Qwen3 0.6B
in 4 bits, tokens a second:

| | CPU, 6 threads on CPUs 6-11 | NPU, default | NPU, accurate mode |
| --- | --- | --- | --- |
| Reading (256 tokens) | 1277 | 11033 | 9526 |
| Writing (32 tokens) | 195 | 211 | 210 |

So the NPU reads about 7 to 9 times as fast as the CPU and writes at about the
same speed.

- **Repeated in a boot without the interrupt storm** (`-34`, daily tree): NPU,
  accurate mode, 9799 read and 209 written; CPU with 12 threads 1463 and 206.
  So about 7 times as fast in reading and the same in writing.
- `test-34.sh` reported "hung" at 07:38: it ran with Ubuntu's FastRPC library.
  It now takes the patched one if it is installed.
- The text of the default mode drifts into a loop: accuracy, next section.
- **The CPU numbers of that run are wrong.** Since 06:39:51 an interrupt storm
  (`dp_display_isr`, about 70,000 a second, after a USB-C hub with a monitor was
  unplugged) had taken nearly all of CPU 0, and llama.cpp's threads wait for the
  slowest one. The corrected numbers are in the table. The NPU runs shared that
  boot and may be slowed too; repeat both after a reboot.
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

## Accuracy: a setting

Perplexity of Qwen3 0.6B over 8 pieces of 512 tokens of the GPL text (lower is
better; NPU runs repeat exactly) and tokens a second:

| Mode | Perplexity | Read | Write |
| --- | --- | --- | --- |
| CPU (CPUs 6-11) | 14.45 | 1277 | 195 |
| NPU, default (8-bit weights and activations) | 15.33 | 11007 | 201 |
| **NPU, `GGML_HEXAGON_MM_FWHT=2`** | **14.33** | **9526** | **210** |
| `MM_FWHT=2`, `OPLOWER=0` | 14.52 | 8144 | 204 |
| 16-bit float matrices (`MM_SELECT=2`) | 14.51 | 8813 | 204 |
| matrix unit off (`NHMX=0`) | 14.46 | 666 | 210 |

The accurate mode fails 44 of 83 `MUL_MAT` and 4 of 121 `ADD` comparisons that
the default passes: errors of 0.0006 to 0.0031 against a limit of 0.0005. It
spreads the rounding over all values, which costs a little everywhere and avoids
large errors in single ones. `check-npu-run.sh` therefore compares the
operations in the default mode and runs the model in this one.

llama.cpp documents the default as tuned for speed. `check-npu-run.sh` now uses
`MM_FWHT=2`, whose text also does not loop. One small model and one text: not a
general proof.

Comparison with the CPU, operation by operation, in the default mode:

- `MUL_MAT` and relatives, stopped by a time limit: 2519 right, 120 beyond the
  tolerance, all with weights in `q8_0`, `q6_K` or `f8_e4m3`; the errors are
  0.001 to 0.005 against a limit of 0.0005. Whether another mode passes is not
  tested.
- 25 other operations ran, none wrong (`ARGSORT`, `GET_ROWS` and `ROPE` not to
  the end). `MEAN` and `GROUP_NORM` are not supported. Attention, convolution
  and activation functions were not reached.
- **Splitting a model between NPU and CPU gives garbage:** with 14 or 28 layers
  on the NPU (`-ngl`) the perplexity is in the thousands. With all of them it is
  right. Cause unknown; use `-ngl 99` only.

llama.cpp powers the matrix unit on (`HAP_power_set_HMX_v2`) before it uses it;
our own module does not, which probably explains its refused lock (`0x4`).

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

Qwen3 0.6B in 4 bits (`npu-run-20261225T064242.txt`). On the CPU the
answer was right (its speed was spoiled by the interrupt storm above). On the NPU the same refused mapping
stopped it (368 MB, flag `0x12`), so this run gave no speed or text from the
NPU. The next one did.

`0x12` is `FASTRPC_MAP_FD_DELAYED_EXTENDED`, new in FastRPC 1.0.10. llama.cpp
uses it only with 64-bit DMA, its default on v81. `GGML_HEXAGON_DMA64=0` avoids
it, for about 3.5 GB per session. `check-npu-run.sh` sets that with
`NPU_RPC=1`, and the next run passed (top).

## Next

1. A larger model, and the garbage with a split model.
2. Models above 3.5 GB. **Built on December 25, not run yet:** FastRPC at its
   newest commit (`cee3789f0d`, after 1.0.10) with the queue patch in the newer
   form its author ships since November 30, which fits the hash table without a
   change (`scripts/linux/build-fastrpc-npu.sh`). It has the extended mappings
   that the old build refused, and every function llama.cpp's library looks up.
   Test: `sudo NPU_RPC=new bash check-npu-run.sh`, then the same with
   `GGML_HEXAGON_DMA64=1`. Whether the kernel driver accepts these mappings is
   still open. The llama.cpp of the kit (`b3c478156`) is already newer than the
   last change to its Hexagon backend (December 23).
3. Power the matrix unit on in our own module, then lock it.
