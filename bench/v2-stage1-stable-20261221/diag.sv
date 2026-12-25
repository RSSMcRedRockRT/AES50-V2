module ultrazed_aes50_top #(
    parameter bit MCK_24M576 = 0,
    parameter bit ENABLE_FEC = 1
) (
    input wire user_sys_clk_p, user_sys_clk_n, mclk_in, rmii_refclk, sync_in, rmii_crs_dv,
    input wire [1:0] rmii_rxd,
    output wire sync_out, dac_bclk, dac_lrck, dac_sd, rmii_tx_en,
    output wire [1:0] rmii_txd,
    output wire mdc,
    inout wire mdio
);
    timeunit 1ns;
    timeprecision 1ps;

    wire [175:0] history; wire mclk_buffered, rmii_clk, audio_raw, audio_clk, feedback, feedback_buffered, audio_locked;
    (* MARK_DEBUG = "TRUE" *) wire [3:0] status;
    BUFG mclk_input_buffer (.I(mclk_in), .O(mclk_buffered));
    BUFG rmii_input_buffer (.I(rmii_refclk), .O(rmii_clk));
    wire intermediate_raw, intermediate_clk, ref_locked, ref_fb, ref_fb_buf;
    wire sys_raw, debug_clk;
    MMCME4_BASE #(
        .CLKIN1_PERIOD(3.333333), .CLKFBOUT_MULT_F(16.0),
        .DIVCLK_DIVIDE(5), .CLKOUT0_DIVIDE_F(5.0)
    ) ref_mmcm (
        .CLKIN1(sys_raw), .CLKFBIN(ref_fb_buf), .CLKFBOUT(ref_fb),
        .CLKOUT0(intermediate_raw), .LOCKED(ref_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG ref_feedback (.I(ref_fb), .O(ref_fb_buf));
    BUFG ref_clock (.I(intermediate_raw), .O(intermediate_clk));
    MMCME4_BASE #(
        .CLKIN1_PERIOD(5.208333), .CLKFBOUT_MULT_F(32.0),
        .DIVCLK_DIVIDE(5), .CLKOUT0_DIVIDE_F(25.0)
    ) audio_mmcm (
        .CLKIN1(intermediate_clk), .CLKFBIN(feedback_buffered), .CLKFBOUT(feedback),
        .CLKOUT0(audio_raw), .LOCKED(audio_locked), .PWRDWN(1'b0), .RST(!ref_locked)
    );
    BUFG audio_feedback_buffer (.I(feedback), .O(feedback_buffered));
    BUFG audio_clock_buffer (.I(audio_raw), .O(audio_clk));

    aes50_bench_core #(.MASTER(0), .USE_ADC(0), .ENABLE_FEC(ENABLE_FEC)) core (
        .audio_clk, .audio_clock_locked(audio_locked), .rmii_clk, .rmii_clock_locked(1'b1),
        .sync_in, .adc_sd(1'b0), .external_phy_link(1'b0), .rmii_crs_dv,
        .rmii_rx_er(1'b0), .rmii_rxd,
        .sync_out, .dac_bclk, .dac_lrck, .dac_sd, .rmii_tx_en, .rmii_txd,
        .history, .mdc, .mdio, .status
    );




    IBUFDS sys_buf (.I(user_sys_clk_p), .IB(user_sys_clk_n), .O(sys_raw));
    BUFGCE_DIV #(.BUFGCE_DIVIDE(2)) divider (.I(sys_raw), .CE(1'b1), .CLR(1'b0), .O(debug_clk));
    logic [2:0] audio_activity = 0, rmii_activity = 0;
    always_ff @(posedge audio_clk) audio_activity <= audio_activity + 1'b1;
    always_ff @(posedge rmii_clk) rmii_activity <= rmii_activity + 1'b1;

    (* ASYNC_REG="TRUE" *) logic [15:0] meta, observed;
    always_ff @(posedge debug_clk) begin
        meta <= {audio_activity[2], mdc, rmii_tx_en, rmii_rxd, rmii_crs_dv, dac_sd, dac_lrck, dac_bclk, sync_out, sync_in, mclk_buffered, status};
        observed <= meta;
    end
    (* ASYNC_REG="TRUE" *) logic [1:0] ref_seen;
    always_ff @(posedge debug_clk) ref_seen <= {ref_seen[0], rmii_activity[2]};
    (* ASYNC_REG="TRUE" *) logic [175:0] meta_history, synced_history;
    logic [175:0] observed_history;
    function automatic logic [15:0] ungray(input logic [15:0] value);
        for (int i = 0; i < 16; i++) ungray[i] = ^(value >> i);
    endfunction
    logic [15:0] losses = 0;
    logic [3:0] seen = 0;
    logic previous_lock = 0;
    always_ff @(posedge debug_clk) begin
        meta_history <= history;
        synced_history <= meta_history;
        for (int i = 0; i < 11; i++)
            observed_history[16*i+:16] <= ungray(synced_history[16*i+:16]);
        seen <= seen | observed[3:0];
        previous_lock <= observed[0];
        if (previous_lock && !observed[0]) losses <= losses + 1'b1;
    end
    rx_ila capture (.clk(debug_clk), .probe0(observed_history), .probe1(observed), .probe2(seen), .probe3(losses), .probe4(ref_seen[1]));
endmodule
