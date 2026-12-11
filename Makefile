.PHONY: sim-verilator sim-vcs sim-iverilog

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
