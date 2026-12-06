# Verification strategy

There are three independent levels.

1. **Floating-point golden model** (`model/reference.py`) reproduces the original EE200 NumPy FFT/mask/IFFT algorithm.
2. **Bit-accurate integer model** (`model/fixed_fft.py`) mirrors RTL bit reversal, radix-2 butterfly ordering, Q1.15 twiddle quantization, arithmetic shifts, inverse normalization, and final clipping.
3. **RTL cocotb tests** compare the 64-point core and complete 64x64 accelerator against vectors from the integer model.

The current software-model Cat/Dog regression gives:

* PSNR: 50.9119 dB versus rounded/clipped floating-point reference
* MSE: 0.5271
* MAE: 0.5271
* Maximum pixel error: 1 gray level

Historically, the RTL regression files were included but had to be executed in an environment with Icarus Verilog or Verilator plus cocotb. This build environment did not provide an HDL simulator, so no claim of passing RTL simulation or FPGA timing is made yet.

## December 2026 benchmark

The new Icarus regression in scripts/benchmark_rtl.py independently checks every pixel against the fixed-point model, validates counters against a testbench cycle monitor, and compares against the rounded NumPy floating-point reference. See results/benchmark_rtl.json and docs/BENCHMARK.md. The original routed implementation remains archived; the optimized design has now been routed and meets the 100 MHz internal clock constraint, but has not been tested on a physical board.
