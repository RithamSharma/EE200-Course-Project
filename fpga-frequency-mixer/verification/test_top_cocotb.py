import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge
from pathlib import Path
V=Path(__file__).parent/'vectors'
async def reset(dut):
 dut.rst.value=1;dut.start.value=0;dut.in_we.value=0
 for _ in range(4):await RisingEdge(dut.clk)
 dut.rst.value=0
@cocotb.test()
async def end_to_end(dut):
 cocotb.start_soon(Clock(dut.clk,10,unit='ns').start());await reset(dut)
 A=[int(x,16) for x in (V/'image_a.hex').read_text().split()];B=[int(x,16) for x in (V/'image_b.hex').read_text().split()];E=[int(x,16) for x in (V/'expected_pixels.hex').read_text().split()]
 for sel,img in [(0,A),(1,B)]:
  for k,p in enumerate(img):
   dut.in_we.value=1;dut.in_image_sel.value=sel;dut.in_addr.value=k;dut.in_pixel.value=p;await RisingEdge(dut.clk)
 dut.in_we.value=0;dut.start.value=1;await RisingEdge(dut.clk);dut.start.value=0
 for _ in range(1_500_000):
  if dut.done.value:
   break
  await RisingEdge(dut.clk)
 else:
  raise AssertionError("Timeout waiting for full 2D mixer to assert done")
 await RisingEdge(dut.clk)
 got=[]
 for k in range(4096):
  dut.out_addr.value=k
  for _ in range(3):await RisingEdge(dut.clk)
  got.append(int(dut.out_pixel.value))
 assert max(abs(a-b) for a,b in zip(got,E))<=1
