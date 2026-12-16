module tb_sgmii_serial;
    timeunit 1ns;
    timeprecision 1ps;

    localparam integer FRAME_BYTES = 1526;
    logic refclk625 = 0, rmii_clk = 0, reset = 1;
    always #0.8 refclk625 = ~refclk625;
    always #10 rmii_clk = ~rmii_clk;
    wire clk125, clk312, clk625, idelay_ready, clocks_locked;
    wire mac_tx_p, mac_tx_n, phy_tx_p, phy_tx_n;
    wire [15:0] mac_status, phy_status;
    wire [1:0] clock_enable;
    wire [7:0] tx_data [2], rx_data [2];
    wire [1:0] tx_enable, rx_valid, rx_error;
    logic [1:0] rmii_tx_enable = 0;
    logic [1:0] rmii_tx_data [2];
    wire [1:0] rmii_rx_valid, rmii_rx_error, overflow;
    wire [1:0] rmii_rx_data [2];
    integer received [2] = '{0, 0};
    integer receive_phase [2] = '{0, 0};
    logic [7:0] receive_byte [2];
    logic [1:0] saw_sfd = 0, frame_complete = 0;
    wire link_ready = clocks_locked && mac_status[0] && mac_status[7] &&
                      mac_status[11:10] == 2'b01 && mac_status[12] && phy_status[0];

    vcu108_sgmii_clocking clocking_under_test (
        .refclk625_p(refclk625), .refclk625_n(~refclk625), .reset,
        .clk125, .clk312, .clk625, .idelay_ready, .locked(clocks_locked)
    );

    vcu108_sgmii_pcs #(.EXAMPLE_SIMULATION(1)) mac (
        .txp(mac_tx_p), .txn(mac_tx_n), .rxp(phy_tx_p), .rxn(phy_tx_n),
        .clk125m(clk125), .clk312, .clk625, .idelay_rdy_in(idelay_ready),
        .mmcm_locked(clocks_locked), .sgmii_clk_r(), .sgmii_clk_f(),
        .sgmii_clk_en(clock_enable[0]), .speed_is_10_100(1'b1), .speed_is_100(1'b1),
        .gmii_txd(tx_data[0]), .gmii_tx_en(tx_enable[0]), .gmii_tx_er(1'b0),
        .gmii_rxd(rx_data[0]), .gmii_rx_dv(rx_valid[0]), .gmii_rx_er(rx_error[0]),
        .gmii_isolate(), .configuration_vector(5'b10000),
        .an_interrupt(), .an_adv_config_vector(16'h0001), .an_restart_config(1'b0),
        .status_vector(mac_status), .reset(!clocks_locked), .signal_detect(1'b1)
    );

    // The runner derives this simulation-only PHY-mode wrapper from the same
    // generated AMD core. It advertises a 100BASE-T full-duplex copper link.
    aes50_sim_sgmii_phy #(.EXAMPLE_SIMULATION(1)) phy (
        .txp(phy_tx_p), .txn(phy_tx_n), .rxp(mac_tx_p), .rxn(mac_tx_n),
        .clk125m(clk125), .clk312, .clk625, .idelay_rdy_in(idelay_ready),
        .mmcm_locked(clocks_locked), .sgmii_clk_r(), .sgmii_clk_f(),
        .sgmii_clk_en(clock_enable[1]), .speed_is_10_100(1'b1), .speed_is_100(1'b1),
        .gmii_txd(tx_data[1]), .gmii_tx_en(tx_enable[1]), .gmii_tx_er(1'b0),
        .gmii_rxd(rx_data[1]), .gmii_rx_dv(rx_valid[1]), .gmii_rx_er(rx_error[1]),
        .gmii_isolate(), .configuration_vector(5'b10000),
        .an_interrupt(), .an_adv_config_vector(16'h9401), .an_restart_config(1'b0),
        .status_vector(phy_status), .reset(!clocks_locked), .signal_detect(1'b1)
    );

    function automatic logic [7:0] frame_byte(input integer index, input integer source);
        if (index < 7) return 8'h55;
        if (index == 7) return 8'hd5;
        return 8'(index * 73 + 19 + source * 41);
    endfunction

    for (genvar side = 0; side < 2; side++) begin : sides
        rmii_gmii_bridge bridge (
            .rmii_clk, .gmii_tx_clk(clk125), .gmii_rx_clk(clk125),
            .reset(!clocks_locked || !link_ready), .gmii_clk_en(clock_enable[side]),
            .rmii_tx_en(rmii_tx_enable[side]), .rmii_txd(rmii_tx_data[side]),
            .gmii_tx_en(tx_enable[side]), .gmii_txd(tx_data[side]),
            .gmii_rx_dv(rx_valid[side]), .gmii_rx_er(rx_error[side]), .gmii_rxd(rx_data[side]),
            .rmii_crs_dv(rmii_rx_valid[side]), .rmii_rx_er(rmii_rx_error[side]),
            .rmii_rxd(rmii_rx_data[side]), .bridge_overflow(overflow[side])
        );

        always @(negedge rmii_clk) begin
            if (!link_ready) begin
                received[side] = 0;
                receive_phase[side] = 0;
                saw_sfd[side] = 0;
                frame_complete[side] = 0;
            end else if (rmii_rx_valid[side]) begin
                if (rmii_rx_error[side]) $fatal(1, "SGMII side %0d RX_ER", side);
                receive_byte[side][receive_phase[side]*2+:2] = rmii_rx_data[side];
                if (receive_phase[side] == 3) begin
                    // IEEE 802.3 permits preamble shrinkage across a PCS.
                    if (!saw_sfd[side]) begin
                        if (receive_byte[side] == 8'hd5) saw_sfd[side] = 1;
                        else if (receive_byte[side] != 8'h55)
                            $fatal(1, "side %0d invalid preamble %02x", side, receive_byte[side]);
                    end else begin
                        if (received[side] >= FRAME_BYTES - 8 ||
                            receive_byte[side] !== frame_byte(received[side] + 8, 1-side))
                            $fatal(1, "side %0d payload byte %0d got %02x expected %02x",
                                   side, received[side], receive_byte[side],
                                   frame_byte(received[side] + 8, 1-side));
                        received[side]++;
                    end
                end
                receive_phase[side] = (receive_phase[side] + 1) % 4;
            end else if (saw_sfd[side] && !frame_complete[side]) begin
                if (received[side] != FRAME_BYTES - 8 || receive_phase[side] != 0)
                    $fatal(1, "side %0d frame truncated after %0d bytes", side, received[side]);
                frame_complete[side] = 1;
            end
        end
    end

    task automatic send_frame(input integer side);
        for (integer index = 0; index < FRAME_BYTES; index++) begin
            for (integer dibit = 0; dibit < 4; dibit++) begin
                @(negedge rmii_clk);
                rmii_tx_enable[side] = 1;
                rmii_tx_data[side] = frame_byte(index, side) >> (dibit * 2);
            end
        end
        @(negedge rmii_clk);
        rmii_tx_enable[side] = 0;
        rmii_tx_data[side] = 0;
    endtask

    initial begin
        rmii_tx_data[0] = 0;
        rmii_tx_data[1] = 0;
        for (integer epoch = 0; epoch < 2; epoch++) begin
            reset = 1;
            #1000 reset = 0;
            wait (mac_status[0] === 1'b0 && phy_status[0] === 1'b0);
            wait (link_ready);
            $display("SGMII epoch %0d auto-negotiation MAC=%04x PHY=%04x at %0t", epoch, mac_status, phy_status, $time);
            repeat (20) @(negedge rmii_clk);
            fork
                send_frame(0);
                send_frame(1);
            join
            wait (&frame_complete);
            if (overflow) $fatal(1, "SGMII bridge overflow %b", overflow);
            repeat (40) @(negedge rmii_clk);
        end
        $display("PASS real AMD SGMII serial MAC/PHY, 100/full negotiation and reset recovery, %0d payload bytes each direction per epoch", FRAME_BYTES - 8);
        $finish;
    end

    initial begin
        #3000000;
        $fatal(1, "SGMII serial timeout MAC=%04x PHY=%04x received=%0d/%0d", mac_status, phy_status, received[0], received[1]);
    end
endmodule
