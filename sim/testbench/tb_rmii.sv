module tb_rmii;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, rst = 1;
    always #10 clk = ~clk;
    logic [3:0] pins = 0;
    wire valid, error;
    wire [1:0] dibit;
    logic [3:0] ideal [0:18317];
    logic [7:0] tail [0:18317];
    logic [3:0] expected;
    rmii_rx dut (.clk, .rst, .crs_dv(pins[2]), .rx_er(pins[3]), .rxd(pins[1:0]), .valid, .error, .dibit);

    initial begin
        $readmemh("sim/vectors/rmii_rx.hex", ideal);
        $readmemh("sim/vectors/rmii_tail.hex", tail);
        for (int test_case = 0; test_case < 2; test_case++) begin
            repeat (2) @(negedge clk); rst = 0;
            for (int cycle = 0; cycle <= 18318; cycle++) begin
                pins = cycle == 18318 ? 0 : test_case == 0 ? ideal[cycle] : tail[cycle][7:4];
                expected = cycle == 0 ? 0 : test_case == 0 ? ideal[cycle-1] : tail[cycle-1][3:0];
                @(posedge clk);
                if ({error, valid, dibit} !== expected) $fatal(1, "RMII RX case %0d cycle %0d", test_case, cycle);
                @(negedge clk);
            end
            rst = 1;
        end
        $display("PASS RMII RX ideal, carrier lead, tail alternation and RX_ER");
        $finish;
    end
endmodule
