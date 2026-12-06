TOPLEVEL_LANG=verilog
SIM?=icarus
ROOT:=$(abspath ..)
COMPILE_ARGS+=-g2012
export PYTHONPATH:=$(ROOT)/model:$(PYTHONPATH)
ifeq ($(TEST),top)
TOPLEVEL=ee200_fpga_mixer_top
COCOTB_TEST_MODULES=test_top_cocotb
VERILOG_SOURCES=$(ROOT)/rtl/ram_sdp.sv $(ROOT)/rtl/fft64_iterative.sv $(ROOT)/rtl/ee200_fpga_mixer_top.sv
else
TOPLEVEL=fft64_iterative
COCOTB_TEST_MODULES=test_fft64_cocotb
VERILOG_SOURCES=$(ROOT)/rtl/fft64_iterative.sv
endif
include $(shell cocotb-config --makefiles)/Makefile.sim
