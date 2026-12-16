module vcu108_aes50_top #(
    parameter bit USE_ADC = 1,
    parameter bit MCK_24M576 = 0
) (
    input wire mclk_in, rmii_refclk, sync_in, adc_sd, rmii_crs_dv,
    input wire [1:0] rmii_rxd,
    output wire sync_out, dac_bclk, dac_lrck, dac_sd, rmii_tx_en,
    output wire [1:0] rmii_txd,
    output wire mdc,
    inout wire mdio,
    output wire [3:0] status
);
    timeunit 1ns;
    timeprecision 1ps;

    wire mclk_buffered, rmii_clk, audio_raw, audio_clk, feedback, feedback_buffered, audio_locked;
    wire rmii_ref_buffered, rmii_raw, rmii_feedback, rmii_feedback_buffered, rmii_locked;
    BUFG mclk_input_buffer (.I(mclk_in), .O(mclk_buffered));
    IBUF rmii_input_buffer (.I(rmii_refclk), .O(rmii_ref_buffered));
    MMCME3_BASE #(
        .CLKIN1_PERIOD(20.0), .CLKFBOUT_MULT_F(16.0),
        .CLKOUT0_DIVIDE_F(16.0)
    ) rmii_mmcm (
        .CLKIN1(rmii_ref_buffered), .CLKFBIN(rmii_feedback_buffered), .CLKFBOUT(rmii_feedback),
        .CLKOUT0(rmii_raw), .LOCKED(rmii_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG rmii_feedback_buffer (.I(rmii_feedback), .O(rmii_feedback_buffered));
    BUFG rmii_clock_buffer (.I(rmii_raw), .O(rmii_clk));
    // VCO = 786.432 MHz, CLKOUT = 49.152 MHz for either supported MCK.
    MMCME3_BASE #(
        .CLKIN1_PERIOD(MCK_24M576 ? 40.690104 : 81.380208),
        .CLKFBOUT_MULT_F(MCK_24M576 ? 32.0 : 64.0),
        .DIVCLK_DIVIDE(1), .CLKOUT0_DIVIDE_F(16.0)
    ) audio_mmcm (
        .CLKIN1(mclk_buffered), .CLKFBIN(feedback_buffered), .CLKFBOUT(feedback),
        .CLKOUT0(audio_raw), .LOCKED(audio_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG audio_feedback_buffer (.I(feedback), .O(feedback_buffered));
    BUFG audio_clock_buffer (.I(audio_raw), .O(audio_clk));

    // Capture a complete RMII symbol before CRS_DV fans out into the frame logic.
    (* IOB = "TRUE" *) logic [2:0] rmii_rx_symbol = '0;
    always_ff @(posedge rmii_clk)
        rmii_rx_symbol <= {rmii_crs_dv, rmii_rxd};

    aes50_bench_core #(.MASTER(1), .USE_ADC(USE_ADC)) core (
        .audio_clk, .audio_clock_locked(audio_locked), .rmii_clk, .rmii_clock_locked(rmii_locked),
        .sync_in, .adc_sd, .external_phy_link(1'b0),
        .rmii_crs_dv(rmii_rx_symbol[2]), .rmii_rx_er(1'b0),
        .rmii_rxd(rmii_rx_symbol[1:0]),
        .sync_out, .dac_bclk, .dac_lrck, .dac_sd, .rmii_tx_en, .rmii_txd,
        .mdc, .mdio, .status
    );
endmodule
