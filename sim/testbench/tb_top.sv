module aes50_cable_direction #(
    parameter integer DATA_DELAY_NS = 80,
    parameter integer CORRUPT_FRAME = -1, LATE_FRAME = -1,
    parameter integer LATE_DELAY_NS = 9520
) (
    input logic clk, connected, tx_en,
    input logic [1:0] txd,
    output wire [2:0] rx
);
    timeunit 1ns; timeprecision 1fs;
    integer frame = 0, symbol = 0;
    logic old_en = 0;
    logic [2:0] on_time = 0, delayed = 0;
    logic [2:0] normal_symbol, late_symbol;
    assign rx = connected ? (on_time | delayed) : 3'b0;
    always @(negedge clk) begin
        normal_symbol = 0; late_symbol = 0;
        if (!connected) begin
            old_en = 0; symbol = 0;
            frame = 2;
        end else begin
            if (old_en && !tx_en) begin
                frame++; symbol = 0;
            end
            old_en = tx_en;
            if (tx_en) begin
                if (frame == LATE_FRAME) late_symbol = {1'b1, txd};
                else normal_symbol = {1'b1, txd ^ ((frame == CORRUPT_FRAME && symbol == 5764) ? 2'b01 : 2'b00)};
                symbol++;
            end
        end
        // A transport delay must preserve transitions shorter than the cable delay.
        on_time <= #(DATA_DELAY_NS) normal_symbol;
        delayed <= #(DATA_DELAY_NS + LATE_DELAY_NS) late_symbol;
    end
endmodule

module tb_top #(parameter bit FAULT = 0, parameter bit SGMII_BRIDGE = 0);
    timeunit 1ns; timeprecision 1fs;
    localparam realtime AUDIO_PERIOD = 1000000000.0/49152000;
    localparam int SAMPLES = FAULT ? 8239 : 4139;
`ifdef AES50_VIVADO_PROJECT
    localparam VECTOR_PREFIX = "";
`else
    localparam VECTOR_PREFIX = "sim/vectors/";
`endif
    logic audio_clk = 0, rmii_clk = 0, reset = 1, connected = 1;
    always #(AUDIO_PERIOD/2) audio_clk = ~audio_clk;
    always #10 rmii_clk = ~rmii_clk;

    logic [47:0] input_a = 0, input_b = 0;
    logic [192:0] reference_data [0:SAMPLES-1];
    wire [47:0] output_a, output_b;
    wire a_sync, b_sync, to_a_sync, to_b_sync, a_ce, b_ce;
    wire a_en, b_en, a_locked, b_locked, a_miss, b_miss, a_reject, b_reject;
    wire a_to, a_ro, b_to, b_ro;
    wire [1:0] a_d, b_d;
    wire [2:0] a_rx, b_rx;
    wire a_rx_er, b_rx_er;
    wire raw_to_b_sync, raw_to_a_sync;
    integer rejected_a = 0, rejected_b = 0, missed_a = 0, missed_b = 0;
    integer truncated_a = 0, truncated_b = 0;

    assign #(3*AUDIO_PERIOD) raw_to_b_sync = a_sync;
    assign #(3*AUDIO_PERIOD) raw_to_a_sync = b_sync;
    assign to_b_sync = connected && raw_to_b_sync;
    assign to_a_sync = connected && raw_to_a_sync;
    if (SGMII_BRIDGE) begin : gmii_path
        logic gmii_clk = 0;
        integer phase = 0;
        wire ce = phase == 9;
        wire a_gmii_en, b_gmii_en;
        wire [7:0] a_gmii_data, b_gmii_data;
        wire a_overflow, b_overflow;
        always #4 gmii_clk = ~gmii_clk;
        always @(posedge gmii_clk) phase <= ce ? 0 : phase + 1;

        rmii_gmii_bridge a_bridge (
            .rmii_clk, .gmii_tx_clk(gmii_clk), .gmii_rx_clk(gmii_clk),
            .reset(reset || !connected), .gmii_clk_en(ce),
            .rmii_tx_en(a_en), .rmii_txd(a_d),
            .gmii_tx_en(a_gmii_en), .gmii_txd(a_gmii_data),
            .gmii_rx_dv(b_gmii_en), .gmii_rx_er(1'b0), .gmii_rxd(b_gmii_data),
            .rmii_crs_dv(a_rx[2]), .rmii_rx_er(a_rx_er), .rmii_rxd(a_rx[1:0]),
            .bridge_overflow(a_overflow)
        );
        rmii_gmii_bridge b_bridge (
            .rmii_clk, .gmii_tx_clk(gmii_clk), .gmii_rx_clk(gmii_clk),
            .reset(reset || !connected), .gmii_clk_en(ce),
            .rmii_tx_en(b_en), .rmii_txd(b_d),
            .gmii_tx_en(b_gmii_en), .gmii_txd(b_gmii_data),
            .gmii_rx_dv(a_gmii_en), .gmii_rx_er(1'b0), .gmii_rxd(a_gmii_data),
            .rmii_crs_dv(b_rx[2]), .rmii_rx_er(b_rx_er), .rmii_rxd(b_rx[1:0]),
            .bridge_overflow(b_overflow)
        );
        always @(posedge gmii_clk)
            if (!reset && (a_overflow || b_overflow)) $fatal(1, "GMII bridge overflow");
    end else begin : rmii_path
        assign a_rx_er = 1'b0;
        assign b_rx_er = 1'b0;
        aes50_cable_direction #(.CORRUPT_FRAME(FAULT ? 0 : -1)) forward_cable (
            .clk(rmii_clk), .connected, .tx_en(a_en), .txd(a_d), .rx(b_rx));
        aes50_cable_direction #(.LATE_FRAME(FAULT ? 1 : -1)) return_cable (
            .clk(rmii_clk), .connected, .tx_en(b_en), .txd(b_d), .rx(a_rx));
    end
    aes50_endpoint #(.MASTER(1), .PCM_TEST_PORT(1)) a (
        .audio_clk, .rmii_clk, .reset, .sync_in(to_a_sync), .sync_out(a_sync), .locked(a_locked), .sample_ce(a_ce),
        .pcm_in(input_a), .pcm_out(output_a), .codec_adc_ws(1'b0), .codec_adc_sd(1'b0),
        .codec_bclk(), .codec_dac_ws(), .codec_dac_sd(), .crs_dv(a_rx[2]), .rx_er(a_rx_er), .rxd(a_rx[1:0]),
        .tx_en(a_en), .txd(a_d), .tx_overflow(a_to), .rx_overflow(a_ro),
        .rejected(a_reject), .missing(a_miss), .parity_rows());
    aes50_endpoint #(.MASTER(0), .PCM_TEST_PORT(1)) b (
        .audio_clk, .rmii_clk, .reset, .sync_in(to_b_sync), .sync_out(b_sync), .locked(b_locked), .sample_ce(b_ce),
        .pcm_in(input_b), .pcm_out(output_b), .codec_adc_ws(1'b0), .codec_adc_sd(1'b0),
        .codec_bclk(), .codec_dac_ws(), .codec_dac_sd(), .crs_dv(b_rx[2]), .rx_er(b_rx_er), .rxd(b_rx[1:0]),
        .tx_en(b_en), .txd(b_d), .tx_overflow(b_to), .rx_overflow(b_ro),
        .rejected(b_reject), .missing(b_miss), .parity_rows());

    always @(posedge rmii_clk) begin
        if (a_reject) begin
            if (connected) rejected_a++;
            else truncated_a++;
        end
        if (b_reject) begin
            if (connected) rejected_b++;
            else truncated_b++;
        end
        if (a_ro || b_ro) $fatal(1, "RX overflow");
    end
    always @(posedge audio_clk) begin
        if (a_miss) missed_a++;
        if (b_miss) missed_b++;
        if (a_to || b_to) $fatal(1, "TX overflow");
    end

    initial begin
        if (FAULT) $readmemh({VECTOR_PREFIX, "top_fault.hex"}, reference_data);
        else $readmemh({VECTOR_PREFIX, "top_normal.hex"}, reference_data);
        repeat (6) @(negedge audio_clk);
        reset = 0;
        for (int tick = 0; tick < SAMPLES; tick++) begin
            if (tick != 0) do @(negedge audio_clk); while (!a_ce);
            {input_a, input_b} = reference_data[tick][191:96];
            if (connected && !reference_data[tick][192]) begin
                // Drop before the current sample so the hardware watchdog expires first.
                $fatal(1, "disconnect was not scheduled before sample %0d", tick);
            end
            connected = reference_data[tick][192];
            repeat (64) @(posedge audio_clk);
            #1;
            if ({output_a, output_b} !== reference_data[tick][95:0])
                $fatal(1, "top case %0d sample %0d got %h %h expected %h", FAULT, tick, output_a, output_b, reference_data[tick][95:0]);
            if (tick+1 < SAMPLES && !reference_data[tick+1][192]) begin
                repeat (896) @(negedge audio_clk);
                connected = 0;
            end
        end
        if (FAULT && (rejected_b != 1 || rejected_a != 0 || missed_a != 1 || missed_b != 1 ||
                      truncated_a != 1 || truncated_b != 1))
            $fatal(1, "fault counts reject %0d/%0d miss %0d/%0d truncate %0d/%0d",
                   rejected_a, rejected_b, missed_a, missed_b, truncated_a, truncated_b);
        if (!FAULT && (rejected_a || rejected_b || missed_a || missed_b)) $fatal(1, "unexpected fault");
        $display("PASS dual-board case %0d, SGMII bridge=%0d, %0d stereo samples per direction", FAULT, SGMII_BRIDGE, SAMPLES);
        $finish;
    end
endmodule
