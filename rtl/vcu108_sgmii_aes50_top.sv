module vcu108_sgmii_aes50_top #(
    parameter bit MCK_24M576 = 0,
    parameter bit ENABLE_FEC = 1,
    parameter integer SONG_SAMPLES = 0
) (
`ifdef AES50_DDR_SONG
    input wire sys_clk_p, sys_clk_n,
    output wire dram_act_n, dram_bg, dram_ck_c, dram_ck_t, dram_cke,
    output wire dram_cs_n, dram_odt, dram_reset_n,
    output wire [16:0] dram_adr,
    output wire [1:0] dram_ba,
    inout wire [7:0] dram_dm_n, dram_dqs_c, dram_dqs_t,
    inout wire [63:0] dram_dq,
`endif
    input wire clk625_phy_p, clk625_phy_n, audio_ref_p, audio_ref_n, sync_in, adc_sd,
    output wire mclk_out,
    input wire sgmii_rx_p, sgmii_rx_n,
    output wire sgmii_tx_p, sgmii_tx_n,
    output wire sync_out, dac_bclk, dac_lrck, dac_sd, phy_reset_n,
    output wire [3:0] status
);
    timeunit 1ns;
    timeprecision 1ps;

    wire clk125, clk312, clk625, idelay_ready, sgmii_clocking_locked;
    wire sgmii_clk_en;
    wire [7:0] gmii_txd, gmii_rxd;
    wire gmii_tx_en, gmii_rx_dv, gmii_rx_er;
    wire [15:0] sgmii_status;
    // PG047 status vector: PCS link, copper link, speed and duplex.
    logic link_100_full = 0;
    always_ff @(posedge clk125 or negedge sgmii_clocking_locked) begin
        if (!sgmii_clocking_locked) link_100_full <= 0;
        else link_100_full <= sgmii_status[0] && sgmii_status[7] &&
                              sgmii_status[11:10] == 2'b01 && sgmii_status[12];
    end
    wire sgmii_reset = !sgmii_clocking_locked;

    wire audio_ref, intermediate_raw, intermediate_clk, intermediate_locked;
    wire ref_feedback, ref_feedback_buffered, mclk_raw, mclk;
    wire rmii_clk, rmii_feedback, rmii_feedback_buffered;
    wire rmii_clk_raw, rmii_clock_locked;
    wire audio_clk, audio_clk_raw, audio_feedback, audio_feedback_buffered;
    wire audio_locked;
    wire rmii_tx_en;
    wire [1:0] rmii_txd, rmii_rxd;
    wire rmii_crs_dv, rmii_rx_er;
    wire bridge_overflow;

    // The board has a power-on reset for the M88E1111. Keep its active-low
    // RESET_B deasserted after FPGA configuration.
    assign phy_reset_n = 1'b1;

    // SYSCLK2: 300 MHz * 16 / 5 / 5 = 192 MHz, independent of PHY link.
    IBUFDS audio_ref_buffer (.I(audio_ref_p), .IB(audio_ref_n), .O(audio_ref));
    MMCME3_BASE #(
        .CLKIN1_PERIOD(3.333333), .CLKFBOUT_MULT_F(16.0),
        .DIVCLK_DIVIDE(5), .CLKOUT0_DIVIDE_F(5.0)
    ) ref_mmcm (
        .CLKIN1(audio_ref), .CLKFBIN(ref_feedback_buffered),
        .CLKFBOUT(ref_feedback), .CLKOUT0(intermediate_raw),
        .LOCKED(intermediate_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG ref_feedback_buffer (.I(ref_feedback), .O(ref_feedback_buffered));
    BUFG intermediate_buffer (.I(intermediate_raw), .O(intermediate_clk));

    vcu108_sgmii_clocking sgmii_clocks (
        .refclk625_p(clk625_phy_p), .refclk625_n(clk625_phy_n), .reset(1'b0),
        .clk125, .clk312, .clk625, .idelay_ready,
        .locked(sgmii_clocking_locked)
    );

    MMCME3_BASE #(
        .CLKIN1_PERIOD(8.0), .CLKFBOUT_MULT_F(8.0),
        .DIVCLK_DIVIDE(1), .CLKOUT0_DIVIDE_F(20.0)
    ) rmii_mmcm (
        .CLKIN1(clk125), .CLKFBIN(rmii_feedback_buffered),
        .CLKFBOUT(rmii_feedback), .CLKOUT0(rmii_clk_raw),
        .LOCKED(rmii_clock_locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG rmii_feedback_buffer (.I(rmii_feedback), .O(rmii_feedback_buffered));
    BUFG rmii_clock_buffer (.I(rmii_clk_raw), .O(rmii_clk));

    MMCME3_BASE #(
        .CLKIN1_PERIOD(5.208333), .CLKFBOUT_MULT_F(32.0),
        .DIVCLK_DIVIDE(5), .CLKOUT0_DIVIDE_F(25.0),
        .CLKOUT1_DIVIDE(MCK_24M576 ? 50 : 100)
    ) audio_mmcm (
        .CLKIN1(intermediate_clk), .CLKFBIN(audio_feedback_buffered),
        .CLKFBOUT(audio_feedback), .CLKOUT0(audio_clk_raw), .CLKOUT1(mclk_raw),
        .LOCKED(audio_locked), .PWRDWN(1'b0), .RST(!intermediate_locked)
    );
    BUFG audio_feedback_buffer (.I(audio_feedback), .O(audio_feedback_buffered));
    BUFG audio_clock_buffer (.I(audio_clk_raw), .O(audio_clk));
    BUFG mclk_output_buffer (.I(mclk_raw), .O(mclk));
    ODDRE1 forward_mclk (.C(mclk), .D1(1'b1), .D2(1'b0), .SR(1'b0), .Q(mclk_out));

    vcu108_sgmii_pcs sgmii_pcs (
        .txp(sgmii_tx_p), .txn(sgmii_tx_n),
        .rxp(sgmii_rx_p), .rxn(sgmii_rx_n),
        .clk125m(clk125), .idelay_rdy_in(idelay_ready), .clk625, .clk312,
        .mmcm_locked(sgmii_clocking_locked),
        .sgmii_clk_r(), .sgmii_clk_f(),
        .sgmii_clk_en,
        .speed_is_10_100(1'b1), .speed_is_100(1'b1),
        .gmii_txd, .gmii_tx_en, .gmii_tx_er(1'b0),
        .gmii_rxd, .gmii_rx_dv, .gmii_rx_er, .gmii_isolate(),
        .configuration_vector(5'b10000),
        .an_interrupt(),
        .an_adv_config_vector(16'h0001), .an_restart_config(1'b0),
        .status_vector(sgmii_status), .reset(sgmii_reset),
        .signal_detect(1'b1)
    );

    rmii_gmii_bridge mac_bridge (
        .rmii_clk, .gmii_tx_clk(clk125), .gmii_rx_clk(clk125),
        .reset(!rmii_clock_locked || !link_100_full),
        .gmii_clk_en(sgmii_clk_en),
        .rmii_tx_en, .rmii_txd, .gmii_tx_en, .gmii_txd,
        .gmii_rx_dv, .gmii_rx_er, .gmii_rxd,
        .rmii_crs_dv, .rmii_rx_er, .rmii_rxd, .bridge_overflow
    );

`ifdef AES50_DDR_SONG
    wire sysclk, ready_n, calibrated, ddr_tick;
    wire [31:0] length, position, pcm_araddr, pcm_rdata;
    wire [1:0] pcm_rresp;
    wire pcm_arvalid, pcm_arready, pcm_rvalid, pcm_rready;
    wire [47:0] ddr_pcm;
    IBUFDS sys_buffer (.I(sys_clk_p), .IB(sys_clk_n), .O(sysclk));
    song_memory_wrapper u_song_ddr (.audio(audio_clk), .pcm_arprot(3'b000), .*);
    ddr_song_player player (.clk(audio_clk), .sample_tick(ddr_tick), .pcm(ddr_pcm), .*);
    localparam bit USE_ADC = 0;
`else
    localparam bit USE_ADC = 1;
`endif
    aes50_bench_core #(.MASTER(1), .USE_ADC(USE_ADC), .USE_PHY_MDIO(0), .ENABLE_FEC(ENABLE_FEC),
                       .SONG_SAMPLES(SONG_SAMPLES)) core (
`ifdef AES50_DDR_SONG
        .ddr_pcm, .ddr_tick,
`endif
        .audio_clk, .audio_clock_locked(audio_locked),
        .rmii_clk, .rmii_clock_locked(rmii_clock_locked),
        .sync_in, .adc_sd, .external_phy_link(link_100_full),
        .rmii_crs_dv, .rmii_rxd, .rmii_rx_er,
        .sync_out, .dac_bclk, .dac_lrck, .dac_sd,
        .rmii_tx_en, .rmii_txd, .mdc(), .mdio(), .status()
    );

    // Temporary bring-up indicators: clock lock, PCS link, PCS sync, PHY link.
    assign status = {sgmii_status[7], sgmii_status[1], sgmii_status[0], sgmii_clocking_locked};
endmodule
