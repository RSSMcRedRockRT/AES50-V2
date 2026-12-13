.PHONY: sim-verilator sim-vcs sim-iverilog sim-demo vectors check-vectors compare-v2
.PHONY: sim-sync sim-i2s sim-frame sim-rmii sim-cdc sim-top

TOP := tb_pcm_loopback
sim-verilator:
	mkdir -p build/sim
	verilator --binary --timing --top-module $(TOP) --Mdir build/sim/verilator -f sim/rtl.f
	build/sim/verilator/V$(TOP)

sim-vcs:
	mkdir -p build/sim
	vcs -full64 -sverilog -f sim/rtl.f -top $(TOP) -Mdir=build/sim/vcs-csrc -o build/sim/simv -l build/sim/vcs-compile.log
	cd build/sim && ./simv -l vcs-run.log

sim-iverilog:
	mkdir -p build/sim
	iverilog -g2012 -Wall -s $(TOP) -o build/sim/pcm.vvp -f sim/rtl.f
	vvp build/sim/pcm.vvp

sim-demo:
	mkdir -p build/sim
	iverilog -g2012 -Wall -s tb_demo_blocks -o build/sim/demo.vvp rtl/pcm_test_tone.sv rtl/rmii_tx.sv sim/testbench/tb_demo_blocks.sv
	vvp build/sim/demo.vvp

vectors:
	python3 -B -m sw.vectors

sim-sync:
	mkdir -p build/sim
	iverilog -g2012 -s tb_sync -o build/sim/sync.vvp rtl/aes50_sync.sv sim/testbench/tb_sync.sv
	vvp build/sim/sync.vvp

sim-i2s:
	mkdir -p build/sim
	iverilog -g2012 -s tb_i2s -o build/sim/i2s.vvp rtl/aes50_i2s.sv sim/testbench/tb_i2s.sv
	vvp build/sim/i2s.vvp

sim-frame:
	mkdir -p build/sim
	iverilog -g2012 -s tb_frame -o build/sim/frame.vvp rtl/aes50_frame.sv rtl/rmii_tx.sv sim/testbench/tb_frame.sv
	vvp build/sim/frame.vvp

sim-rmii: sim-frame
	iverilog -g2012 -s tb_rmii -o build/sim/rmii.vvp rtl/rmii_rx.sv sim/testbench/tb_rmii.sv
	vvp build/sim/rmii.vvp

sim-cdc:
	mkdir -p build/sim
	iverilog -g2012 -s tb_cdc -o build/sim/cdc.vvp rtl/aes50_cdc.sv sim/testbench/tb_cdc.sv
	vvp build/sim/cdc.vvp

TOP_RTL := rtl/aes50_sync.sv rtl/aes50_i2s.sv rtl/aes50_frame.sv rtl/rmii_tx.sv rtl/rmii_rx.sv rtl/aes50_cdc.sv rtl/aes50_endpoint.sv
sim-top:
	mkdir -p build/sim
	iverilog -g2012 -s tb_top -o build/sim/top.vvp $(TOP_RTL) sim/testbench/tb_top.sv
	vvp build/sim/top.vvp
	iverilog -g2012 -s tb_top -Ptb_top.FAULT=1 -o build/sim/top-fault.vvp $(TOP_RTL) sim/testbench/tb_top.sv
	vvp build/sim/top-fault.vvp

check-vectors:
	python3 -B -m sw.vectors --check

GHDL ?= ghdl
compare-v2:
	@test -n "$(V2_SRC)" || { echo "usage: make compare-v2 V2_SRC=/path/to/checkout [GHDL=/path/to/ghdl]" >&2; exit 2; }
	python3 -B -m sw.compare_v2 --ghdl "$(GHDL)" -- "$(V2_SRC)"
