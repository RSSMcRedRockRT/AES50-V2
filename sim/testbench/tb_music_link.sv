// Board core entry points, GMII bridge and actual receive I2S pins.
module tb_music_link;
    timeunit 1ns;
    timeprecision 1fs;
    parameter integer SAMPLES = 480;
    localparam realtime AUDIO_PERIOD = 1.0e9 / 49152000;
    logic audio_clk = 0, rmii_clk = 0, gmii_clk = 0;
    logic clocks_ok = 0, link_up = 1;
    always #(AUDIO_PERIOD/2) audio_clk = !audio_clk;
    always #10 rmii_clk = !rmii_clk;
    always #4 gmii_clk = !gmii_clk;
    integer gmii_phase = 0;
    wire gmii_ce = gmii_phase == 9;
    always @(posedge gmii_clk) gmii_phase <= gmii_ce ? 0 : gmii_phase + 1;
    wire a_sync, b_sync, delayed_a_sync, delayed_b_sync;
    assign #(3*AUDIO_PERIOD) delayed_a_sync = a_sync;
    assign #(3*AUDIO_PERIOD) delayed_b_sync = b_sync;
    wire a_en, b_en, a_crs, b_crs, a_er, b_er;
    wire [1:0] a_data, b_data, a_rx, b_rx;
    wire a_gmii_en, b_gmii_en, a_overflow, b_overflow;
    wire [7:0] a_gmii_data, b_gmii_data;
    wire bclk, lrck, sd;

    aes50_bench_core #(.MASTER(1), .USE_ADC(1), .USE_PHY_MDIO(0),
                       .SONG_SAMPLES(SAMPLES), .SONG_FILE("build/music-test/song.hex")) a (
        .audio_clk, .audio_clock_locked(clocks_ok), .rmii_clk, .rmii_clock_locked(clocks_ok),
        .sync_in(delayed_b_sync), .adc_sd(1'b0), .external_phy_link(link_up),
        .rmii_crs_dv(a_crs), .rmii_rx_er(a_er), .rmii_rxd(a_rx),
        .sync_out(a_sync), .dac_bclk(), .dac_lrck(), .dac_sd(),
        .rmii_tx_en(a_en), .rmii_txd(a_data), .mdc(), .mdio(), .status());
    aes50_bench_core #(.MASTER(0), .USE_ADC(0), .USE_PHY_MDIO(0)) b (
        .audio_clk, .audio_clock_locked(clocks_ok), .rmii_clk, .rmii_clock_locked(clocks_ok),
        .sync_in(delayed_a_sync), .adc_sd(1'b0), .external_phy_link(link_up),
        .rmii_crs_dv(b_crs), .rmii_rx_er(b_er), .rmii_rxd(b_rx),
        .sync_out(b_sync), .dac_bclk(bclk), .dac_lrck(lrck), .dac_sd(sd),
        .rmii_tx_en(b_en), .rmii_txd(b_data), .mdc(), .mdio(), .status());
    rmii_gmii_bridge bridge_a (
        .rmii_clk, .gmii_tx_clk(gmii_clk), .gmii_rx_clk(gmii_clk),
        .reset(!clocks_ok || !link_up), .gmii_clk_en(gmii_ce),
        .rmii_tx_en(a_en), .rmii_txd(a_data), .gmii_tx_en(a_gmii_en), .gmii_txd(a_gmii_data),
        .gmii_rx_dv(b_gmii_en), .gmii_rx_er(1'b0), .gmii_rxd(b_gmii_data),
        .rmii_crs_dv(a_crs), .rmii_rx_er(a_er), .rmii_rxd(a_rx), .bridge_overflow(a_overflow));
    rmii_gmii_bridge bridge_b (
        .rmii_clk, .gmii_tx_clk(gmii_clk), .gmii_rx_clk(gmii_clk),
        .reset(!clocks_ok || !link_up), .gmii_clk_en(gmii_ce),
        .rmii_tx_en(b_en), .rmii_txd(b_data), .gmii_tx_en(b_gmii_en), .gmii_txd(b_gmii_data),
        .gmii_rx_dv(a_gmii_en), .gmii_rx_er(1'b0), .gmii_rxd(a_gmii_data),
        .rmii_crs_dv(b_crs), .rmii_rx_er(b_er), .rmii_rxd(b_rx), .bridge_overflow(b_overflow));

    logic [47:0] expected [0:SAMPLES-1];
    wire decoded_valid;
    wire [47:0] decoded_pcm;
    aes50_i2s_rx monitor (.bclk, .rst(b.reset), .ws(lrck), .sd,
                         .valid(decoded_valid), .pcm(decoded_pcm));
    integer received = 0, epoch = 0, output_file;
    bit receiving = 0;
    always @(negedge bclk or posedge b.reset) begin
        if (b.reset) begin
            received = 0;
            receiving = 0;
        end else if (decoded_valid) begin
            if (!receiving && decoded_pcm != 0) receiving = 1;
            if (receiving) begin
                if (decoded_pcm !== expected[received % SAMPLES])
                    $fatal(1, "I2S song epoch %0d sample %0d got %h expected %h",
                           epoch, received, decoded_pcm, expected[received % SAMPLES]);
                if (epoch == 0 && received < 2*SAMPLES + 7) $fdisplay(output_file, "%012h", decoded_pcm);
                received++;
            end
        end
    end
    always @(posedge rmii_clk) begin
        if (a_overflow || b_overflow || a.rx_overflow || b.rx_overflow)
            $fatal(1, "music transport overflow");
        // Dropping link intentionally can truncate the frame already on the wire.
        if (link_up && !a.reset && !b.reset && (a.rejected || b.rejected))
            $fatal(1, "music frame rejected while link was up");
    end
    always @(posedge audio_clk)
        if (a.tx_overflow || b.tx_overflow || a.missing || b.missing)
            $fatal(1, "music playback fault");

    initial begin
        $readmemh("build/music-test/song.hex", expected);
        if (expected[0] == 0) $fatal(1, "regression fixture must start with a nonzero stereo word");
        output_file = $fopen("build/music-test/received.hex", "w");
        if (output_file == 0) $fatal(1, "cannot open capture");
        #1000 clocks_ok = 1;
        wait(received >= 2*SAMPLES + 7);
        $fclose(output_file);
        $display("PASS music stereo ROM through GMII bridge to I2S, %0d samples, two loops", received);
        link_up = 0;
        wait(b.reset);
        #10000;
        if (received != 0 || receiving) $fatal(1, "monitor did not reset on link loss");
        epoch = 1;
        link_up = 1;
        wait(received >= SAMPLES + 7);
        $display("PASS music link loss and recovery restart at sample zero, %0d samples", received);
        $finish;
    end
    initial begin
        #300000000;
        $fatal(1, "music link test timed out");
    end
endmodule
