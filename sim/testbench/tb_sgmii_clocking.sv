module tb_sgmii_clocking;
    timeunit 1ns;
    timeprecision 1ps;

    logic refclk_p = 0;
    logic reset = 1;
    wire clk125, clk312, clk625, idelay_ready, locked;
    always #0.800 refclk_p = ~refclk_p;

    vcu108_sgmii_clocking dut (
        .refclk625_p(refclk_p), .refclk625_n(~refclk_p), .reset,
        .clk125, .clk312, .clk625, .idelay_ready, .locked
    );

    task automatic check_period(input integer clock_id, input realtime expected);
        realtime first_edge, actual;
        case (clock_id)
            125: begin
                @(posedge clk125); first_edge = $realtime;
                repeat (100) @(posedge clk125);
            end
            312: begin
                @(posedge clk312); first_edge = $realtime;
                repeat (100) @(posedge clk312);
            end
            625: begin
                @(posedge clk625); first_edge = $realtime;
                repeat (100) @(posedge clk625);
            end
        endcase
        actual = ($realtime - first_edge) / 100;
        if (actual < expected * 0.999 || actual > expected * 1.001)
            $fatal(1, "%0d MHz clock period %0.6f ns expected %0.6f ns", clock_id, actual, expected);
    endtask

    initial begin
        #100;
        reset = 0;
        wait (locked);
        check_period(125, 8.000);
        check_period(312, 3.200);
        check_period(625, 1.600);
        if (!idelay_ready) $fatal(1, "IDELAYCTRL did not become ready");
        $display("PASS VCU108 SGMII clocking: 625 MHz input, 312.5 MHz IDELAY, 125 MHz GMII");
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "SGMII clock startup timed out");
    end
endmodule
