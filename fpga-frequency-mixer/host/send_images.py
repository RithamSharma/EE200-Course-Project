#!/usr/bin/env python3
import argparse,time,struct,json,sys
from pathlib import Path
import numpy as np
from PIL import Image
try: import serial
except ImportError: raise SystemExit('Install pyserial: pip install pyserial')
N=64
def imgbytes(p):return Image.open(p).convert('L').resize((N,N),Image.Resampling.LANCZOS).tobytes()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('port');ap.add_argument('image_a');ap.add_argument('image_b');ap.add_argument('--baud',type=int,default=115200);ap.add_argument('--perf',action='store_true',help='Read counters from instrumented bitstream only');ap.add_argument('--clock-mhz',type=float,default=100);ap.add_argument('--out',default='results/hardware_output.png');z=ap.parse_args()
 with serial.Serial(z.port,z.baud,timeout=120) as s:
  s.write(bytes([0xA0])+imgbytes(z.image_a));s.flush();time.sleep(.1)
  s.write(bytes([0xB0])+imgbytes(z.image_b));s.flush();time.sleep(.1)
  s.write(bytes([0xC0]));s.flush();ack=s.read(1)
  if ack!=b'\xE0':raise RuntimeError(f'expected E0 completion, got {ack.hex()}')
  if z.perf:
   s.write(bytes([0xF0]));packet=s.read(32)
   if len(packet)!=32:raise RuntimeError(f'expected 32 counter bytes, got {len(packet)}')
   values=struct.unpack('<8I',packet)
   total,*phase=values
   if total==0 or sum(phase)!=total:raise RuntimeError(f'invalid counters {values}')
   report=dict(total_cycles=total,phase_cycles=dict(zip(['A_row','A_col','B_row','B_col','fuse','I_row','I_col'],phase)),clock_mhz=z.clock_mhz,compute_fps=z.clock_mhz*1e6/total,latency_ms=total/(z.clock_mhz*1000))
   perf_path=Path(z.out).with_suffix('.perf.json');perf_path.parent.mkdir(parents=True,exist_ok=True)
   perf_path.write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
  s.write(bytes([0xD0]));raw=s.read(N*N)
  if len(raw)!=N*N:raise RuntimeError(f'short read {len(raw)}/{N*N}')
 out=Path(z.out);out.parent.mkdir(parents=True,exist_ok=True);Image.fromarray(np.frombuffer(raw,dtype=np.uint8).reshape(N,N)).save(out);print('saved',out)
 sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'model'))
 from fixed_fft import mix_fixed
 from reference import mix_images,metrics
 a,b=(np.frombuffer(imgbytes(p),dtype=np.uint8).reshape(64,64) for p in (z.image_a,z.image_b))
 got=np.frombuffer(raw,dtype=np.uint8).reshape(64,64)
 fixed,*_=mix_fixed(a,b); fl,*_=mix_images(a,b); fl=np.clip(np.rint(fl),0,255).astype(np.uint8)
 def compare(ref):
  m=metrics(ref.astype(float),got.astype(float));m['mismatching_pixels']=int(np.count_nonzero(ref!=got))
  if np.isinf(m['psnr_db']):m['psnr_db']='inf'
  return m
 report={'fixed':compare(fixed),'floating':compare(fl)}
 out.with_suffix('.verification.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report,indent=2))
 if report['fixed']['mismatching_pixels']:raise SystemExit('FAIL: hardware not bit-exact')
if __name__=='__main__':main()
