module tb_sync;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0;
    always #10 clk = ~clk;
    logic tx_rst = 1, rx_rst = 1, sync_in = 0;
    wire sync_out, locked, assm;
    logic sync_ref [0:63];
    logic [1:0] rx_ref [0:88];
    logic [2:0] jitter [0:383];
    localparam integer RX_PIPE = 2;

    aes50_sync_tx tx (.clk, .rst(tx_rst), .sync_out, .sample_ce(), .assm());
    aes50_sync_rx rx (.clk, .rst(rx_rst), .sync_in, .locked, .assm);

    task automatic rx_vector(input integer scenario, input integer length);
        @(negedge clk);
        rx_rst = 1;
        sync_in = 0;
        @(negedge clk);
        rx_rst = 0;
        for (int i = 0; i < length + RX_PIPE; i++) begin
            if (scenario < 0) sync_in = i < 64 ? sync_ref[i] : 1'b0;
            else sync_in = i < length ? jitter[scenario*128+i][2] : 1'b0;
            @(posedge clk); #1;
            if (i >= RX_PIPE) begin
                if (scenario < 0) begin
                    if ({locked, assm} !== rx_ref[i-RX_PIPE])
                        $fatal(1, "sync RX tick %0d", i-RX_PIPE);
                end else if ({locked, assm} !== jitter[scenario*128+i-RX_PIPE][1:0])
                    $fatal(1, "jitter case %0d tick %0d", scenario, i-RX_PIPE);
            end
            @(negedge clk);
        end
    endtask

    initial begin
        $readmemh("sim/vectors/sync.hex", sync_ref);
        $readmemh("sim/vectors/sync_receive.hex", rx_ref);
        $readmemh("sim/vectors/sync_jitter.hex", jitter);
        fork
            begin
                @(negedge clk); tx_rst = 0;
                for (int tick = 0; tick < 2*2097152 + 48; tick++) begin
                    #1;
                    if (tick >= 2097152-16 && tick < 2097152+48) begin
                        if (sync_out !== sync_ref[tick-2097152+16]) $fatal(1, "first ASSM");
                    end else if (tick >= 2*2097152-16) begin
                        if (sync_out !== sync_ref[tick-2*2097152+16]) $fatal(1, "second ASSM");
                    end else if (sync_out !== sync_ref[tick%16]) $fatal(1, "regular sync");
                    @(negedge clk);
                end
            end
            begin
                rx_vector(-1, 89);
                for (int scenario = 0; scenario < 3; scenario++) rx_vector(scenario, 128);
            end
        join
        $display("PASS sync TX, RX, watchdog and jitter");
        $finish;
    end
endmodule
