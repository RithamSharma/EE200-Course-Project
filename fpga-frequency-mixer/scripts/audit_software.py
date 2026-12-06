#!/usr/bin/env python3
"""Reproducible software audit for the EE200 FPGA mixer.

This does NOT claim RTL simulation. It independently checks:
  * shifted original EE200 formulation == unshifted wrapped-mask formulation
  * 64-point fixed FFT impulse response
  * randomized FFT -> IFFT round trips
  * Cat/Dog fixed-point output vs floating-point reference
  * randomized 64x64 image mixes vs NumPy
  * generated verification vectors match the current fixed model

Writes results/audit.json and results/AUDIT.md.
"""
from __future__ import annotations
from pathlib import Path
import json, sys
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'model'))
from reference import load_gray, mix_images, metrics, wrapped_radius_mask, N, DEFAULT_CUTOFF
from fixed_fft import fft64_int, mix_fixed, FRAC


def shifted_original(a, b, cutoff=DEFAULT_CUTOFF):
    """Exact 64x64 equivalent of notebook Cell 15 using fftshift."""
    fa = np.fft.fftshift(np.fft.fft2(a))
    fb = np.fft.fftshift(np.fft.fft2(b))
    u = np.arange(-N//2, N//2)
    v = np.arange(-N//2, N//2)
    V, U = np.meshgrid(v, u)
    low = (U*U + V*V) <= cutoff*cutoff
    fm = np.where(low, fa, fb)
    # N is even, so fftshift == ifftshift; this mirrors the notebook literally.
    return np.fft.ifft2(np.fft.fftshift(fm)).real


def main():
    rng = np.random.default_rng(0xEE200)
    src = ROOT/'original'/'EE200 Summer project'
    a = load_gray(src/'cat_gray.jpg')
    b = load_gray(src/'dog_gray.jpg')
    au = np.rint(a).astype(np.uint8)
    bu = np.rint(b).astype(np.uint8)

    # 1. Prove the no-fftshift hardware formulation matches notebook math.
    y_shift = shifted_original(a, b)
    y_unshift, *_ = mix_images(a, b)
    shift_equiv = float(np.max(np.abs(y_shift-y_unshift)))

    # 2. FFT impulse and randomized round trips.
    x = np.zeros(64, dtype=np.int64); x[0] = 1 << FRAC
    ir, ii = fft64_int(x)
    impulse_err = int(max(np.max(np.abs(ir-(1<<FRAC))), np.max(np.abs(ii))))

    fft_cases = 200
    max_roundtrip = 0
    worst_fft_abs = 0.0
    for _ in range(fft_cases):
        x = rng.integers(-255, 256, 64, dtype=np.int64) << FRAC
        r, i = fft64_int(x)
        xr, xi = fft64_int(r, i, inverse=True)
        max_roundtrip = max(max_roundtrip, int(np.max(np.abs((xr >> FRAC)-(x >> FRAC)))))
        z = (r + 1j*i)/(1<<FRAC)
        ref = np.fft.fft(x/(1<<FRAC))
        worst_fft_abs = max(worst_fft_abs, float(np.max(np.abs(z-ref))))

    # 3. Actual project images.
    ref, *_ = mix_images(a, b)
    got, *_ = mix_fixed(au, bu)
    catdog = metrics(np.clip(np.rint(ref),0,255), got.astype(float))

    # 4. Random image regressions.
    image_cases = 25
    worst_psnr = float('inf'); worst_max = 0.0; worst_mse = 0.0
    for _ in range(image_cases):
        ia = rng.integers(0,256,(N,N),dtype=np.uint8)
        ib = rng.integers(0,256,(N,N),dtype=np.uint8)
        rf, *_ = mix_images(ia.astype(float),ib.astype(float))
        gg, *_ = mix_fixed(ia,ib)
        m = metrics(np.clip(np.rint(rf),0,255), gg.astype(float))
        worst_psnr=min(worst_psnr,m['psnr_db']); worst_max=max(worst_max,m['max_abs_error']); worst_mse=max(worst_mse,m['mse'])

    # 5. Test vectors are reproducible/current.
    vec = ROOT/'verification'/'vectors'
    av = np.array([int(x,16) for x in (vec/'image_a.hex').read_text().split()],dtype=np.uint8).reshape(N,N)
    bv = np.array([int(x,16) for x in (vec/'image_b.hex').read_text().split()],dtype=np.uint8).reshape(N,N)
    ev = np.array([int(x,16) for x in (vec/'expected_pixels.hex').read_text().split()],dtype=np.uint8).reshape(N,N)
    vg, *_ = mix_fixed(av,bv)
    vector_max_err = int(np.max(np.abs(vg.astype(np.int16)-ev.astype(np.int16))))

    report = {
        'scope':'software/fixed-point audit; NOT RTL simulation or FPGA timing',
        'original_shifted_vs_unshifted_max_abs_error': shift_equiv,
        'fft_impulse_max_lsb_error': impulse_err,
        'random_fft_cases': fft_cases,
        'random_fft_max_roundtrip_integer_sample_error': max_roundtrip,
        'random_fft_worst_forward_complex_abs_error': worst_fft_abs,
        'catdog': catdog,
        'random_image_cases': image_cases,
        'random_images_worst_psnr_db': worst_psnr,
        'random_images_worst_max_abs_pixel_error': worst_max,
        'random_images_worst_mse': worst_mse,
        'verification_vector_max_pixel_error_vs_model': vector_max_err,
        'pass': bool(shift_equiv < 1e-9 and impulse_err <= 1 and max_roundtrip <= 2 and catdog['max_abs_error'] <= 2 and worst_max <= 2 and vector_max_err == 0)
    }
    out = ROOT/'results'; out.mkdir(exist_ok=True)
    (out/'audit.json').write_text(json.dumps(report,indent=2)+'\n')
    md = f'''# Reproducible Software Audit\n\n**Scope:** {report['scope']}\n\n- Original notebook shifted formulation vs hardware unshifted formulation: max abs error **{shift_equiv:.3e}**\n- FFT impulse maximum error: **{impulse_err} LSB**\n- {fft_cases} randomized FFT/IFFT round trips: maximum integer-sample error **{max_roundtrip}**\n- Worst randomized forward FFT complex error vs NumPy: **{worst_fft_abs:.6f}**\n- Cat/Dog: **PSNR {catdog['psnr_db']:.4f} dB**, MSE **{catdog['mse']:.6f}**, max pixel error **{catdog['max_abs_error']:.0f}**\n- {image_cases} randomized image mixes: worst PSNR **{worst_psnr:.4f} dB**, worst max pixel error **{worst_max:.0f}**\n- Stored cocotb expected vectors vs regenerated fixed model: max pixel error **{vector_max_err}**\n\nOverall software audit: **{'PASS' if report['pass'] else 'FAIL'}**.\n\nThis report deliberately does not claim that SystemVerilog simulation, synthesis, place-and-route, or physical-board execution has passed. Those require an HDL simulator/Vivado.\n'''
    (out/'AUDIT.md').write_text(md)
    print(json.dumps(report,indent=2))
    if not report['pass']:
        raise SystemExit(1)

if __name__ == '__main__':
    main()
