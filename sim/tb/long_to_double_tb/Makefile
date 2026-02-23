MODULE = long_to_double
RTL_DIR = ../../../rtl
V_SRC = $(RTL_DIR)/long_to_double.v $(RTL_DIR)/log2.v
CPP_SRC = long_to_double_tb.cpp

PIPELINE ?= 1

VERILATOR = verilator
VERILATOR_FLAGS = -cc --exe --trace -Wall -Wno-DECLFILENAME \
                  -Wno-UNUSEDSIGNAL \
                  -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC --trace-params \
                  --trace-structs --trace-underscore \
                  -DPIPELINE=$(PIPELINE)

SIM_EXE = ./obj_dir/V$(MODULE)

.PHONY: all sim clean
all: sim

sim: waveform.vcd

waveform.vcd: $(SIM_EXE)
	@echo "Running simulation..."
	$(SIM_EXE)

$(SIM_EXE): $(V_SRC) $(CPP_SRC)
	@echo "Verilating..."
	$(VERILATOR) $(VERILATOR_FLAGS) $(V_SRC) $(CPP_SRC)
	@echo "Building..."
	$(MAKE) -j -C obj_dir -f V$(MODULE).mk

clean:
	rm -rf obj_dir waveform.vcd
