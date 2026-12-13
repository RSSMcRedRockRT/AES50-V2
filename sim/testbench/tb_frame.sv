module tb_frame;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, rst = 1;
    always #10 clk = ~clk;
    logic block_valid = 0, rx_en = 0;
    logic [1:0] rx_d = 0;
    logic [288:0] block_in = 0;
    wire block_ready, body_valid, body_ready, body_last, tx_en, underflow;
    wire [7:0] body_byte;
    wire [1:0] tx_d;
    wire accepted, rejected;
    wire [288:0] block_out;
    wire [3:0] parity_rows;
    logic [320:0] tx_ref [0:1], rx_ref [0:1];
    logic [2:0] tx_pins [0:18317];
    logic [3:0] rx_pins [0:18317], fault_pins [0:17447];
    logic [5:0] fault_ref [0:2];
    integer ti = 0, ri = 0, fi = 0;

    aes50_frame_tx tx (.clk, .rst, .block_valid, .block_ready, .block_data(block_in),
        .body_valid, .body_ready, .body_byte, .body_last);
    rmii_tx phy_tx (.clk, .rst, .in_valid(body_valid), .in_ready(body_ready), .in_data(body_byte),
        .in_last(body_last), .tx_en, .txd(tx_d), .underflow);
    aes50_frame_rx rx (.clk, .rst, .valid(rx_en), .error(1'b0), .dibit(rx_d),
        .accepted, .rejected, .block_data(block_out), .parity_rows);

    initial begin
        $readmemh("sim/vectors/tx_cdc_after.hex", tx_ref);
        $readmemh("sim/vectors/rx_cdc_before.hex", rx_ref);
        $readmemh("sim/vectors/rmii_tx.hex", tx_pins);
        $readmemh("sim/vectors/rmii_rx.hex", rx_pins);
        $readmemh("sim/vectors/frame_fault_input.hex", fault_pins);
        $readmemh("sim/vectors/frame_fault_result.hex", fault_ref);
        repeat (2) @(negedge clk); rst = 0;
        for (int cycle = 0; cycle < 18318; cycle++) begin
            block_valid = ti < 2 && cycle+1 == int'(tx_ref[ti][320:289]);
            if (block_valid) begin
                if (!block_ready) $fatal(1, "TX blocked");
                block_in = tx_ref[ti][288:0];
                ti++;
            end
            {rx_en, rx_d} = rx_pins[cycle][2:0];
            @(posedge clk); #1;
            if ({tx_en, tx_d} !== tx_pins[cycle] || underflow) $fatal(1, "TX cycle %0d", cycle);
            if (rejected || accepted !== (ri < 2 && cycle == int'(rx_ref[ri][320:289])))
                $fatal(1, "RX event cycle %0d accepted=%b rejected=%b", cycle, accepted, rejected);
            if (accepted) begin
                if ({parity_rows, block_out} !== {4'd0, rx_ref[ri][288:0]}) $fatal(1, "RX block %0d", ri);
                ri++;
            end
            @(negedge clk);
        end
        if (ti != 2 || ri != 2) $fatal(1, "missing block");
        for (int cycle = 0; cycle < 17448; cycle++) begin
            {rx_en, rx_d} = fault_pins[cycle][2:0];
            @(posedge clk); #1;
            if (cycle != 0 && fault_pins[cycle-1][2] && !rx_en) begin
                if ({accepted, rejected, (accepted ? parity_rows : 4'd0)} !== fault_ref[fi])
                    $fatal(1, "RX fault %0d", fi);
                if (accepted && block_out !== rx_ref[0][288:0]) $fatal(1, "parity error changed PCM");
                fi++;
            end else if (accepted || rejected) $fatal(1, "unexpected RX event");
            @(negedge clk);
        end
        if (fi != 3) $fatal(1, "missing fault vectors");
        $display("PASS AES50 frame TX/RX, bad FCS, parity-only diagnostic and short frame");
        $finish;
    end
endmodule
