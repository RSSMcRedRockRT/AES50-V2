.PHONY: sim-verilator sim-vcs sim-iverilog vectors check-vectors compare-v2
.PHONY: sim-sync sim-i2s sim-frame sim-rmii sim-cdc sim-top sim-mdio sim-sgmii-bridge sim-sgmii-clocks sim-top-sgmii
.PHONY: sim-sgmii-serial
VIVADO_BIN ?= /opt/Xilinx/2025.2/Vivado/bin

TOP := tb_i2s
I2S_RTL := rtl/aes50_i2s.sv sim/testbench/tb_i2s.sv
sim-verilator:
	mkdir -p build/sim
	verilator --binary --timing --top-module $(TOP) --Mdir build/sim/verilator $(I2S_RTL)
	build/sim/verilator/V$(TOP)

sim-vcs:
	mkdir -p build/sim
	vcs -full64 -sverilog $(I2S_RTL) -top $(TOP) -Mdir=build/sim/vcs-csrc -o build/sim/simv -l build/sim/vcs-compile.log
	build/sim/simv -l build/sim/vcs-run.log

sim-iverilog:
	mkdir -p build/sim
	iverilog -g2012 -Wall -s $(TOP) -o build/sim/default.vvp $(I2S_RTL)
	vvp build/sim/default.vvp

vectors:
	python3 -B -m sw.vectors

sim-sync:
	mkdir -p build/sim
	iverilog -g2012 -s tb_sync -o build/sim/sync.vvp rtl/aes50_sync.sv sim/testbench/tb_sync.sv
	vvp build/sim/sync.vvp

sim-i2s:
	mkdir -p build/sim
	iverilog -g2012 -s tb_i2s -o build/sim/i2s.vvp $(I2S_RTL)
	vvp build/sim/i2s.vvp

.PHONY: sim-header
HEADER_RX := bench/v2-stage1-stable-20261221
sim-header:
	mkdir -p build/sim
	python3 -B -m sim.header_vectors
	iverilog -g2012 -s tb_header -o build/sim/header.vvp rtl/aes50_frame.sv sim/testbench/tb_header.sv
	vvp build/sim/header.vvp
	iverilog -g2012 -s tb_header_fifo -o build/sim/header-fifo.vvp $(HEADER_RX)/sync.sv $(HEADER_RX)/endpoint.sv rtl/aes50_i2s.sv rtl/aes50_cdc.sv rtl/aes50_frame.sv rtl/rmii_tx.sv rtl/rmii_rx.sv sim/testbench/tb_header_fifo.sv
	vvp build/sim/header-fifo.vvp

.PHONY: sim-fec
sim-fec:
	mkdir -p build/sim
	python3 -B -m sim.fec_vectors
	iverilog -g2012 -s tb_fec -o build/sim/fec.vvp rtl/aes50_frame.sv sim/testbench/tb_fec.sv
	vvp build/sim/fec.vvp

sim-frame: sim-header sim-fec
	mkdir -p build/sim
	iverilog -g2012 -s tb_frame -o build/sim/frame.vvp rtl/aes50_frame.sv rtl/rmii_tx.sv sim/testbench/tb_frame.sv
	vvp build/sim/frame.vvp

sim-rmii: sim-frame
	iverilog -g2012 -s tb_rmii_tx -o build/sim/rmii_tx.vvp rtl/rmii_tx.sv sim/testbench/tb_rmii_tx.sv
	vvp build/sim/rmii_tx.vvp
	iverilog -g2012 -s tb_rmii -o build/sim/rmii.vvp rtl/rmii_rx.sv sim/testbench/tb_rmii.sv
	vvp build/sim/rmii.vvp

sim-cdc:
	mkdir -p build/sim
	iverilog -g2012 -s tb_cdc -o build/sim/cdc.vvp rtl/aes50_cdc.sv sim/testbench/tb_cdc.sv
	vvp build/sim/cdc.vvp

sim-mdio:
	mkdir -p build/sim
	iverilog -g2012 -s tb_lan8720_mdio -o build/sim/mdio.vvp rtl/lan8720_mdio.sv sim/testbench/tb_lan8720_mdio.sv
	vvp build/sim/mdio.vvp

sim-sgmii-bridge:
	mkdir -p build/sim
	iverilog -g2012 -s tb_rmii_gmii_bridge -o build/sim/sgmii-bridge.vvp rtl/aes50_cdc.sv rtl/rmii_gmii_bridge.sv sim/testbench/tb_rmii_gmii_bridge.sv
	vvp build/sim/sgmii-bridge.vvp
	iverilog -g2012 -s tb_rmii_gmii_bridge -Ptb_rmii_gmii_bridge.RMII_HALF_PERIOD=10.002 -o build/sim/sgmii-bridge.vvp rtl/aes50_cdc.sv rtl/rmii_gmii_bridge.sv sim/testbench/tb_rmii_gmii_bridge.sv
	vvp build/sim/sgmii-bridge.vvp
	iverilog -g2012 -s tb_rmii_gmii_bridge -Ptb_rmii_gmii_bridge.RMII_HALF_PERIOD=9.998 -o build/sim/sgmii-bridge.vvp rtl/aes50_cdc.sv rtl/rmii_gmii_bridge.sv sim/testbench/tb_rmii_gmii_bridge.sv
	vvp build/sim/sgmii-bridge.vvp

sim-sgmii-clocks:
	mkdir -p build/sim/sgmii-clock-run
	cd build/sim/sgmii-clock-run && $(VIVADO_BIN)/xvlog -sv ../../../rtl/vcu108_sgmii_clocking.sv ../../../sim/testbench/tb_sgmii_clocking.sv && $(VIVADO_BIN)/xvlog $(VIVADO_BIN)/../data/verilog/src/glbl.v && $(VIVADO_BIN)/xelab -L unisims_ver work.tb_sgmii_clocking work.glbl -snapshot tb_sgmii_clocking_snapshot && $(VIVADO_BIN)/xsim tb_sgmii_clocking_snapshot -runall

sim-sgmii-serial:
	$(VIVADO_BIN)/vivado -mode batch -nolog -nojournal -source sim/simulate_sgmii_serial.tcl

TOP_RTL := rtl/aes50_sync.sv rtl/aes50_i2s.sv rtl/aes50_frame.sv rtl/rmii_tx.sv rtl/rmii_rx.sv rtl/aes50_cdc.sv rtl/aes50_endpoint.sv
sim-top:
	mkdir -p build/sim
	iverilog -g2012 -s tb_top -o build/sim/top.vvp $(TOP_RTL) sim/testbench/tb_top.sv
	vvp build/sim/top.vvp
	iverilog -g2012 -s tb_top -Ptb_top.FAULT=1 -o build/sim/top-fault.vvp $(TOP_RTL) sim/testbench/tb_top.sv
	vvp build/sim/top-fault.vvp

sim-top-sgmii:
	mkdir -p build/sim
	iverilog -g2012 -s tb_top -Ptb_top.SGMII_BRIDGE=1 -o build/sim/top-sgmii.vvp $(TOP_RTL) rtl/rmii_gmii_bridge.sv sim/testbench/tb_top.sv
	vvp build/sim/top-sgmii.vvp

check-vectors:
	python3 -B -m sw.vectors --check

GHDL ?= ghdl
compare-v2:
	@test -n "$(V2_SRC)" || { echo "usage: make compare-v2 V2_SRC=/path/to/checkout [GHDL=/path/to/ghdl]" >&2; exit 2; }
	python3 -B -m sw.compare_v2 --ghdl "$(GHDL)" -- "$(V2_SRC)"

.PHONY: sim-music
sim-music:
	python3 -B -m sim.music_regression
