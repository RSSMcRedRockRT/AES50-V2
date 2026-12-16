module rmii_gmii_bridge (
    input logic rmii_clk,
    input logic gmii_tx_clk,
    input logic gmii_rx_clk,
    input logic reset,
    input logic gmii_clk_en,

    input logic rmii_tx_en,
    input logic [1:0] rmii_txd,
    output logic gmii_tx_en,
    output logic [7:0] gmii_txd,

    input logic gmii_rx_dv,
    input logic gmii_rx_er,
    input logic [7:0] gmii_rxd,
    output logic rmii_crs_dv,
    output logic rmii_rx_er,
    output logic [1:0] rmii_rxd,

    output logic bridge_overflow
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [7:0] tx_byte;
    logic [1:0] tx_phase;
    logic tx_write_valid;
    logic tx_write_ready, tx_read_valid, tx_read_ready;
    logic [8:0] tx_fifo_write_data, tx_fifo_read_data;
    logic [1:0] rx_phase;
    logic [9:0] rx_fifo_write_data, rx_fifo_read_data;
    logic rx_write_valid, rx_write_ready, rx_read_valid, rx_read_ready;
    logic rx_previous_dv;
    logic [9:0] rx_latched;
    logic tx_overflow, rx_overflow;
    logic tx_previous_en, tx_active, rx_active;
    logic [5:0] tx_start_delay;
    logic [4:0] rx_start_delay;
    (* ASYNC_REG = "TRUE" *) logic [1:0] tx_reset_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rx_reset_sync;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rmii_reset_sync;
    logic tx_domain_reset, rx_domain_reset, rmii_domain_reset;

    always_ff @(posedge gmii_tx_clk or posedge reset) begin
        if (reset) tx_reset_sync <= 2'b11;
        else tx_reset_sync <= {tx_reset_sync[0], 1'b0};
    end
    always_ff @(posedge gmii_rx_clk or posedge reset) begin
        if (reset) rx_reset_sync <= 2'b11;
        else rx_reset_sync <= {rx_reset_sync[0], 1'b0};
    end
    always_ff @(posedge rmii_clk or posedge reset) begin
        if (reset) rmii_reset_sync <= 2'b11;
        else rmii_reset_sync <= {rmii_reset_sync[0], 1'b0};
    end

    assign tx_domain_reset = tx_reset_sync[1];
    assign rx_domain_reset = rx_reset_sync[1];
    assign rmii_domain_reset = rmii_reset_sync[1];

    assign bridge_overflow = tx_overflow || rx_overflow;
    // End markers preserve frame boundaries even when the FIFO empties.
    assign tx_write_valid = (rmii_tx_en && tx_phase == 2'd3) ||
                            (!rmii_tx_en && tx_previous_en);
    assign tx_fifo_write_data = {rmii_tx_en, {rmii_txd, tx_byte[7:2]}};
    assign tx_read_ready = gmii_clk_en && tx_read_valid && tx_active;

    aes50_async_fifo #(.WIDTH(9), .DEPTH(16)) tx_fifo (
        .reset, .write_clk(rmii_clk), .write_valid(tx_write_valid),
        .write_data(tx_fifo_write_data), .write_ready(tx_write_ready),
        .read_clk(gmii_tx_clk), .read_ready(tx_read_ready),
        .read_valid(tx_read_valid), .read_data(tx_fifo_read_data)
    );

    always_ff @(posedge rmii_clk) begin
        if (rmii_domain_reset) begin
            tx_phase <= 0;
            tx_byte <= 0;
            tx_overflow <= 0;
            tx_previous_en <= 0;
        end else begin
            tx_previous_en <= rmii_tx_en;
            if (!rmii_tx_en) tx_phase <= 0;
            else begin
                tx_byte <= {rmii_txd, tx_byte[7:2]};
                tx_phase <= tx_phase + 1'b1;
            end
            if (tx_write_valid && !tx_write_ready) tx_overflow <= 1;
        end
    end

    always_ff @(posedge gmii_tx_clk) begin
        if (tx_domain_reset) begin
            gmii_tx_en <= 0;
            gmii_txd <= 0;
            tx_active <= 0;
            tx_start_delay <= 0;
        end else begin
            // Prime about four bytes before cut-through transmission so CDC
            // visibility and bounded clock-rate offsets cannot split a frame.
            if (!tx_active && tx_read_valid) begin
                tx_start_delay <= tx_start_delay + 1'b1;
                if (tx_start_delay == 6'd39) tx_active <= 1;
            end
            if (gmii_clk_en && tx_active) begin
                gmii_tx_en <= tx_read_valid && tx_fifo_read_data[8];
                gmii_txd <= tx_fifo_read_data[7:0];
                if (tx_read_valid && !tx_fifo_read_data[8]) begin
                    tx_active <= 0;
                    tx_start_delay <= 0;
                end
            end
        end
    end

    // Preserve the final RX_ER indication through the CDC FIFO. A single
    // idle entry after RX_DV falls lets the RMII receiver close the frame.
    assign rx_write_valid = gmii_clk_en && (gmii_rx_dv || rx_previous_dv);
    assign rx_fifo_write_data = {gmii_rx_er, gmii_rx_dv, gmii_rxd};
    assign rx_read_ready = rx_active && rx_phase == 2'd3 && rx_read_valid;

    aes50_async_fifo #(.WIDTH(10), .DEPTH(16)) rx_fifo (
        .reset, .write_clk(gmii_rx_clk), .write_valid(rx_write_valid),
        .write_data(rx_fifo_write_data), .write_ready(rx_write_ready),
        .read_clk(rmii_clk), .read_ready(rx_read_ready),
        .read_valid(rx_read_valid), .read_data(rx_fifo_read_data)
    );

    always_ff @(posedge gmii_rx_clk) begin
        if (rx_domain_reset) begin
            rx_previous_dv <= 0;
            rx_overflow <= 0;
        end else if (gmii_clk_en) begin
            rx_previous_dv <= gmii_rx_dv;
            if (rx_write_valid && !rx_write_ready) rx_overflow <= 1;
        end
    end

    always_ff @(posedge rmii_clk) begin
        if (rmii_domain_reset) begin
            rx_phase <= 0;
            rx_latched <= 0;
            rmii_crs_dv <= 0;
            rmii_rx_er <= 0;
            rmii_rxd <= 0;
            rx_active <= 0;
            rx_start_delay <= 0;
        end else if (!rx_active) begin
            rmii_crs_dv <= 0;
            rmii_rx_er <= 0;
            rmii_rxd <= 0;
            if (rx_read_valid) begin
                rx_start_delay <= rx_start_delay + 1'b1;
                if (rx_start_delay == 5'd15) rx_active <= 1;
            end
        end else if (rx_read_valid) begin
            if (rx_phase == 0) rx_latched <= rx_fifo_read_data;
            rmii_rxd <= rx_phase == 0 ? rx_fifo_read_data[1:0] :
                        rx_phase == 1 ? rx_latched[3:2] :
                        rx_phase == 2 ? rx_latched[5:4] : rx_latched[7:6];
            rmii_crs_dv <= rx_phase == 0 ? rx_fifo_read_data[8] : rx_latched[8];
            rmii_rx_er <= rx_phase == 0 ? rx_fifo_read_data[9] : rx_latched[9];
            rx_phase <= rx_phase + 1'b1;
            if (rx_phase == 2'd3 && !rx_latched[8]) begin
                rx_active <= 0;
                rx_start_delay <= 0;
            end
        end else begin
            rx_phase <= 0;
            rmii_crs_dv <= 0;
            rmii_rx_er <= 0;
            rmii_rxd <= 0;
        end
    end
endmodule
