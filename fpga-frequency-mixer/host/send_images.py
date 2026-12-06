#!/usr/bin/env python3
import argparse,time
from pathlib import Path
import numpy as np
from PIL import Image
try: import serial
except ImportError: raise SystemExit('Install pyserial: pip install pyserial')
N=64
def imgbytes(p):return Image.open(p).convert('L').resize((N,N),Image.Resampling.LANCZOS).tobytes()
def main():
 ap=argparse.ArgumentParser();ap.add_argument('port');ap.add_argument('image_a');ap.add_argument('image_b');ap.add_argument('--baud',type=int,default=115200);ap.add_argument('--out',default='results/hardware_output.png');z=ap.parse_args()
 with serial.Serial(z.port,z.baud,timeout=120) as s:
  s.write(bytes([0xA0])+imgbytes(z.image_a));s.flush();time.sleep(.1)
  s.write(bytes([0xB0])+imgbytes(z.image_b));s.flush();time.sleep(.1)
  s.write(bytes([0xC0]));s.flush();ack=s.read(1)
  if ack!=b'\xE0':raise RuntimeError(f'expected E0 completion, got {ack.hex()}')
  s.write(bytes([0xD0]));raw=s.read(N*N)
  if len(raw)!=N*N:raise RuntimeError(f'short read {len(raw)}/{N*N}')
 out=Path(z.out);out.parent.mkdir(parents=True,exist_ok=True);Image.fromarray(np.frombuffer(raw,dtype=np.uint8).reshape(N,N)).save(out);print('saved',out)
if __name__=='__main__':main()
