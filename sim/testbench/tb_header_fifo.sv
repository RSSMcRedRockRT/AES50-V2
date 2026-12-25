// Exercise the stage-1 receiver through its actual RMII pins, before playback starts.
module tb_header_fifo;
    timeunit 1ns; timeprecision 1ps;
    logic audio_clk = 0, rmii_clk = 0, reset = 1, crs_dv = 0;
    logic [1:0] rxd = 0;
    always #10 rmii_clk = ~rmii_clk;
    always #(500000000.0/49152000) audio_clk = ~audio_clk;
    wire sync_in, rejected, overflow;
    logic [1442*8-1:0] frames [0:2];
    integer accepts = 0, rejects = 0;

    aes50_sync_tx master (.clk(audio_clk), .rst(reset), .sync_out(sync_in));
    aes50_endpoint #(.MASTER(0)) rx (.audio_clk, .rmii_clk, .reset, .sync_in,
        .pcm_in(48'd0), .codec_adc_ws(1'b0), .codec_adc_sd(1'b0),
        .crs_dv, .rx_er(1'b0), .rxd, .rejected, .rx_overflow(overflow));

    always @(posedge rmii_clk) begin
        if (rx.accepted) begin
            if (rx.frame_rx.corrected_bits !== 1) $fatal(1, "expected repaired frame");
            accepts++;
        end
        if (rejected) rejects++;
        if (overflow) $fatal(1, "FIFO overflow");
    end

    initial begin
        $readmemh("build/sim/header_fifo.hex", frames);
        repeat (5) @(negedge rmii_clk);
        reset = 0;
        repeat (100) @(negedge rmii_clk);
        if (rx.rmii_rst !== 0) $fatal(1, "receiver did not lock");
        for (int f = 0; f < 4; f++) begin
            crs_dv = 1;
            for (int j = 0; j < 5768; j++) begin
                rxd = frames[f < 2 ? f : 2][2*j+:2];
                // Same lane in two words, then only the first PCM sign bit.
                if ((f >= 2 && j == 120) || (f == 2 && j == 136)) rxd[0] = ~rxd[0];
                @(negedge rmii_clk);
            end
            crs_dv = 0; rxd = 0;
            repeat (48) @(negedge rmii_clk);
            if (f < 3 && (accepts != 0 || rejects != f+1 || rx.rx_read_valid !== 0))
                $fatal(1, "invalid frame reached FIFO or was not rejected");
        end
        if (accepts != 1 || rejects != 3 || rx.rx_read_valid !== 1 ||
            rx.rx_slot_block[288:240] !== {1'b1, 24'd1, 24'hffffff})
            $fatal(1, "missing recovery ASSM or wrong first stereo pair");
        $display("PASS stage-1 RMII to FIFO: bad headers and double error rejected, PCM sign repaired");
        $finish;
    end
endmodule
