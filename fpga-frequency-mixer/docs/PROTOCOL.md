# UART demo protocol

8-N-1, default 115200 baud.

| Command | Payload | Meaning |
|---|---:|---|
| `A0` | 4096 bytes | Load image A, row-major grayscale |
| `B0` | 4096 bytes | Load image B |
| `C0` | none | Start hardware processing |
| `E0` | FPGA response | Processing finished |
| `D0` | none | Request 4096 output bytes |

`host/send_images.py` implements the host side. The two source images are resized to 64x64 before transmission.

## Instrumented build extension

`F0` (after receiving E0) returns exactly 32 bytes: eight unsigned
little-endian 32-bit words, in order: total busy cycles, FFT A rows,
FFT A columns, FFT B rows, FFT B columns, fusion, IFFT rows, IFFT columns.
Counters reset at accepted start and hold at done; phase sum equals total.
The original commands remain compatible. Use --perf only with an
instrumented (ENABLE_PERF=1) bitstream.
