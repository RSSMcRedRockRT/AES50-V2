module tb_ultrazed_audio_demo;
    timeunit 1ns;
    timeprecision 1ps;

    logic sys_clk = 0;
    always #1.666666667ns sys_clk = ~sys_clk;

    wire bck, lrck, din;
    ultrazed_audio_demo #(.ENABLE_ILA(0)) dut (
        .user_sys_clk_p(sys_clk), .user_sys_clk_n(~sys_clk),
        .dac_bck(bck), .dac_lrck(lrck), .dac_din(din)
    );

    task automatic read_channel(input bit channel, output logic signed [23:0] pcm);
        for (int bit_index = 0; bit_index < 32; bit_index++) begin
            @(posedge bck);
            if (lrck !== channel) $fatal(1, "Unexpected LRCK in slot %0d", bit_index);
            if (bit_index >= 1 && bit_index <= 24) pcm = {pcm[22:0], din};
            else if (din !== 0) $fatal(1, "Unexpected padding in slot %0d", bit_index);
        end
    endtask

    logic signed [23:0] left, right;
    realtime frame_start, previous_frame;
    int expected, difference;
    initial begin
        // Advance past the first muted frame and test two full tone periods.
        @(negedge lrck);
        for (int i = 0; i < 96; i++) begin
            @(negedge lrck);
            frame_start = $realtime;
            if (i > 0 && (frame_start - previous_frame < 20.82us ||
                          frame_start - previous_frame > 20.85us))
                $fatal(1, "Unexpected stereo frame interval %0.3f ns",
                       frame_start - previous_frame);
            previous_frame = frame_start;
            read_channel(0, left);
            read_channel(1, right);
            expected = int'(4194304.0 * $sin(6.283185307179586 * (i % 48) / 48.0));
            difference = int'(left) - expected;
            if (left !== right || difference < -1 || difference > 1)
                $fatal(1, "Frame %0d: left=%0d right=%0d expected=%0d", i, left, right, expected);
        end
        $display("PASS: 96 stereo I2S frames at 48 kHz, two full 1 kHz tone periods");
        $finish;
    end

    initial begin
        #4ms;
        $fatal(1, "Timed out waiting for I2S frames");
    end
endmodule
