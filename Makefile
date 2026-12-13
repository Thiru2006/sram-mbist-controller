# SRAM MBIST controller
# Automated simulation, verification and synthesis

.RECIPEPREFIX := >
.DEFAULT_GOAL := test
.DELETE_ON_ERROR:

PYTHON ?= python3

SOURCES := $(wildcard rtl/*.sv models/*.sv)

UNIT := sram faults modes control


.PHONY: test quick $(UNIT) scaling coverage synth waves figures all


# Complete core verification
test: quick scaling coverage
>@echo "PASS: core MBIST regression"


# Individual testbenches
quick: $(UNIT)

$(UNIT): %: build/%.vvp
>vvp $<


# Compile SystemVerilog testbenches
build/%.vvp: tb/tb_%.sv $(SOURCES) | build
>iverilog -g2012 -Wall -s tb_$* -o $@ $^


# Create build directory
build:
>mkdir -p $@


# Parameterized latency verification
scaling:
>$(PYTHON) scripts/check_scaling.py


# Fault campaigns and coverage verification
coverage:
>$(PYTHON) scripts/check_reports.py coverage


# Controller-only Yosys synthesis
synth:
>$(PYTHON) scripts/check_reports.py synth


# Generate demonstration waveforms
waves: sram build/faults.vvp build/modes.vvp build/mbist.vvp
>vvp build/faults.vvp +demo
>vvp build/modes.vvp +demo
>vvp build/mbist.vvp +demo
>@echo "Waveforms in build/"


# Experimental figure reproducibility
figures:
>$(PYTHON) scripts/check_figures.py


# Complete project regression
all: test synth figures
>@echo "PASS: full MBIST regression"
