module ultrazed_aes50_top #(
    parameter bit MCK_24M576 = 0,
    parameter bit ENABLE_FEC = 1
) (
    input wire mclk_in, rmii_refclk, sync_in, rmii_crs_dv,
    input wire [1:0] rmii_rxd,
    output wire sync_out, dac_bclk, dac_lrck, dac_sd, rmii_tx_en,
    output wire [1:0] rmii_txd,
    output wire mdc,
    inout wire mdio
);
    timeunit 1ns;
    timeprecision 1ps;

    wire mclk_buffered, rmii_clk, audio_raw, audio_clk, feedback, feedback_buffered, audio_locked;
    (* MARK_DEBUG = "TRUE" *) wire [3:0] status;
    BUFG mclk_input_buffer (.I(mclk_in), .O(mclk_buffered));
    BUFG rmii_input_buffer (.I(rmii_refclk), .O(rmii_clk));
    // Allow the external MCK to settle for 2^19 RMII cycles before MMCM startup.
    (* ASYNC_REG = "TRUE" *) logic [1:0] lock_sync = 0;
    logic [19:0] startup = 0;
    always_ff @(posedge rmii_clk) begin
        lock_sync <= {lock_sync[0], audio_locked};
        // A persistent loss of lock wraps the counter and retries MMCM reset.
        if (startup[19] && lock_sync[1]) startup <= 20'h80000;
        else startup <= startup + 1'b1;
    end
    // UltraScale+ VCO minimum is 800 MHz. Use 983.040 MHz and divide by 20.
    MMCME4_BASE #(
        .CLKIN1_PERIOD(MCK_24M576 ? 40.690104 : 81.380208),
        .CLKFBOUT_MULT_F(MCK_24M576 ? 40.0 : 80.0),
        .DIVCLK_DIVIDE(1), .CLKOUT0_DIVIDE_F(20.0)
    ) audio_mmcm (
        .CLKIN1(mclk_buffered), .CLKFBIN(feedback_buffered), .CLKFBOUT(feedback),
        .CLKOUT0(audio_raw), .LOCKED(audio_locked), .PWRDWN(1'b0), .RST(!startup[19])
    );
    BUFG audio_feedback_buffer (.I(feedback), .O(feedback_buffered));
    BUFG audio_clock_buffer (.I(audio_raw), .O(audio_clk));

    aes50_bench_core #(.MASTER(0), .USE_ADC(0), .ENABLE_FEC(ENABLE_FEC)) core (
        .audio_clk, .audio_clock_locked(audio_locked), .rmii_clk, .rmii_clock_locked(1'b1),
        .sync_in, .adc_sd(1'b0), .external_phy_link(1'b0), .rmii_crs_dv,
        .rmii_rx_er(1'b0), .rmii_rxd,
        .sync_out, .dac_bclk, .dac_lrck, .dac_sd, .rmii_tx_en, .rmii_txd,
        .mdc, .mdio, .status
    );
endmodule
