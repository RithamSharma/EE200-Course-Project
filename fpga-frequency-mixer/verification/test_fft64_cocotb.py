import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge
import numpy as np,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'model'))
from fixed_fft import fft64_int,FRAC
async def reset(dut):
 dut.rst.value=1;dut.start.value=0;dut.load_we.value=0
 for _ in range(3):await RisingEdge(dut.clk)
 dut.rst.value=0
@cocotb.test()
async def fft_matches_integer_model(dut):
 cocotb.start_soon(Clock(dut.clk,10,unit='ns').start());await reset(dut)
 rng=np.random.default_rng(4);x=rng.integers(-255,256,64,dtype=np.int64)<<FRAC;er,ei=fft64_int(x)
 for k,v in enumerate(x):
  dut.load_we.value=1;dut.load_addr.value=k;dut.load_re.value=int(v);dut.load_im.value=0;await RisingEdge(dut.clk)
 dut.load_we.value=0;dut.inverse.value=0;dut.start.value=1;await RisingEdge(dut.clk);dut.start.value=0
 while not dut.done.value:await RisingEdge(dut.clk)
 for k in range(64):
  dut.result_addr.value=k;await RisingEdge(dut.clk)
  assert dut.result_re.value.to_signed()==int(er[k]);assert dut.result_im.value.to_signed()==int(ei[k])
