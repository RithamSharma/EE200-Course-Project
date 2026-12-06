#!/usr/bin/env python3
"""Floating-point golden model for the original EE200 frequency mixer."""
from pathlib import Path
import argparse
import numpy as np
from PIL import Image

N = 64
DEFAULT_CUTOFF = N // 8

def load_gray(path: str | Path, n: int = N) -> np.ndarray:
    im = Image.open(path).convert("L").resize((n, n), Image.Resampling.LANCZOS)
    return np.asarray(im, dtype=np.float64)

def wrapped_radius_mask(n: int=N, cutoff: int=DEFAULT_CUTOFF) -> np.ndarray:
    # Unshifted FFT ordering: index k represents frequency k for k<n/2 and k-n otherwise.
    k = np.arange(n)
    f = np.where(k < n//2, k, k-n)
    vv, uu = np.meshgrid(f, f)
    return (uu*uu + vv*vv <= cutoff*cutoff)

def mix_images(a: np.ndarray, b: np.ndarray, cutoff: int=DEFAULT_CUTOFF):
    assert a.shape == b.shape == (N,N)
    fa = np.fft.fft2(a)
    fb = np.fft.fft2(b)
    low = wrapped_radius_mask(N, cutoff)
    fm = np.where(low, fa, fb)
    y = np.fft.ifft2(fm).real
    return y, fa, fb, fm, low

def metrics(ref, got):
    err = got-ref
    mse=float(np.mean(err**2)); mae=float(np.mean(np.abs(err))); mx=float(np.max(np.abs(err)))
    psnr=float('inf') if mse==0 else float(10*np.log10(255.0**2/mse))
    return dict(mse=mse, mae=mae, max_abs_error=mx, psnr_db=psnr)

def main():
    ap=argparse.ArgumentParser(); ap.add_argument('a'); ap.add_argument('b'); ap.add_argument('--out',default='results/reference.png'); ap.add_argument('--cutoff',type=int,default=DEFAULT_CUTOFF)
    args=ap.parse_args(); a=load_gray(args.a); b=load_gray(args.b); y,*_=mix_images(a,b,args.cutoff)
    out=Path(args.out); out.parent.mkdir(parents=True,exist_ok=True); Image.fromarray(np.clip(np.rint(y),0,255).astype(np.uint8)).save(out)
    print(f"saved {out}; raw range [{y.min():.3f}, {y.max():.3f}]")
if __name__=='__main__': main()
