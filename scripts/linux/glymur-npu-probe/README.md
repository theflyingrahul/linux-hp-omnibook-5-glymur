# glymur-npu-probe

A tiny module for the compute DSP (the NPU, Hexagon v81) and a Linux program
that loads it into an unsigned process and calls it. `check-npu-run.sh` runs
it after llama.cpp. Output, line by line:

- whether FastRPC accepts an unsigned process, and the module;
- 1000 echoes, each checked, with the time per call;
- the state: vector units, bytes of VTCM, the result of asking for 1 MiB of it
  with the matrix unit, the result of locking that unit (0 is good), the core
  clock in MHz (0: not measured), and the version it was built for;
- `a * b + a` over 65536 floats, with the IEEE vector instructions and with
  the qf32 ones, compared with the CPU, and how many results differ between
  the two.

| File | |
| --- | --- |
| `npu_probe_dsp.c` | the module, `libnpu_probe.so` |
| `npu_probe_host.c` | the Linux program, `npu-probe` |
| `sim_test.c` | calls the module as the DSP's loader does, on `hexagon-sim` |
| `build.sh` | builds the module and runs the simulator test |

`build.sh` runs in the toolchain image that llama.cpp names in
`ggml/src/ggml-hexagon/toolchain.json`:

    docker run --rm -v "$PWD:/w" -w /w IMAGE bash build.sh out

The program is built on ARM with FastRPC's `remote.h`:

    gcc -O2 -ffp-contract=off -I<fastrpc>/inc -o npu-probe npu_probe_host.c -ldl -lm

## Entry point

The loader (FastRPC's `mod_table.c`) treats a module opened with `_modver=1.0`
as `int (*)(remote_handle64, uint32_t, remote_arg *)`. It calls method 0 to
open it, which must return a handle, and method 1 to close it, so a module's
own methods start at 2. A 32-bit handle shifts every argument by a register.

The functions the module needs come from HP's `fastrpc_shell_unsigned_3`; all
twelve are in its symbol table.
