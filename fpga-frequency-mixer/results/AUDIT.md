# Reproducible Software Audit

**Scope:** software/fixed-point audit; NOT RTL simulation or FPGA timing

- Original notebook shifted formulation vs hardware unshifted formulation: max abs error **0.000e+00**
- FFT impulse maximum error: **0 LSB**
- 200 randomized FFT/IFFT round trips: maximum integer-sample error **1**
- Worst randomized forward FFT complex error vs NumPy: **0.414062**
- Cat/Dog: **PSNR 50.9119 dB**, MSE **0.527100**, max pixel error **1**
- 25 randomized image mixes: worst PSNR **51.0157 dB**, worst max pixel error **1**
- Stored cocotb expected vectors vs regenerated fixed model: max pixel error **0**

Overall software audit: **PASS**.

This report deliberately does not claim that SystemVerilog simulation, synthesis, place-and-route, or physical-board execution has passed. Those require an HDL simulator/Vivado.
