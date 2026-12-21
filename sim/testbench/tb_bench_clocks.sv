module tb_bench_clocks;
    timeunit 1ns;
    timeprecision 1ps;
    parameter bit MCK_24M576 = 0;
    localparam realtime MCK_PERIOD = MCK_24M576 ? 40.6901041667 : 81.3802083333;
    wire mclk;
    logic audio_ref = 0, refclk = 0, phy625 = 0;
    // Three half-periods total 5 ns at the simulator's 1 ps resolution.
    always begin
        #1.667 audio_ref = !audio_ref;
        #1.666 audio_ref = !audio_ref;
        #1.667 audio_ref = !audio_ref;
    end
    always #10 refclk = !refclk;
    always #0.800 phy625 = !phy625;
    tri1 mdio_b;
    wire [3:0] status_a;
    vcu108_sgmii_aes50_top #(.MCK_24M576(MCK_24M576)) a (
        .audio_ref_p(audio_ref), .audio_ref_n(!audio_ref), .mclk_out(mclk),
        .clk625_phy_p(phy625), .clk625_phy_n(!phy625),
        .sync_in(1'b0), .adc_sd(1'b0),
        .sgmii_rx_p(1'b0), .sgmii_rx_n(1'b1), .sgmii_tx_p(), .sgmii_tx_n(),
        .sync_out(), .dac_bclk(), .dac_lrck(), .dac_sd(), .status(status_a)
    );
    ultrazed_aes50_top #(.MCK_24M576(MCK_24M576)) b (
        .mclk_in(mclk), .rmii_refclk(refclk), .sync_in(1'b0),
        .rmii_crs_dv(1'b0), .rmii_rxd(2'b0), .sync_out(), .dac_bclk(),
        .dac_lrck(), .dac_sd(), .rmii_tx_en(), .rmii_txd(), .mdc(), .mdio(mdio_b)
    );
    task automatic check_audio(input bit select_b);
        realtime start_time, period;
        if (select_b) @(posedge b.audio_clk);
        else @(posedge a.audio_clk);
        start_time = $realtime;
        if (select_b) repeat (1000) @(posedge b.audio_clk);
        else repeat (1000) @(posedge a.audio_clk);
        period = ($realtime - start_time) / 1000;
        $display("Board %0d audio period %0.6f ns", select_b, period);
        if (period < 20.344 || period > 20.347)
            $fatal(1, "board %0d audio period %0.6f ns", select_b, period);
    endtask
    initial begin
        realtime start_time, rmii_period, last_edge, period, shortest, longest;
        wait(a.audio_locked && b.audio_locked && a.rmii_clock_locked && a.sgmii_clocking_locked);
        @(posedge mclk);
        start_time = $realtime;
        last_edge = start_time;
        shortest = 2 * MCK_PERIOD;
        longest = 0;
        repeat (256) begin
            @(posedge mclk);
            period = $realtime - last_edge;
            last_edge = $realtime;
            if (period < shortest) shortest = period;
            if (period > longest) longest = period;
        end
        period = ($realtime-start_time)/256;
        $display("J52-8 period ns min=%0.6f mean=%0.6f max=%0.6f", shortest, period, longest);
        if (shortest < MCK_PERIOD * 0.999 || longest > MCK_PERIOD * 1.001 ||
            period < MCK_PERIOD * 0.99995 || period > MCK_PERIOD * 1.00005)
            $fatal(1, "Unexpected J52-8 MCK period");
        check_audio(0);
        check_audio(1);
        @(posedge a.rmii_clk);
        start_time = $realtime;
        repeat (100) @(posedge a.rmii_clk);
        rmii_period = ($realtime - start_time) / 100;
        if (rmii_period < 19.999 || rmii_period > 20.001)
            $fatal(1, "VCU108 RMII period %0.6f ns", rmii_period);
        if (a.core.reset !== 1'b1 || b.core.reset !== 1'b1)
            $fatal(1, "endpoint released before PHY discovery");
        // Exercise board reset qualification independently of the PHY model.
        force a.core.phy_found = 1'b1;
        force a.core.phy_link = 1'b1;
        force b.core.phy_found = 1'b1;
        force b.core.phy_link = 1'b1;
        wait (!a.core.reset && !b.core.reset);
        force a.core.phy_link = 1'b0;
        force b.core.phy_link = 1'b0;
        repeat (4) @(posedge refclk);
        if (a.core.reset !== 1'b1 || b.core.reset !== 1'b1)
            $fatal(1, "link loss did not reset both endpoints");
        force a.core.phy_link = 1'b1;
        force b.core.phy_link = 1'b1;
        wait (!a.core.reset && !b.core.reset);
        force a.core.audio_clk = 1'b0;
        force b.core.audio_clk = 1'b0;
        force a.audio_locked = 1'b0;
        force b.audio_locked = 1'b0;
        #1;
        if (a.core.reset !== 1'b1 || b.core.reset !== 1'b1)
            $fatal(1, "audio clock loss did not assert reset asynchronously");
        release a.core.audio_clk;
        release b.core.audio_clk;
        release a.audio_locked;
        release b.audio_locked;
        wait (!a.core.reset && !b.core.reset);
        release a.core.phy_found;
        release a.core.phy_link;
        release b.core.phy_found;
        release b.core.phy_link;
        $display("PASS MCK=%0.3f MHz, 49.152 MHz audio on both boards, VCU108 50 MHz RMII, missing PHY keeps reset",
                 MCK_24M576 ? 24.576 : 12.288);
        $display("PASS board reset link loss/recovery and stopped-audio-clock assertion/recovery");
        $finish;
    end
    initial begin
        #15ms; // Includes the receiver's 10.49 ms MMCM startup reset.
        $fatal(1, "board clock timeout");
    end
endmodule
