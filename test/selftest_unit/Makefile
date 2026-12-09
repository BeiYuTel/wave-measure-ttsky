SIM ?= icarus
TOPLEVEL_LANG ?= verilog
SRC_DIR = $(PWD)/../../src
SIM_BUILD = sim_build/selftest_unit
VERILOG_SOURCES = $(SRC_DIR)/selftest_sweep.v $(PWD)/tb_selftest_sweep.v
COMPILE_ARGS += -g2012 -I$(SRC_DIR)
TOPLEVEL = tb_selftest_sweep
COCOTB_TEST_MODULES = test_selftest_sweep
include $(shell cocotb-config --makefiles)/Makefile.sim
