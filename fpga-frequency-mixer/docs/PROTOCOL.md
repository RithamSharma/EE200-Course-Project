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
