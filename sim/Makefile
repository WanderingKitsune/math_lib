#=============================================================================
# Copyright (C) 2025 WanderingKitsune. All rights reserved.
# SPDX-License-Identifier: MIT
#
# File:        Makefile
# Description: Top-level testbench runner for math_lib
#=============================================================================

.DEFAULT_GOAL := all-modes

-include modules.mk

# Default PIPELINE value (can override with: make PIPELINE=0)
PIPELINE ?= 1

# Filter out disabled modules (prefixed with -)
ACTIVE_MODULES := $(filter-out -%,$(MODULES))

# Result tracking files
RESULT_DIR := .make_results

.PHONY: help clean clean-all all all-modes report test-pipeline test-fixed $(ACTIVE_MODULES)

# Help target - displays usage information
help:
	@echo ""
	@echo "======================================================================="
	@echo "                     math_lib Testbench Makefile"
	@echo "======================================================================="
	@echo ""
	@echo "Usage: make [target] [options]"
	@echo ""
	@echo "Main Targets:"
	@echo "  make help         - Show this help message"
	@echo "  make              - Test all modules in both PIPELINE=0 and PIPELINE=1 modes"
	@echo "  make all          - Build and test all enabled modules (default: PIPELINE=1)"
	@echo "  make all-modes    - Test all modules in both PIPELINE=0 and PIPELINE=1 modes"
	@echo "  make clean        - Clean all build artifacts"
	@echo ""
	@echo "Module-Specific Targets:"
	@echo "  make <module>     - Build and test specific module (e.g., make float_to_int)"
	@echo "  make clean-<mod>  - Clean specific module (e.g., make clean-float_to_int)"
	@echo ""
	@echo "Mode-Specific Testing:"
	@echo "  make test-pipeline - Test all modules in PIPELINE=1 mode"
	@echo "  make test-fixed    - Test all modules in PIPELINE=0 mode"
	@echo ""
	@echo "Options:"
	@echo "  PIPELINE=0        - Use state machine mode (variable latency, low resource)"
	@echo "  PIPELINE=1        - Use pipeline mode (fixed latency, high throughput)"
	@echo ""
	@echo "Examples:"
	@echo "  make                          # Test all modules in both modes"
	@echo "  make PIPELINE=0               # Build all with state machine mode"
	@echo "  make float_to_int PIPELINE=0  # Test specific module with state machine"
	@echo "  make all-modes                # Test both modes"
	@echo ""
	@echo "Available Modules:"
	@for mod in $(ACTIVE_MODULES); do echo "  - $$mod"; done
	@echo ""
	@echo "======================================================================="

# Test both modes: pipeline and fixed-delay
all-modes: test-pipeline test-fixed
	@$(MAKE) report-all-modes

# Test pipeline mode (PIPELINE=1)
test-pipeline:
	@echo ""
	@echo "##########################################"
	@echo "#  TESTING PIPELINE MODE (PIPELINE=1)   #"
	@echo "##########################################"
	@mkdir -p $(RESULT_DIR)
	@rm -f $(RESULT_DIR)/success_pipeline $(RESULT_DIR)/failed_pipeline
	@touch $(RESULT_DIR)/success_pipeline $(RESULT_DIR)/failed_pipeline
	@for mod in $(ACTIVE_MODULES); do \
		echo ""; \
		echo "=========================================="; \
		echo "Testing Module: $$mod [PIPELINE=1]"; \
		echo "=========================================="; \
		if $(MAKE) -C tb/$$mod\_tb clean sim PIPELINE=1 2>&1; then \
			echo "$$mod" >> $(RESULT_DIR)/success_pipeline; \
		else \
			echo "$$mod" >> $(RESULT_DIR)/failed_pipeline; \
		fi; \
	done

# Test fixed-delay mode (PIPELINE=0)
test-fixed:
	@echo ""
	@echo "##########################################"
	@echo "# TESTING FIXED-DELAY MODE (PIPELINE=0) #"
	@echo "##########################################"
	@mkdir -p $(RESULT_DIR)
	@rm -f $(RESULT_DIR)/success_fixed $(RESULT_DIR)/failed_fixed
	@touch $(RESULT_DIR)/success_fixed $(RESULT_DIR)/failed_fixed
	@for mod in $(ACTIVE_MODULES); do \
		echo ""; \
		echo "=========================================="; \
		echo "Testing Module: $$mod [PIPELINE=0]"; \
		echo "=========================================="; \
		if $(MAKE) -C tb/$$mod\_tb clean sim PIPELINE=0 2>&1; then \
			echo "$$mod" >> $(RESULT_DIR)/success_fixed; \
		else \
			echo "$$mod" >> $(RESULT_DIR)/failed_fixed; \
		fi; \
	done

# Build and test all enabled modules
all: init_results
	@echo ""
	@echo "=========================================="
	@echo "  Testing All Modules [PIPELINE=$(PIPELINE)]"
	@echo "=========================================="
	@for mod in $(ACTIVE_MODULES); do \
		echo ""; \
		echo "Testing Module: $$mod"; \
		echo "=========================================="; \
		if $(MAKE) -C tb/$$mod\_tb clean sim PIPELINE=$(PIPELINE) 2>&1; then \
			echo "$$mod" >> $(RESULT_DIR)/success; \
		else \
			echo "$$mod" >> $(RESULT_DIR)/failed; \
		fi; \
	done
	@$(MAKE) report

# Initialize result tracking for single mode
init_results:
	@mkdir -p $(RESULT_DIR)
	@rm -f $(RESULT_DIR)/success $(RESULT_DIR)/failed
	@touch $(RESULT_DIR)/success $(RESULT_DIR)/failed

# Report for single mode build
report:
	@echo ""
	@echo "=========================================="
	@echo "       BUILD SUMMARY REPORT"
	@echo "=========================================="
	@echo "Mode: $(if $(filter 0,$(PIPELINE)),Fixed-Delay,Pipeline) (PIPELINE=$(PIPELINE))"
	@echo ""
	@if [ -s $(RESULT_DIR)/success ]; then \
		echo "[SUCCESS] The following modules built successfully:"; \
		cat $(RESULT_DIR)/success | sed 's/^/  ✓ /'; \
	fi
	@if [ -s $(RESULT_DIR)/failed ]; then \
		echo ""; \
		echo "[FAILED] The following modules failed to build:"; \
		cat $(RESULT_DIR)/failed | sed 's/^/  ✗ /'; \
	fi
	@if [ ! -s $(RESULT_DIR)/success ] && [ ! -s $(RESULT_DIR)/failed ]; then \
		echo "No modules were built."; \
	fi
	@echo ""
	@echo "Total: $$(wc -l < $(RESULT_DIR)/success 2>/dev/null | tr -d ' ') succeeded, $$(wc -l < $(RESULT_DIR)/failed 2>/dev/null | tr -d ' ') failed"
	@echo "=========================================="
	@rm -rf $(RESULT_DIR)

# Report for both modes
report-all-modes:
	@echo ""
	@echo "##########################################"
	@echo "#     COMPLETE TEST SUMMARY REPORT      #"
	@echo "##########################################"
	@echo ""
	@echo "=== PIPELINE MODE (PIPELINE=1) ==="
	@if [ -s $(RESULT_DIR)/success_pipeline ]; then \
		echo "[SUCCESS]"; \
		cat $(RESULT_DIR)/success_pipeline | sed 's/^/  ✓ /'; \
	fi
	@if [ -s $(RESULT_DIR)/failed_pipeline ]; then \
		echo "[FAILED]"; \
		cat $(RESULT_DIR)/failed_pipeline | sed 's/^/  ✗ /'; \
	fi
	@if [ ! -s $(RESULT_DIR)/success_pipeline ] && [ ! -s $(RESULT_DIR)/failed_pipeline ]; then \
		echo "No modules tested."; \
	fi
	@echo ""
	@echo "=== FIXED-DELAY MODE (PIPELINE=0) ==="
	@if [ -s $(RESULT_DIR)/success_fixed ]; then \
		echo "[SUCCESS]"; \
		cat $(RESULT_DIR)/success_fixed | sed 's/^/  ✓ /'; \
	fi
	@if [ -s $(RESULT_DIR)/failed_fixed ]; then \
		echo "[FAILED]"; \
		cat $(RESULT_DIR)/failed_fixed | sed 's/^/  ✗ /'; \
	fi
	@if [ ! -s $(RESULT_DIR)/success_fixed ] && [ ! -s $(RESULT_DIR)/failed_fixed ]; then \
		echo "No modules tested."; \
	fi
	@echo ""
	@echo "##########################################"
	@echo "Pipeline Mode:  $$(wc -l < $(RESULT_DIR)/success_pipeline 2>/dev/null | tr -d ' ') passed, $$(wc -l < $(RESULT_DIR)/failed_pipeline 2>/dev/null | tr -d ' ') failed"
	@echo "Fixed-Delay:    $$(wc -l < $(RESULT_DIR)/success_fixed 2>/dev/null | tr -d ' ') passed, $$(wc -l < $(RESULT_DIR)/failed_fixed 2>/dev/null | tr -d ' ') failed"
	@echo "##########################################"
	@rm -rf $(RESULT_DIR)

# Clean all testbench directories
clean: clean-all

clean-all:
	@for mod in $(ACTIVE_MODULES); do \
		$(MAKE) -C tb/$$mod\_tb clean 2>/dev/null || true; \
	done
	@rm -rf $(RESULT_DIR)
	@echo "Cleaned enabled testbench directories"

# Individual module compilation with result tracking
$(ACTIVE_MODULES):
	@if $(MAKE) -C tb/$@_tb sim PIPELINE=$(PIPELINE) 2>&1; then \
		echo "$@" >> $(RESULT_DIR)/success; \
	else \
		echo "$@" >> $(RESULT_DIR)/failed; \
	fi

# Individual module cleanup: make clean-float_to_int
clean-%:
	@echo "Cleaning testbench: $*"
	@$(MAKE) -C tb/$*_tb clean 2>/dev/null || true
