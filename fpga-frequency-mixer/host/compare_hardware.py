from PIL import Image
import numpy as np

hw = np.array(
    Image.open("results/hardware_output.png").convert("L"),
    dtype=np.int16
)

ref = np.array(
    Image.open("results/fixed_expected.png").convert("L"),
    dtype=np.int16
)

if hw.shape != ref.shape:
    raise RuntimeError(f"Shape mismatch: HW={hw.shape}, REF={ref.shape}")

diff = hw - ref
abs_diff = np.abs(diff)

mismatches = np.count_nonzero(diff)
max_err = abs_diff.max()
mse = np.mean(diff.astype(np.float64) ** 2)

if mse == 0:
    psnr = float("inf")
else:
    psnr = 10 * np.log10((255.0 ** 2) / mse)

print("========================================")
print(" FPGA HARDWARE VERIFICATION")
print("========================================")
print(f"Image shape          : {hw.shape}")
print(f"Pixels compared      : {hw.size}")
print(f"Mismatching pixels  : {mismatches}")
print(f"Maximum abs error    : {max_err}")
print(f"MSE                  : {mse:.8f}")
print(f"PSNR                 : {psnr}")

if np.array_equal(hw, ref):
    print("\nPASS: FPGA output is BIT-EXACT with the fixed-point golden model.")
else:
    print("\nFAIL: FPGA output differs from the golden model.")