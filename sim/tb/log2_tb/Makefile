MODULE = log2
RTL_DIR = ../../../rtl
V_SRC = $(RTL_DIR)/log2.v
CPP_SRC = log2_tb.cpp

VERILATOR = verilator
VERILATOR_FLAGS = -cc --exe --trace -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL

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
