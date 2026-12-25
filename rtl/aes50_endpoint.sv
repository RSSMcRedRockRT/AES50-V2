module aes50_endpoint #(
    parameter bit MASTER = 1,
    parameter bit PCM_TEST_PORT = 0,
    parameter bit ENABLE_FEC = 1,
    parameter integer LOCK_TICKS = 0
) (
    input logic audio_clk, rmii_clk, reset,
    input logic sync_in,
    output logic sync_out, locked, sample_ce,
    output wire pcm_tx_tick,
    input logic [47:0] pcm_in,
    output logic [47:0] pcm_out,
    input logic codec_adc_ws, codec_adc_sd,
    output logic codec_bclk, codec_dac_ws, codec_dac_sd,
    input logic crs_dv, rx_er,
    input logic [1:0] rxd,
    output logic tx_en,
    output logic [1:0] txd,
    output logic tx_overflow, rx_overflow, rejected, missing,
    output logic [3:0] parity_rows
);
    timeunit 1ns;
    timeprecision 1ps;

    localparam integer ASSM_SAMPLES = 2048;
    // 16 ticks to the long pulse, 10 high, 2 synchronizer stages, 1 control edge.
    localparam logic [9:0] OBSERVED_PHASE_NEXT = 10'd30;
    logic audio_rst, rmii_rst, observed_assm, started, armed, prepared, run_sample;
    logic [9:0] phase;
    logic [10:0] until_start;
    logic sync_reset;
    logic [47:0] played, adc_pcm;
    logic adc_valid;
    wire master_start = MASTER && prepared;
    wire slave_start = !MASTER && sample_ce && until_start == 1;
    wire start_now = locked && armed && (master_start || slave_start);

    // A registered request avoids combinational logic on remote reset pins.
    // The external reset remains asynchronous if the audio clock stops.
    always_ff @(posedge audio_clk or posedge reset) begin
        if (reset) sync_reset <= 1;
        else sync_reset <= !locked;
    end
    assign run_sample = sample_ce && (started || start_now);
    assign pcm_tx_tick = run_sample;
    assign pcm_out = locked ? played : 48'd0;
    assign audio_rst = reset || !locked;
    aes50_sync_rx #(.LOCK_TICKS(LOCK_TICKS)) sync_rx (.clk(audio_clk), .rst(reset), .sync_in,
        .locked, .assm(observed_assm));
    if (MASTER) begin : master_clock
        logic unused_assm;
        aes50_sync_tx sync_tx (.clk(audio_clk), .rst(reset), .sync_out, .sample_ce, .assm(unused_assm),
            .prepare(prepared), .bclk(codec_bclk));
    end else begin : slave_clock
        assign sync_out = !reset && sync_in;
        assign sample_ce = !reset && phase == 0;
        assign codec_bclk = !phase[3];
        assign prepared = 0;
    end
    always_ff @(posedge audio_clk) begin
        if (audio_rst) begin
            phase <= 0; started <= 0; armed <= 0; until_start <= 0;
        end else begin
            phase <= phase + 1'b1;
            if (observed_assm && !armed) begin
                armed <= 1;
                phase <= OBSERVED_PHASE_NEXT;
                until_start <= 11'(ASSM_SAMPLES-6);
            end else if (sample_ce && until_start != 0) until_start <= until_start - 1'b1;
            if (start_now) started <= 1;
        end
    end

    aes50_i2s_rx adc (.bclk(codec_bclk), .rst(reset), .ws(codec_adc_ws), .sd(codec_adc_sd),
        .valid(adc_valid), .pcm(adc_pcm));
    // BCLK changes on audio_clk rising edges. Stage PCM on the opposite edge.
    logic [47:0] dac_pcm;
    always_ff @(negedge audio_clk) dac_pcm <= pcm_out;
    aes50_i2s_tx dac (.bclk(codec_bclk), .rst(reset), .pcm(dac_pcm), .ws(codec_dac_ws), .sd(codec_dac_sd));
    // ADC data is stable from the final right-channel bit to the next sample boundary.
    wire [47:0] source_pcm = PCM_TEST_PORT ? pcm_in : adc_pcm;

    logic collect_valid, tx_write_ready, tx_read_valid, tx_read_ready;
    logic [288:0] collected, tx_block;
    logic body_valid, body_ready, body_last;
    logic [7:0] body_byte;
    logic tx_underflow;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rmii_reset_pipe;
    always_ff @(posedge rmii_clk or posedge sync_reset)
        if (sync_reset) rmii_reset_pipe <= '1;
        else rmii_reset_pipe <= {rmii_reset_pipe[0], 1'b0};
    assign rmii_rst = rmii_reset_pipe[1];

    aes50_collect collect (.clk(audio_clk), .rst(audio_rst), .sample_ce(run_sample),
        .pcm(source_pcm), .valid(collect_valid), .block_data(collected));
    assign tx_overflow = collect_valid && !tx_write_ready;
    aes50_block_fifo #(.SHARED_DOMAIN_RESETS(1)) tx_fifo (
        .reset(sync_reset), .write_domain_reset(sync_reset), .read_domain_reset(rmii_rst),
        .write_clk(audio_clk), .write_valid(collect_valid),
        .write_data(collected), .write_ready(tx_write_ready), .read_clk(rmii_clk), .read_ready(tx_read_ready),
        .read_valid(tx_read_valid), .read_data(tx_block));
    aes50_frame_tx frame_tx (.clk(rmii_clk), .rst(rmii_rst), .block_valid(tx_read_valid), .block_ready(tx_read_ready),
        .block_data(tx_block), .body_valid, .body_ready, .body_byte, .body_last);
    rmii_tx phy_tx (.clk(rmii_clk), .rst(rmii_rst), .in_valid(body_valid), .in_ready(body_ready),
        .in_data(body_byte), .in_last(body_last), .tx_en, .txd, .underflow(tx_underflow));

    logic [3:0] samples_to_window;
    logic [9:0] window, window_gray, frame_slot;
    wire [9:0] next_window = window + 1'b1;
    (* ASYNC_REG = "TRUE" *) logic [9:0] window_meta, window_seen;
    logic rx_valid, rx_error, previous_valid, accepted, rx_write_ready, rx_read_valid, rx_read_ready;
    logic [1:0] rx_dibit;
    logic [288:0] rx_block;
    logic [298:0] rx_slot_block;

    // The nearest launch window changes halfway between nominal block launches.
    always_ff @(posedge audio_clk) begin
        if (audio_rst) begin
            samples_to_window <= 9; window <= 0; window_gray <= 0;
        end else if (run_sample) begin
            if (samples_to_window == 0) begin
                samples_to_window <= 5;
                window <= next_window;
                window_gray <= next_window ^ (next_window >> 1);
            end else samples_to_window <= samples_to_window - 1'b1;
        end
    end
    always_ff @(posedge rmii_clk) begin
        if (rmii_rst) begin
            window_meta <= 0; window_seen <= 0; previous_valid <= 0; frame_slot <= 0;
        end else begin
            window_meta <= window_gray;
            window_seen <= window_meta;
            previous_valid <= rx_valid;
            if (rx_valid && !previous_valid) begin
                for (int bit_index = 0; bit_index < 10; bit_index++)
                    frame_slot[bit_index] <= ^(window_seen >> bit_index);
            end
        end
    end
    rmii_rx phy_rx (.clk(rmii_clk), .rst(rmii_rst), .crs_dv, .rx_er, .rxd,
        .valid(rx_valid), .error(rx_error), .dibit(rx_dibit));
    aes50_frame_rx #(.ENABLE_FEC(ENABLE_FEC)) frame_rx (.clk(rmii_clk), .rst(rmii_rst), .valid(rx_valid), .error(rx_error),
        .dibit(rx_dibit), .accepted, .rejected, .block_data(rx_block), .parity_rows);
    assign rx_overflow = accepted && !rx_write_ready;
    aes50_block_fifo #(.WIDTH(299), .REGISTER_OUTPUT(1), .SHARED_DOMAIN_RESETS(1)) rx_fifo (
        .reset(sync_reset), .write_domain_reset(rmii_rst), .read_domain_reset(sync_reset),
        .write_clk(rmii_clk), .write_valid(accepted),
        .write_data({frame_slot, rx_block}), .write_ready(rx_write_ready), .read_clk(audio_clk),
        .read_ready(rx_read_ready), .read_valid(rx_read_valid), .read_data(rx_slot_block));
    aes50_playback playback (.clk(audio_clk), .rst(audio_rst), .sample_ce(run_sample),
        .valid(rx_read_valid), .ready(rx_read_ready), .block_slot(rx_slot_block[298:289]),
        .block_data(rx_slot_block[288:0]), .pcm(played), .missing);
endmodule
