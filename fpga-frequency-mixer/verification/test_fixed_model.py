#!/usr/bin/env python3
from pathlib import Path
import sys, numpy as np
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'model'))
from fixed_fft import fft64_int,mix_fixed,FRAC
from reference import load_gray,mix_images,metrics

def test_impulse():
 x=np.zeros(64,dtype=np.int64);x[0]=1<<FRAC;r,i=fft64_int(x);assert np.max(np.abs(r-(1<<FRAC)))<=1;assert np.max(np.abs(i))<=1

def test_roundtrip_random():
 rng=np.random.default_rng(7);x=rng.integers(-100,101,64,dtype=np.int64)<<FRAC;r,i=fft64_int(x);xr,xi=fft64_int(r,i,True);assert np.max(np.abs((xr>>FRAC)-(x>>FRAC)))<=2

def test_image():
 src=ROOT/'original'/'EE200 Summer project';a=load_gray(src/'cat_gray.jpg');b=load_gray(src/'dog_gray.jpg');ref,*_=mix_images(a,b);got,*_=mix_fixed(np.rint(a),np.rint(b));m=metrics(np.clip(np.rint(ref),0,255),got);assert m['psnr_db']>45 and m['max_abs_error']<=2
if __name__=='__main__':
 test_impulse();test_roundtrip_random();test_image();print('PASS: fixed-point model tests')
