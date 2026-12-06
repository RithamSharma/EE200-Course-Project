#!/usr/bin/env python3
"""Bit-exact RTL regression and cycle accounting. Requires Icarus + NumPy/Pillow."""
import argparse, json, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'model'))
from fixed_fft import mix_fixed
from reference import mix_images, metrics

def metric(ref, got):
    m=metrics(ref.astype(float),got.astype(float))
    m['mismatching_pixels']=int(np.count_nonzero(ref!=got))
    if np.isinf(m['psnr_db']): m['psnr_db']='inf'
    return m

def write_hex(path, image):
    path.write_text(''.join(f'{int(v):02x}\n' for v in image.flat))

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--clock-mhz',type=float,default=100,help='Reference-clock arithmetic; not new timing certification')
    ap.add_argument('--cases',nargs='+',choices=['catdog','random','impulse','constant'],default=['catdog','random','impulse','constant'])
    ap.add_argument('--opt',nargs='+',type=int,choices=[0,1],default=[0,1])
    z=ap.parse_args()
    results=ROOT/'results'; rng=np.random.default_rng(2026)
    a,b=[np.array(Image.open(results/f'input_{i}_64.png').convert('L')) for i in ('a','b')]
    impulse=np.zeros((64,64),dtype=np.uint8); impulse[17,39]=255
    cases={'catdog':(a,b),'random':tuple(rng.integers(0,256,(64,64),dtype=np.uint8) for _ in range(2)), 'impulse':(impulse,np.roll(impulse,11,axis=0)), 'constant':(np.full((64,64),127,dtype=np.uint8),np.full((64,64),201,dtype=np.uint8))}
    rows=[]
    with tempfile.TemporaryDirectory() as td:
        td=Path(td)
        for opt in z.opt:
            exe=td/'bench.vvp'
            cmd=['iverilog','-g2012','-s','tb_benchmark',f'-Ptb_benchmark.OPT={opt}','-o',str(exe),*[str(ROOT/'rtl'/n) for n in ['ram_sdp.sv','fft64_iterative.sv','ee200_fpga_mixer_top.sv']],str(ROOT/'verification/tb_benchmark.sv')]
            subprocess.run(cmd,check=True)
            for name in z.cases:
                a,b=cases[name]; fixed,*_=mix_fixed(a,b); fl,*_=mix_images(a,b); fl=np.clip(np.rint(fl),0,255).astype(np.uint8)
                prefix=td/name
                for suffix,img in [('a',a),('b',b),('expected',fixed)]:write_hex(Path(f'{prefix}_{suffix}.hex'),img)
                log=subprocess.run(['vvp',str(exe),f'+prefix={prefix}'],check=True,capture_output=True,text=True,timeout=240).stdout
                (results/f'benchmark_opt{opt}_{name}.log').write_text(log)
                got=np.array([int(x,16) for x in Path(f'{prefix}_rtl.hex').read_text().split()],dtype=np.uint8).reshape(64,64)
                counts={}
                for line in log.splitlines():
                    x=line.split()
                    if x and x[0] in ['TOTAL','PHASE','KERNEL','STAGE']:
                        if len(x)==2: counts[x[0]]=int(x[1])
                        else: counts.setdefault(x[0],{})[int(x[1])]=int(x[2])
                total=counts['TOTAL']
                row=dict(case=name,opt_bitrev=opt,cycles=total,phase_cycles=dict(zip(['A_row','A_col','B_row','B_col','fuse','I_row','I_col'],counts['PHASE'].values())),kernel_state_cycles=dict(zip(['idle','bitrev','address','read','multiply','accumulate','scale','write','normalize','done'],counts['KERNEL'].values())),radix_stage_cycles=counts['STAGE'],reference_clock_mhz=z.clock_mhz,compute_fps=z.clock_mhz*1e6/total,latency_ms=total/(z.clock_mhz*1000),fixed=metric(fixed,got),floating=metric(fl,got))
                rows.append(row)
                print(f'{name} OPT={opt}: {total} cycles, {row["compute_fps"]:.3f} FPS at {z.clock_mhz} MHz, {row["fixed"]["mismatching_pixels"]} mismatches',flush=True)
                (results/'benchmark_rtl.json').write_text(json.dumps(rows,indent=2)+'\n')
if __name__=='__main__':main()
