#!/usr/bin/env python3
from pathlib import Path
import sys, numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]; sys.path.insert(0,str(ROOT/'model'))
from reference import load_gray, mix_images
from fixed_fft import mix_fixed
SRC=ROOT/'original'/'EE200 Summer project'
a=load_gray(SRC/'cat_gray.jpg'); b=load_gray(SRC/'dog_gray.jpg')
vec=ROOT/'verification'/'vectors'; vec.mkdir(parents=True,exist_ok=True)
au=np.rint(a).astype(np.uint8); bu=np.rint(b).astype(np.uint8); got,*_=mix_fixed(au,bu)
for name,x in [('image_a.hex',au),('image_b.hex',bu),('expected_pixels.hex',got)]:
    with open(vec/name,'w') as f:
        for v in x.ravel(): f.write(f'{int(v):02x}\n')
Image.fromarray(au).save(ROOT/'results'/'input_a_64.png'); Image.fromarray(bu).save(ROOT/'results'/'input_b_64.png'); Image.fromarray(got).save(ROOT/'results'/'fixed_output.png')
ref,*_=mix_images(a,b); Image.fromarray(np.clip(np.rint(ref),0,255).astype(np.uint8)).save(ROOT/'results'/'float_output.png')
print('generated', vec)
