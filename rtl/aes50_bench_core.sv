module aes50_bench_core #(
    parameter bit MASTER = 1,
    parameter bit USE_ADC = 1,
    parameter bit USE_PHY_MDIO = 1,
    parameter integer SONG_SAMPLES = 0,
    parameter SONG_FILE = "song.hex"
) (
`ifdef AES50_DDR_SONG
    input wire [47:0] ddr_pcm,
    output wire ddr_tick,
`endif
    input wire audio_clk, audio_clock_locked, rmii_clk, rmii_clock_locked,
    input wire sync_in, adc_sd, rmii_crs_dv, rmii_rx_er, external_phy_link,
    input wire [1:0] rmii_rxd,
    output wire sync_out, dac_bclk, dac_lrck, dac_sd,
    output wire rmii_tx_en,
    output wire [1:0] rmii_txd,
    output wire mdc,
    inout wire mdio,
    output wire [3:0] status
);
    timeunit 1ns;
    timeprecision 1ps;

    // GSR initializes this independent of the externally supplied audio clock.
    logic [15:0] power_on = 0;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rmii_reset_pipe = '1;
    always_ff @(posedge rmii_clk or negedge rmii_clock_locked) begin
        if (!rmii_clock_locked) rmii_reset_pipe <= '1;
        else rmii_reset_pipe <= {rmii_reset_pipe[0], 1'b0};
    end
    always_ff @(posedge rmii_clk) begin
        if (rmii_reset_pipe[1]) power_on <= 0;
        else if (!(&power_on)) power_on <= power_on + 1'b1;
    end
    wire management_reset = rmii_reset_pipe[1] || !(&power_on);
    wire phy_found, phy_link;
    if (USE_PHY_MDIO) begin : lan8720_management
        (* MARK_DEBUG = "TRUE" *) wire [4:0] phy_address;
        (* MARK_DEBUG = "TRUE" *) wire [15:0] phy_id;
        lan8720_mdio phy_management (
            .clk(rmii_clk), .reset(management_reset), .mdc, .mdio,
            .found(phy_found), .link_up(phy_link), .phy_address, .phy_id
        );
    end else begin : external_management
        (* ASYNC_REG = "TRUE" *) logic [1:0] link_pipe = 0;
        always_ff @(posedge rmii_clk) begin
            if (management_reset) link_pipe <= 0;
            else link_pipe <= {link_pipe[0], external_phy_link};
        end
        assign phy_found = 1'b1;
        assign phy_link = link_pipe[1];
        assign mdc = 1'b0;
        assign mdio = 1'bz;
    end

    // Register PHY qualification before using it as an asynchronous reset.
    // Clock-lock loss still asserts reset when either input clock stops.
    wire clocks_reset = !audio_clock_locked || !rmii_clock_locked;
    logic reset_request = 1;
    always_ff @(posedge rmii_clk or posedge clocks_reset) begin
        if (clocks_reset) reset_request <= 1;
        else reset_request <= !phy_found || !phy_link;
    end
    (* ASYNC_REG = "TRUE" *) logic [2:0] audio_reset_pipe = '1;
    always_ff @(posedge audio_clk or posedge reset_request) begin
        if (reset_request) audio_reset_pipe <= '1;
        else audio_reset_pipe <= {audio_reset_pipe[1:0], 1'b0};
    end
    wire reset = audio_reset_pipe[2];
    (* MARK_DEBUG = "TRUE" *) wire locked, sample_ce;
    (* MARK_DEBUG = "TRUE" *) wire tx_overflow, rx_overflow, rejected, missing;
    (* MARK_DEBUG = "TRUE" *) wire [47:0] played_pcm;
    wire signed [23:0] test_sample;
    pcm_test_tone tone (
        .clk(audio_clk), .rst(reset), .sample_tick(sample_ce),
        .sample_valid(), .sample(test_sample)
    );

    wire pcm_tx_tick;
    wire [47:0] source_pcm;
`ifdef AES50_DDR_SONG
    assign ddr_tick = pcm_tx_tick;
    assign source_pcm = ddr_pcm;
`else
    if (SONG_SAMPLES > 0) begin : stored_music
        pcm_song_player #(.SAMPLES(SONG_SAMPLES), .MEM_FILE(SONG_FILE)) player (
            .clk(audio_clk), .reset(reset || !locked), .sample_tick(pcm_tx_tick),
            .pcm(source_pcm), .finished()
        );
    end else begin : generated_tone
        assign source_pcm = {test_sample, test_sample};
    end

`endif
    aes50_endpoint #(.MASTER(MASTER), .PCM_TEST_PORT(SONG_SAMPLES > 0 || !USE_ADC), .LOCK_TICKS(491520)) endpoint (
        .audio_clk, .rmii_clk, .reset, .sync_in, .sync_out, .locked, .sample_ce,
        .pcm_in(source_pcm), .pcm_out(played_pcm), .pcm_tx_tick,
        .codec_adc_ws(dac_lrck), .codec_adc_sd(adc_sd),
        .codec_bclk(dac_bclk), .codec_dac_ws(dac_lrck), .codec_dac_sd(dac_sd),
        .crs_dv(rmii_crs_dv), .rx_er(rmii_rx_er), .rxd(rmii_rxd),
        .tx_en(rmii_tx_en), .txd(rmii_txd),
        .tx_overflow, .rx_overflow, .rejected, .missing, .parity_rows()
    );
    // Board LEDs are asynchronous indicators. Internal signals are marked for ILA insertion.
    assign status = {locked, phy_link, phy_found, audio_clock_locked};
endmodule
