module tb_cdc;
    timeunit 1ns; timeprecision 1fs;
    localparam integer AUDIO_TICKS = 1024;
    localparam realtime AUDIO_PERIOD = 1000000000.0/49152000;
    logic ac = 0, rc = 0, reset = 0, sample_ce = 0, rx_valid = 0;
    always #(AUDIO_PERIOD/2) ac = ~ac;
    always #10 rc = ~rc;
    logic [47:0] input_pcm = 0;
    logic [298:0] rx_input = 0;
    wire collect_valid, tx_ready, tx_valid, rx_ready, rx_read_valid, playback_ready, missing;
    wire [288:0] collected, tx_output;
    wire [298:0] rx_output;
    wire [47:0] pcm_out;
    logic [47:0] input_ref [0:11], playback_ref [0:23];
    logic [48:0] missing_ref [0:23];
    logic [320:0] tx_src [0:1], tx_dst [0:1], rx_src [0:1], rx_dst [0:1];
    integer src_count, dst_count, rx_count, trial;
    realtime entered_at [0:1], maximum_margin_used = 0.0;

    aes50_collect collect (.clk(ac), .rst(reset), .sample_ce, .pcm(input_pcm),
        .valid(collect_valid), .block_data(collected));
    aes50_block_fifo tx (.reset, .write_domain_reset(1'b0), .read_domain_reset(1'b0),
        .write_clk(ac), .write_valid(collect_valid), .write_data(collected),
        .write_ready(tx_ready), .read_clk(rc), .read_ready(1'b1), .read_valid(tx_valid), .read_data(tx_output));
    aes50_block_fifo #(.WIDTH(299), .REGISTER_OUTPUT(1)) rx (
        .reset, .write_domain_reset(1'b0), .read_domain_reset(1'b0),
        .write_clk(rc), .write_valid(rx_valid), .write_data(rx_input),
        .write_ready(rx_ready), .read_clk(ac), .read_ready(playback_ready), .read_valid(rx_read_valid), .read_data(rx_output));
    aes50_playback playback (.clk(ac), .rst(reset), .sample_ce, .valid(rx_read_valid), .ready(playback_ready),
        .block_slot(rx_output[298:289]), .block_data(rx_output[288:0]), .pcm(pcm_out), .missing);

    initial begin
        $readmemh("sim/vectors/tx_pcm.hex", input_ref);
        $readmemh("sim/vectors/rx_playback.hex", playback_ref);
        $readmemh("sim/vectors/rx_playback_missing.hex", missing_ref);
        $readmemh("sim/vectors/tx_cdc_before.hex", tx_src);
        $readmemh("sim/vectors/tx_cdc_after.hex", tx_dst);
        $readmemh("sim/vectors/rx_cdc_before.hex", rx_src);
        $readmemh("sim/vectors/rx_cdc_after.hex", rx_dst);
        for (trial = 0; trial < 2; trial++) begin
            src_count = 0; dst_count = 0; rx_count = 0;
            reset = 1;
            #200; reset = 0;
            fork
                begin
                    repeat (3) @(negedge ac);
                    for (int i = 0; i < 24; i++) begin
                        sample_ce = 1;
                        input_pcm = i < 12 ? input_ref[i] : 0;
                        @(posedge ac);
                        if (collect_valid !== (i != 0 && i%6 == 0)) $fatal(1, "collect strobe");
                        if (collect_valid && src_count < 2) begin
                            if (!tx_ready || i != int'(tx_src[src_count][320:289]) || collected !== tx_src[src_count][288:0])
                                $fatal(1, "TX CDC source");
                            entered_at[src_count] = $realtime;
                            src_count++;
                        end
                        #1;
                        if ({missing, pcm_out} !== (trial == 0 ? {1'b0, playback_ref[i]} : missing_ref[i]))
                            $fatal(1, "playback case %0d slot %0d: %h", trial, i, pcm_out);
                        @(negedge ac); sample_ce = 0;
                        repeat (AUDIO_TICKS-1) @(negedge ac);
                    end
                end
                begin
                    for (int cycle = 0; cycle < 19500; cycle++) begin
                        @(negedge rc);
                        rx_valid = rx_count < 2 && cycle == int'(rx_src[rx_count][320:289]) && (trial == 0 || rx_count != 0);
                        if (rx_count < 2 && cycle == int'(rx_src[rx_count][320:289])) begin
                            rx_input = {10'(rx_count), rx_src[rx_count][288:0]};
                            if (!rx_ready || rx_dst[rx_count][288:0] !== rx_src[rx_count][288:0]) $fatal(1, "RX CDC source");
                            rx_count++;
                        end
                        @(posedge rc);
                        if (tx_valid && dst_count < 2) begin
                            if (tx_output !== tx_dst[dst_count][288:0] || $realtime-entered_at[dst_count] > 60.001)
                                $fatal(1, "TX CDC destination");
                            dst_count++;
                        end
                    end
                end
                begin
                    for (int n = trial; n < 2; n++) begin
                        realtime written, used;
                        do @(posedge rc); while (!rx_valid || int'(rx_input[298:289]) != n);
                        written = $realtime;
                        wait (rx_read_valid && rx_output[298:289] == 10'(n));
                        used = $realtime-written;
                        if (rx_output[288:0] !== rx_dst[n][288:0] || used > 3*AUDIO_PERIOD+0.001)
                            $fatal(1, "RX CDC destination");
                        if (used > maximum_margin_used) maximum_margin_used = used;
                    end
                end
            join
            if (src_count != 2 || dst_count != 2 || rx_count != 2) $fatal(1, "CDC event count");
        end
        if (60.0 + 20.0 + 60.0 + 4*AUDIO_PERIOD > 9540.0) $fatal(1, "CDC budget");
        $display("PASS TX/RX CDC, PCM playout, missing block, RX visibility max %0.3f ns", maximum_margin_used);
        $finish;
    end
endmodule
