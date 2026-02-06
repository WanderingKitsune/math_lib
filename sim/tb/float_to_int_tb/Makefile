MODULE = float_to_int
RTL_DIR = ../../../rtl
V_SRC = $(RTL_DIR)/float_to_int.v
CPP_SRC = float_to_int_tb.cpp

VERILATOR = verilator
VERILATOR_FLAGS = -cc --exe --trace -Wall -Wno-DECLFILENAME \
                  -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNUSEDSIGNAL --trace-params \
                  --trace-structs --trace-underscore \
                  $(if $(filter command line,$(origin PIPELINE)),-GPIPELINE=$(PIPELINE))

SIM_EXE = ./obj_dir/V$(MODULE)

.PHONY: all sim clean test test_pipeline test_fixed

all: sim

test: test_pipeline test_fixed

test_pipeline:
	@echo "=========================================="
	@echo "Testing PIPELINE=1 (Pipeline Mode)"
	@echo "=========================================="
	$(MAKE) clean
	$(MAKE) sim PIPELINE=1

test_fixed:
	@echo "=========================================="
	@echo "Testing PIPELINE=0 (Fixed-Delay Mode)"
	@echo "=========================================="
	$(MAKE) clean
	$(MAKE) sim PIPELINE=0

sim: waveform.vcd

waveform.vcd: $(SIM_EXE)
	@echo "Running simulation with PIPELINE=$(PIPELINE)..."
	$(SIM_EXE) $(PIPELINE)

$(SIM_EXE): $(V_SRC) $(CPP_SRC)
	@echo "Verilating with flags: $(VERILATOR_FLAGS)"
	$(VERILATOR) $(VERILATOR_FLAGS) $(V_SRC) $(CPP_SRC)
	@echo "Building..."
	$(MAKE) -j -C obj_dir -f V$(MODULE).mk

clean:
	rm -rf obj_dir waveform.vcd
