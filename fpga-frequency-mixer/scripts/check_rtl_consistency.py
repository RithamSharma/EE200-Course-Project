#!/usr/bin/env python3
"""Static consistency checks tying RTL constants/settings to the Python bit model.
This is not a substitute for HDL compilation/simulation."""
from pathlib import Path
import re, sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'model'))
from fixed_fft import twiddles, DATA_W, FRAC, TW_FRAC
text=(ROOT/'rtl'/'fft64_iterative.sv').read_text()

def parse_case(fname):
    # Extract 5'dK: fname = [minus]16'sdV;
    body=re.search(rf'function automatic logic signed \[15:0\] {fname}.*?begin case\(k\)(.*?)default:',text,re.S).group(1)
    vals={}
    for k,minus,v in re.findall(r"5'd(\d+):\s*\w+\s*=\s*(-?)16'sd(\d+)",body):
        vals[int(k)]=(-1 if minus else 1)*int(v)
    return vals
reals=parse_case('tw_re'); imags=parse_case('tw_im_fwd')
ref=twiddles(False)
assert len(reals)==32 and len(imags)==32
for k,(r,i) in enumerate(ref):
    assert reals[k]==r,(k,reals[k],r)
    assert imags[k]==i,(k,imags[k],i)
top=(ROOT/'rtl'/'ee200_fpga_mixer_top.sv').read_text()
assert 'parameter int DATA_W=32' in top
assert 'parameter int FRAC=8' in top
assert 'parameter int CUTOFF=8' in top
assert 'P_A_ROW,P_A_COL,P_B_ROW,P_B_COL,P_FUSE,P_I_ROW,P_I_COL' in top
assert 'is_low=(d2 <= CUTOFF*CUTOFF)' in top
print('PASS: RTL constants/control phases are consistent with the Python model specification')
