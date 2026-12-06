#!/usr/bin/env python3
"""Bit-accurate integer model of rtl/fft64_iterative.sv and the 2-D mixer."""
from __future__ import annotations
from pathlib import Path
import argparse, json
import numpy as np
from PIL import Image
from reference import load_gray, mix_images, metrics, wrapped_radius_mask, N, DEFAULT_CUTOFF

DATA_W=32
FRAC=8
TW_FRAC=15
FFT_N=64
LOGN=6
MINV=-(1<<(DATA_W-1)); MAXV=(1<<(DATA_W-1))-1

def s32(x:int)->int:
    x &= (1<<DATA_W)-1
    return x-(1<<DATA_W) if x&(1<<(DATA_W-1)) else x

def trunc_shift(x:int, sh:int)->int:
    # Verilog arithmetic >>> floors toward -inf for two's-complement signed integers.
    return x >> sh

def twiddles(inverse=False):
    sign=1.0 if inverse else -1.0
    w=[]
    for k in range(32):
        ang=sign*2*np.pi*k/FFT_N
        wr=int(np.rint(np.cos(ang)*(1<<TW_FRAC)))
        wi=int(np.rint(np.sin(ang)*(1<<TW_FRAC)))
        # +1.0 cannot fit Q1.15 signed 16-bit, use 32767.
        wr=max(-32768,min(32767,wr)); wi=max(-32768,min(32767,wi))
        w.append((wr,wi))
    return w

def bitrev6(x:int)->int:
    return int(f'{x:06b}'[::-1],2)

def fft64_int(re, im=None, inverse=False):
    re=[s32(int(x)) for x in re]
    im=[0]*64 if im is None else [s32(int(x)) for x in im]
    # In-place bit reversal, matching RTL.
    for i in range(64):
        j=bitrev6(i)
        if i<j:
            re[i],re[j]=re[j],re[i]; im[i],im[j]=im[j],im[i]
    ws=twiddles(inverse)
    for stage in range(LOGN):
        m=1<<(stage+1); half=m>>1; stride=FFT_N//m
        for base in range(0,FFT_N,m):
            for j in range(half):
                i0=base+j; i1=i0+half; wr,wi=ws[j*stride]
                br,bi=re[i1],im[i1]
                tr=trunc_shift(br*wr - bi*wi, TW_FRAC)
                ti=trunc_shift(br*wi + bi*wr, TW_FRAC)
                ar,ai=re[i0],im[i0]
                re[i0]=s32(ar+tr); im[i0]=s32(ai+ti)
                re[i1]=s32(ar-tr); im[i1]=s32(ai-ti)
    if inverse:
        re=[s32(x>>LOGN) for x in re]; im=[s32(x>>LOGN) for x in im]
    return np.array(re,dtype=np.int64), np.array(im,dtype=np.int64)

def fft2_int(img_u8):
    rr=(np.asarray(img_u8,dtype=np.int64)<<FRAC); ii=np.zeros_like(rr)
    t_r=np.zeros_like(rr); t_i=np.zeros_like(rr)
    for r in range(N): t_r[r],t_i[r]=fft64_int(rr[r],ii[r],False)
    o_r=np.zeros_like(rr); o_i=np.zeros_like(rr)
    for c in range(N): o_r[:,c],o_i[:,c]=fft64_int(t_r[:,c],t_i[:,c],False)
    return o_r,o_i

def ifft2_int(rr,ii):
    t_r=np.zeros_like(rr); t_i=np.zeros_like(ii)
    for r in range(N): t_r[r],t_i[r]=fft64_int(rr[r],ii[r],True)
    o_r=np.zeros_like(rr); o_i=np.zeros_like(ii)
    for c in range(N): o_r[:,c],o_i[:,c]=fft64_int(t_r[:,c],t_i[:,c],True)
    return o_r,o_i

def mix_fixed(a,b,cutoff=DEFAULT_CUTOFF):
    ar,ai=fft2_int(a.astype(np.uint8)); br,bi=fft2_int(b.astype(np.uint8))
    low=wrapped_radius_mask(N,cutoff)
    mr=np.where(low,ar,br); mi=np.where(low,ai,bi)
    yr,yi=ifft2_int(mr,mi)
    # RTL clips rounded/truncated Q8 output by arithmetic shift.
    pix=np.clip(yr>>FRAC,0,255).astype(np.uint8)
    return pix, yr, yi, (ar,ai,br,bi,mr,mi)

def main():
    ap=argparse.ArgumentParser(); ap.add_argument('a'); ap.add_argument('b'); ap.add_argument('--out',default='results/fixed.png'); ap.add_argument('--metrics',default='results/metrics.json'); ap.add_argument('--cutoff',type=int,default=DEFAULT_CUTOFF)
    z=ap.parse_args(); a=load_gray(z.a); b=load_gray(z.b); ref,*_=mix_images(a,b,z.cutoff); got,*_=mix_fixed(np.rint(a),np.rint(b),z.cutoff)
    m=metrics(np.clip(np.rint(ref),0,255),got.astype(float)); print(json.dumps(m,indent=2))
    out=Path(z.out); out.parent.mkdir(parents=True,exist_ok=True); Image.fromarray(got).save(out)
    Path(z.metrics).write_text(json.dumps(m,indent=2)+'\n')
if __name__=='__main__': main()
