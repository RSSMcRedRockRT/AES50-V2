module tb_i2s;
    timeunit 1ns; timeprecision 1ps;
    logic bclk = 1, rst = 1;
    logic ws_in = 1, sd_in = 0;
    wire ws_out, sd_out, valid;
    logic [47:0] tx_pcm = 0;
    wire [47:0] rx_pcm;
    logic [1:0] input_ref [0:767], output_ref [0:1535];
    logic [47:0] pcm_in [0:11], pcm_out [0:23];
    aes50_i2s_rx rx (.bclk, .rst, .ws(ws_in), .sd(sd_in), .valid, .pcm(rx_pcm));
    aes50_i2s_tx tx (.bclk, .rst, .pcm(tx_pcm), .ws(ws_out), .sd(sd_out));

    initial begin
        $readmemh("sim/vectors/i2s_input.hex", input_ref);
        $readmemh("sim/vectors/i2s_output.hex", output_ref);
        $readmemh("sim/vectors/tx_pcm.hex", pcm_in);
        $readmemh("sim/vectors/rx_playback.hex", pcm_out);
        #5; bclk = 0; #5; bclk = 1; #1; rst = 0;
        for (int tick = 0; tick < 1536; tick++) begin
            tx_pcm = pcm_out[tick/64];
            {ws_in, sd_in} = tick < 768 ? input_ref[tick] : 2'b10;
            #5; bclk = 0; #5; bclk = 1; #1;
            if ({ws_out, sd_out} !== output_ref[tick]) $fatal(1, "I2S TX edge %0d", tick);
            if (valid !== (tick < 768 && tick%64 == 56)) $fatal(1, "I2S RX valid edge %0d", tick);
            if (valid && rx_pcm !== pcm_in[tick/64]) $fatal(1, "I2S RX PCM %0d", tick/64);
        end
        $display("PASS I2S pins and stereo PCM");
        $finish;
    end
endmodule
