# EE200 FPGA Frequency Mixer v4 — implementation records

This archive includes the September 2026 implementation reports, board-specific XDC, bitstream, and end-to-end cocotb result. The older status text below describes the initial development environment, before those artifacts were produced. The final implementation report records +0.243 ns WNS and +0.034 ns WHS at 100 MHz. Python reference and fixed-point metrics are in results/metrics.json. The recorded RTL test checks all 4,096 pixels with a tolerance of one grayscale level. The bitstream and hardware-output image are included; no new hardware test was run during this repository update.

---

# EE200 FPGA Frequency-Domain Image Mixer

A hardware continuation of the IITK EE200 frequency-domain image-mixing project. The original Python notebook combines low spatial frequencies from one image with high spatial frequencies from another. This repository preserves that algorithm and implements a fixed-point 64x64 accelerator in SystemVerilog for a Xilinx Spartan-7 XC7S50CSGA324-1.

## What is implemented

- Original EE200 repository preserved under `original/`.
- NumPy floating-point golden model.
- Bit-accurate fixed-point 64-point radix-2 FFT/IFFT model.
- Custom iterative SystemVerilog FFT/IFFT core; no vendor FFT IP.
- 2-D row/column transform controller with reusable complex frame buffers.
- Hardware-equivalent ideal radial LPF/HPF spectral fusion without `fftshift` memory movement.
- End-to-end inverse transform and 8-bit output clipping.
- cocotb unit test for FFT and full accelerator regression.
- UART RX/TX and a board-facing command wrapper.
- Python serial host tool.
- Vivado synthesis/implementation scripts for XC7S50CSGA324-1.

## Verified software result

For the original Cat/Dog images resized to 64x64, the bit-accurate fixed-point model differs from the rounded/clipped floating-point EE200 reference by at most **1 grayscale level** and gives **50.91 dB PSNR**.

Generated examples are in `results/`.

## Repository layout

```text
model/          floating and bit-accurate reference models
rtl/            FFT, RAM, 2-D accelerator, UART
verification/   cocotb tests + deterministic vectors
host/           PC-to-FPGA UART demo
scripts/        vector generation and Vivado Tcl
constraints/    board XDC template
results/        generated images, metrics, future Vivado reports
docs/           architecture, verification, protocol
original/       untouched source EE200 project
```

## Run the models

```bash
python -m pip install -r requirements.txt
./scripts/run_models.sh
```

## RTL simulation

With cocotb and Icarus Verilog installed:

```bash
cd verification
make                     # fft64 core
make TEST=top             # complete 64x64 accelerator
```

## Vivado synthesis

```bash
vivado -mode batch -source scripts/synth_core.tcl
```

This synthesizes the accelerator core for `xc7s50csga324-1` and writes utilization/timing reports to `results/`.

For a physical board demo, first replace the placeholder package pins in `constraints/board.xdc` using the exact board schematic/master XDC, then:

```bash
vivado -mode batch -source scripts/impl_uart.tcl
```

Never guess FPGA package pins.

## Host demo

After programming the FPGA:

```bash
python host/send_images.py /dev/ttyUSB0 \
  'original/EE200 Summer project/cat_gray.jpg' \
  'original/EE200 Summer project/dog_gray.jpg'
```

## Historical pre-benchmark status

The following status descriptions predate the December 2026 benchmark extension; see the current results in [docs/BENCHMARK.md](docs/BENCHMARK.md).

The mathematical and fixed-point models have been executed successfully in this environment. HDL simulator and Vivado were unavailable here, so RTL simulation, synthesis, place-and-route, timing closure, resource utilization, and physical-board behavior remain **to be validated on an HDL/Vivado installation**. The repository includes the tests and scripts needed to do that; do not put fabricated Fmax/resource numbers on a resume.

## Historical verification status matrix

| Layer | Status | Reproducible command |
|---|---|---|
| Original notebook equation vs unshifted hardware equation | PASS | `PYTHONPATH=model python scripts/audit_software.py` |
| Floating-point NumPy reference | PASS | `./scripts/run_models.sh` |
| Fixed-point 64-point FFT/IFFT model | PASS | `python verification/test_fixed_model.py` |
| 200 randomized FFT round trips | PASS | `PYTHONPATH=model python scripts/audit_software.py` |
| Cat/Dog 64x64 image mix | PASS: 50.9119 dB PSNR, max error 1 pixel level | same audit command |
| 25 randomized image mixes | PASS: max error 1 pixel level | same audit command |
| RTL constants vs Python model | PASS (static consistency only) | `PYTHONPATH=model python scripts/check_rtl_consistency.py` |
| SystemVerilog compilation | NOT RUN in build environment | install Icarus/Verilator, then `cd verification && make` |
| FFT RTL cocotb regression | NOT RUN in build environment | `cd verification && make` |
| Full 2-D RTL cocotb regression | NOT RUN in build environment | `cd verification && make TEST=top` |
| Vivado synthesis/P&R | NOT RUN in build environment | `vivado -mode batch -source scripts/synth_core.tcl` |
| Physical Spartan-7 board | NOT RUN | board-specific XDC + `scripts/impl_uart.tcl` |

The files `results/audit.json` and `results/AUDIT.md` contain the reproducible software audit. The project should not be described as FPGA-validated until the last four rows have actually passed on a machine with an HDL simulator and Vivado.

## v3 timing fix

The FFT butterfly has been split into explicit registered stages:

`address/twiddle -> operand-read -> DSP multiply -> complex accumulate -> fixed-point scale -> butterfly writeback`

This directly addresses the previous 18.502 ns critical path and Vivado's recommendation to add pipeline registers after the wide multipliers. Functional I/O is unchanged; therefore the same cocotb golden-model tests must still pass.

Validation order:

```bash
cd verification
make clean && rm -rf sim_build
make
make clean && rm -rf sim_build
make TEST=top

cd ..
vivado -mode batch -source scripts/synth_core_timing.tcl
```

Success criteria: both cocotb tests PASS and synthesis WNS is >= 0 ns at the 10 ns (100 MHz) clock. If WNS remains negative, inspect `results/critical_paths_v3.txt` before further changes.

## Benchmark extension (December 2026)

## Post-route benchmark (December 2026)

Both instrumented builds achieved internal timing closure at 100 MHz on
XC7S50CSGA324-1 in Vivado 2026.1.

| Metric | Baseline (OPT_BITREV=0) | Optimized (OPT_BITREV=1) |
|---|---:|---:|
| Total LUTs | 27,570 | 14,656 |
| FFT engine LUTs | 26,877 | 14,079 |
| FFs | 5,729 | 5,293 |
| RAMB36 | 24 | 24 |
| DSP48E1 | 8 | 8 |
| Setup WNS (ns) | +0.138 | +1.029 |
| Setup TNS (ns) | 0 | 0 |
| Cycles/frame (RTL simulation) | 587,404 | 562,444 |
| Compute FPS at 100 MHz | 170.24 | 177.80 |

The optimized build saves 12,914 LUTs (46.84%) and 24,960 cycles (4.25%).
The FFT engine accounts for 12,798 of the net LUT savings; the critical
path moves from FFT FSM control to the mixer controller. Compute throughput
per LUT improves by approximately 1.96x. Area and timing are post-route
results; cycles and output correctness are RTL simulation results.
The Cat/Dog workload has 50.91 dB PSNR vs rounded floating-point output.
Both variants match the fixed-point model bit-exactly across four workloads.
The optimized bitstream has not been newly exercised on a physical board.
Timing reports flag two input and two output ports without external delays;
internal clocked paths meet the supplied constraint.

Reports: [baseline hierarchy](results/impl_opt0_perf1/fft_hierarchy.rpt),
[baseline timing](results/impl_opt0_perf1/fft_timing.rpt),
[optimized hierarchy](results/impl_opt1_perf1/fft_hierarchy.rpt),
[optimized timing](results/impl_opt1_perf1/fft_timing.rpt).


See [docs/BENCHMARK.md](docs/BENCHMARK.md) for reproducible measured RTL
performance, the optional bit-reversed loading optimization, UART cycle
counter readback, and the fresh Vivado hierarchy/implementation commands.
Original reports and bitstream in results/ remain historical. Use the new
benchmark_impl.tcl flow for new results, not the old impl_uart.tcl.
