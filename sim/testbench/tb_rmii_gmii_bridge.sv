`timescale 1ns/1ps

module tb_rmii_gmii_bridge #(parameter realtime RMII_HALF_PERIOD = 10.0);
    localparam integer TX_BYTES = 1526;
    localparam integer RX_BYTES = 1526;

    logic rmii_clk = 0;
    logic gmii_clk = 0;
    always #(RMII_HALF_PERIOD) rmii_clk = ~rmii_clk;
    always #4 gmii_clk = ~gmii_clk;

    logic reset = 1;
    integer ce_count = 0;
    wire gmii_clk_en = ce_count == 9;
    always @(posedge gmii_clk) ce_count <= gmii_clk_en ? 0 : ce_count + 1;

    logic rmii_tx_en = 0;
    logic [1:0] rmii_txd = 0;
    wire gmii_tx_en;
    wire [7:0] gmii_txd;
    logic gmii_rx_dv = 0;
    logic gmii_rx_er = 0;
    logic [7:0] gmii_rxd = 0;
    wire rmii_crs_dv;
    wire rmii_rx_er;
    wire [1:0] rmii_rxd;
    wire bridge_overflow;

    logic [7:0] tx_expected [0:TX_BYTES-1];
    logic [7:0] rx_expected [0:RX_BYTES-1];
    integer tx_count = 0;
    integer rx_count = 0;
    integer errors = 0;
    logic tx_finished = 0;
    logic rx_finished = 0;

    rmii_gmii_bridge dut (
        .rmii_clk, .gmii_tx_clk(gmii_clk), .gmii_rx_clk(gmii_clk),
        .reset, .gmii_clk_en, .rmii_tx_en, .rmii_txd,
        .gmii_tx_en, .gmii_txd, .gmii_rx_dv, .gmii_rx_er, .gmii_rxd,
        .rmii_crs_dv, .rmii_rx_er, .rmii_rxd, .bridge_overflow
    );

    always @(negedge gmii_clk) begin
        if (!reset && gmii_clk_en && gmii_tx_en) begin
            if (tx_count >= TX_BYTES || gmii_txd !== tx_expected[tx_count]) begin
                $error("TX byte %0d got %02x", tx_count, gmii_txd);
                errors = errors + 1;
            end
            tx_count = tx_count + 1;
        end
        if (!reset && gmii_clk_en && !gmii_tx_en && tx_count > 0 && tx_count < TX_BYTES)
            $fatal(1, "TX frame split after byte %0d", tx_count);
    end

    always @(negedge rmii_clk) begin
        if (!reset && rmii_crs_dv && !rx_finished) begin
            if (rx_count >= RX_BYTES * 4) begin
                $error("RX sent more than %0d bytes", RX_BYTES);
                errors = errors + 1;
            end else begin
                if (rmii_rxd !== rx_expected[rx_count / 4][(rx_count % 4)*2+:2]) begin
                    $error("RX dibit %0d got %b", rx_count, rmii_rxd);
                    errors = errors + 1;
                end
                if (rmii_rx_er !== (rx_count < 4)) begin
                    $error("RX_ER at dibit %0d got %b", rx_count, rmii_rx_er);
                    errors = errors + 1;
                end
                rx_count = rx_count + 1;
            end
        end
        if (!reset && !rmii_crs_dv && rx_count > 0 && rx_count < RX_BYTES * 4)
            $fatal(1, "RX frame split after dibit %0d", rx_count);
    end

    task automatic send_rmii_byte(input logic [7:0] value);
        for (integer phase = 0; phase < 4; phase++) begin
            @(negedge rmii_clk);
            rmii_tx_en = 1;
            rmii_txd = value[phase*2+:2];
        end
    endtask

    task automatic send_gmii_byte(input logic [7:0] value, input logic error_bit);
        @(negedge gmii_clk);
        while (!gmii_clk_en) @(negedge gmii_clk);
        gmii_rx_dv = 1;
        gmii_rx_er = error_bit;
        gmii_rxd = value;
    endtask

    initial begin
        for (integer index = 0; index < TX_BYTES; index++)
            tx_expected[index] = index < 8 ? 8'h55 :
                                 index == 8 ? 8'hd5 : (index * 73 + 19);
        for (integer index = 0; index < RX_BYTES; index++)
            rx_expected[index] = index * 29 + 8'h37;

        repeat (6) @(negedge rmii_clk);
        reset = 0;
        repeat (4) @(negedge rmii_clk);

        fork
            begin
                for (integer index = 0; index < TX_BYTES; index++)
                    send_rmii_byte(tx_expected[index]);
                @(negedge rmii_clk);
                rmii_tx_en = 0;
                rmii_txd = 0;
                wait (tx_count == TX_BYTES);
                repeat (25) @(negedge gmii_clk);
                if (gmii_tx_en) begin
                    $error("TX enable remained high after frame end");
                    errors = errors + 1;
                end
                tx_finished = 1;
            end
            begin
                repeat (12) @(negedge gmii_clk);
                for (integer index = 0; index < RX_BYTES; index++)
                    send_gmii_byte(rx_expected[index], index == 0);
                send_gmii_byte(8'h00, 0);
                gmii_rx_dv = 0;
                gmii_rx_er = 0;
                gmii_rxd = 0;
                wait (rx_count == RX_BYTES * 4);
                repeat (5) @(negedge rmii_clk);
                if (rmii_crs_dv || rmii_rx_er) begin
                    $error("RX carrier/error did not clear after frame");
                    errors = errors + 1;
                end
                rx_finished = 1;
            end
        join

        if (bridge_overflow) $fatal(1, "CDC FIFO overflow");
        if (errors) $fatal(1, "RMII/GMII bridge errors=%0d", errors);
        $display("PASS %0d GMII TX bytes and %0d RMII RX bytes, continuous frames, RX_ER, RMII half-period=%0.3f ns", TX_BYTES, RX_BYTES, RMII_HALF_PERIOD);
        $finish;
    end

    initial begin
        #200000;
        $fatal(1, "RMII/GMII bridge test timed out tx=%0d rx_dibits=%0d", tx_count, rx_count);
    end
endmodule
