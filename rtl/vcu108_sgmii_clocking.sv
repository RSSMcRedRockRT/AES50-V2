module vcu108_sgmii_clocking (
    input wire refclk625_p,
    input wire refclk625_n,
    input wire reset,
    output wire clk125,
    output wire clk312,
    output wire clk625,
    output wire idelay_ready,
    output wire locked
);
    timeunit 1ns;
    timeprecision 1ps;

    wire refclk625;
    wire feedback_raw, feedback;
    wire clk125_raw, clk625_raw;
    wire mmcm_locked;
    (* ASYNC_REG = "TRUE" *) reg [3:0] idelay_reset_pipe = 4'hf;

    IBUFGDS refclk_buffer (
        .I(refclk625_p), .IB(refclk625_n), .O(refclk625)
    );
    MMCME3_ADV #(
        .BANDWIDTH("OPTIMIZED"),
        .CLKFBOUT_MULT_F(2.0),
        .CLKIN1_PERIOD(1.6),
        .DIVCLK_DIVIDE(2),
        .CLKOUT0_DIVIDE_F(5.0),
        .CLKOUT2_DIVIDE(1),
        .STARTUP_WAIT("FALSE")
    ) sgmii_mmcm (
        .CLKIN1(refclk625), .CLKIN2(1'b0), .CLKINSEL(1'b1),
        .CLKFBIN(feedback), .CLKFBOUT(feedback_raw), .CLKFBOUTB(),
        .CLKOUT0(clk125_raw), .CLKOUT0B(),
        .CLKOUT1(), .CLKOUT1B(),
        .CLKOUT2(clk625_raw), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6(),
        .DADDR(7'b0), .DCLK(1'b0), .DEN(1'b0), .DI(16'b0), .DO(),
        .DRDY(), .DWE(1'b0), .PSCLK(1'b0), .PSEN(1'b0),
        .PSINCDEC(1'b0), .PSDONE(), .LOCKED(mmcm_locked),
        .CLKINSTOPPED(), .CLKFBSTOPPED(), .PWRDWN(1'b0), .RST(reset)
    );

    BUFG feedback_buffer (.I(feedback_raw), .O(feedback));
    BUFG clk125_buffer (.I(clk125_raw), .O(clk125));
    BUFGCE_DIV #(.BUFGCE_DIVIDE(2)) clk312_buffer (
        .I(clk625_raw), .CE(1'b1), .CLR(1'b0), .O(clk312)
    );
    BUFG clk625_buffer (.I(clk625_raw), .O(clk625));

    always @(posedge clk312 or posedge reset) begin
        if (reset) idelay_reset_pipe <= 4'hf;
        else idelay_reset_pipe <= {idelay_reset_pipe[2:0], ~mmcm_locked};
    end

    IDELAYCTRL #(.SIM_DEVICE("ULTRASCALE")) idelay_controller (
        .REFCLK(clk312), .RST(idelay_reset_pipe[3]), .RDY(idelay_ready)
    );

    assign locked = mmcm_locked && idelay_ready;
endmodule
