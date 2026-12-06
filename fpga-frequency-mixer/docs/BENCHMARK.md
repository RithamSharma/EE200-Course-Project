# FFT mixer benchmark and area investigation

## Provenance

Archived September 19 routed baseline: xc7s50csga324-1, 100 MHz constraint,
WNS +0.243 ns, TNS 0 ns, 27,731 LUT (85.06%), 5,423 FF, 24 RAMB36,
8 DSP48E1, zero routing errors. Original reports and bitstream in results/
are historical, not outputs of the new source. Archived image is bit-exact
against a freshly computed fixed-point model (4096 pixels); versus rounded
floating-point: 50.9118767 dB, MSE 0.5270996, max error 1. The image capture
itself was not repeated here.

## Instrumentation and optimization

OPT_BITREV=0 retains the original algorithm; OPT_BITREV=1 maps each
natural-order input address to its six-bit reversal at load time. Each
transaction must load all 64 samples before starting (the existing top does).
This makes the original permutation state and its swap reads/writes
unnecessary. Arithmetic ordering and twiddle quantization stay unchanged.
ENABLE_PERF=1 enables seven processing-phase counters and total, read with
UART F0. They are 32 bits each and reset on accepted start. Counters count
busy edges up to the first done, excluding input/output transfer.
Testbench separately monitors all six radix stages and all kernel FSM states.

Baseline measured 587,404 cycles; optimized measured 562,444 cycles;
24,960 cycles saved (384 transforms x 65 cycles), 4.249% fewer cycles,
4.438% higher compute FPS at equal clock. At 100 MHz: 5.87404 ms / 170.2406 FPS
and 5.62444 ms / 177.7955 FPS. Both instrumented builds now meet the 100 MHz internal timing constraint.

The baseline per-phase cycles are 94466/94466/94466/94466/12288/98626/98626.
Optimized: 90306/90306/90306/90306/12288/94466/94466.
Each radix stage costs 73,728 cycles across the frame (384 x 32 butterflies x
6 FSM clocks); all six together cost 442,368 cycles. The shared engine
executes 384 transforms, 73,728 butterflies. Radix phase counters are
simulation observations; top-level phase counters are synthesizable.

## Area investigation

There is one shared FFT/IFFT engine, not two independent cores. Six
4096 x 32-bit frame RAMs total 786,432 bits; a 4096 x 32 memory typically
requires four 36-Kibit BRAMs in 4K x 9 organization, consistent with all
24 archived BRAM36. Exact attribution needs the hierarchy report.
The four signed 32 x 16 products in the FFT are consistent with the eight
DSP48E1s (two DSP slices per wide product); this is an architectural
inference, not a hierarchical measurement.
The two local 64 x 32 FFT arrays total 4096 bits. Reset-all, asynchronous
multi-address reads, simultaneous butterfly writes, and swap accesses make
BRAM inference difficult. The archived report has 0 LUT as memory and
3,936 MUXF7 / 1,488 MUXF8, so selection logic is an important candidate.
The routed hierarchy confirms FFT is the dominant LUT consumer (26,877 baseline LUTs).
Twiddles are small case-table ROMs within FFT, not separate RTL modules.
Address generation, twiddle decode, butterfly arithmetic, and local
storage logic share the FFT module. A normal hierarchy report will not
separate all these subfunctions; inspect primitive_by_name.csv and netlist
schematic for deeper attribution.

Yosys generic (pre-technology-map) structural comparison: 91 -> 58 $mux
cells; each local array 6 -> 4 logical read ports; 70 -> 68 logical write
ports (includes 64 explicit reset writes, NOT physical FPGA memory ports).
Full generic hierarchy is also in results/generic_hierarchy.log (one FFT, six RAM instances, one UART RX and TX).
These counts provide evidence of reduced selection logic but are not LUT
counts and cannot be compared to routed Vivado results.

## Reproduce simulation

From fpga-frequency-mixer:
```bash
python -m pip install -r requirements.txt
python scripts/benchmark_rtl.py
python scripts/benchmark_structure.py # optional: requires Yosys
iverilog -g2012 -s tb_uart_perf -o /tmp/fft_uart_test.vvp rtl/*.sv verification/tb_uart_perf.sv
vvp /tmp/fft_uart_test.vvp
```

## Vivado (run on machine with Vivado)

Use distinct directories to avoid overwriting historical reports.
Three configurations separate instrumentation overhead from optimization.
```bash
vivado -mode batch -source scripts/benchmark_impl.tcl -tclargs 0 0
vivado -mode batch -source scripts/benchmark_impl.tcl -tclargs 0 1
vivado -mode batch -source scripts/benchmark_impl.tcl -tclargs 1 1
```
Collect results/impl_opt0_perf0/, impl_opt0_perf1/, impl_opt1_perf1/.
Each run writes routed hierarchy, timing, primitive inventory, utilization,
routed checkpoint and bitstream. Mapped area and timing are now recorded below; fresh physical-board measurements remain pending. Do not claim an optimized Fmax above 100 MHz without a tighter-clock implementation.
If the old routed.dcp is available, use
`vivado -mode batch -source scripts/report_existing_checkpoint.tcl -tclargs /path/to/routed.dcp`.

Program the instrumented bitstream for the correct board, and run:
```bash
python host/send_images.py /dev/ttyUSB0 results/input_a_64.png results/input_b_64.png --perf --out results/new_hardware.png
```
Use a verified board-specific XDC and the newly generated bitstream; the archived results/ee200_mixer.bit has no counter extension.
The host saves the new hardware image, phase counters and fixed/float
comparison JSON. Compute FPS excludes serial transfer; 12,288 payload bytes
at 115200 baud 8N1 already take ~1.067 s per frame pair + output.


## Final regression results

All eight complete RTL runs (four workloads, both variants) passed bit-exact output checks: 32,768 pixels compared, zero mismatches. All phase counters matched independent simulation monitors. Floating-point maximum error was at most 1 gray level in every workload. Actual UART serial RX/TX simulation at CPB=8 passed F0 readback with all 32 counter bytes matching (562,444 cycles). See results/benchmark_rtl.json and results/benchmark_uart.log.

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

Reports: [baseline hierarchy](../results/impl_opt0_perf1/fft_hierarchy.rpt),
[baseline timing](../results/impl_opt0_perf1/fft_timing.rpt),
[optimized hierarchy](../results/impl_opt1_perf1/fft_hierarchy.rpt),
[optimized timing](../results/impl_opt1_perf1/fft_timing.rpt).
