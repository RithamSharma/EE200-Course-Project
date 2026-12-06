# Architecture

## Goal

Implement the original EE200 hybrid-image equation in hardware:

`Fmix(u,v) = FA(u,v) * HLP(u,v) + FB(u,v) * HHP(u,v)`

For the ideal complementary masks used by the course project this is equivalent to choosing the A coefficient inside the cutoff radius and the B coefficient outside it.

## Internal transform ordering

The notebook uses `fftshift` only to make DC appear in the center. Hardware keeps the normal unshifted FFT ordering. For an index `k`, the signed frequency coordinate is `k` for `k < N/2`, otherwise `k-N`. The radial test is therefore exactly equivalent without physically shifting 4096 coefficients.

## Datapath

1. Load two 64x64 8-bit images into complex frame buffers A and B as Q*.8 values.
2. Run 64 row FFTs of A into TEMP.
3. Run 64 column FFTs of TEMP into A. A now holds `FFT2(A)`.
4. Repeat for B.
5. For each `(u,v)`, select A when `u^2+v^2 <= D0^2`, otherwise B, writing to TEMP.
6. Run inverse row transforms TEMP->A.
7. Run inverse column transforms A->TEMP.
8. Shift away 8 fractional bits and clip to [0,255].

Only one `fft64_iterative` engine is instantiated and time-multiplexed across all rows and columns. Three reusable 4096-complex-sample memories avoid storing redundant full-frame copies.

## FFT engine

The core is an iterative radix-2 decimation-in-time FFT with natural-order input/output. It performs an in-place six-bit bit reversal, then six butterfly stages. There are 32 butterflies per stage, 192 butterflies per 64-point transform. Q1.15 twiddles are stored as constants. Forward transforms are unscaled. Inverse transforms use conjugate twiddles and divide by 64 at the end; applying inverse row and inverse column transforms therefore supplies the required 1/4096 two-dimensional normalization.

## Numeric format

* Pixels: unsigned 8 bit externally.
* Internal complex values: signed 32 bit with 8 fractional bits.
* Twiddles: signed 16-bit Q1.15.
* Complex multiply: widened product followed by arithmetic `>>> 15`.

The 32-bit range is sufficient for the worst-case forward 2-D DC term: `255*4096*2^8 = 267,386,880`, well below `2^31`.

## Expected computation time

The architecture is throughput-optimized for area rather than maximum parallelism. A complete frame requires 384 64-point transforms (128 for A, 128 for B, 128 inverse) plus fusion. At 100 MHz, the RTL compute time is expected to be on the order of a few milliseconds; UART transfer at 115200 baud dominates the interactive demo time. Exact post-route timing and cycle counts must be measured on the target toolchain before placing numbers on a resume.
