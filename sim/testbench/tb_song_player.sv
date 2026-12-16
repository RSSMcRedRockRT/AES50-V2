module tb_song_player;
    timeunit 1ns;
    timeprecision 1ps;
    logic clk = 0, reset = 1, tick = 0;
    always #5 clk = !clk;
    wire [47:0] loop_pcm, once_pcm, single_pcm;
    wire loop_finished, once_finished;
    logic [47:0] expected [0:4];
    pcm_song_player #(.SAMPLES(5), .MEM_FILE("build/sim/song-unit.hex")) looping (
        .clk, .reset, .sample_tick(tick), .pcm(loop_pcm), .finished(loop_finished));
    pcm_song_player #(.SAMPLES(5), .MEM_FILE("build/sim/song-unit.hex"), .LOOP(0)) once (
        .clk, .reset, .sample_tick(tick), .pcm(once_pcm), .finished(once_finished));
    pcm_song_player #(.SAMPLES(1), .MEM_FILE("build/sim/song-single.hex")) single (
        .clk, .reset, .sample_tick(tick), .pcm(single_pcm), .finished());

    initial begin
        $readmemh("build/sim/song-unit.hex", expected);
        for (int epoch = 0; epoch < 2; epoch++) begin
            reset = 1;
            tick = 0;
            repeat (4) @(negedge clk);
            if (loop_pcm !== 0 || once_pcm !== 0) $fatal(1, "reset must mute playback");
            reset = 0;
            repeat (4) @(negedge clk);
            for (int index = 0; index < 17; index++) begin
                if (loop_pcm !== expected[index % 5] || loop_finished)
                    $fatal(1, "loop sample %0d", index);
                if (once_pcm !== (index < 5 ? expected[index] : 48'd0) || once_finished !== (index >= 5))
                    $fatal(1, "one-shot sample %0d", index);
                if (single_pcm !== 48'h123456fedcba) $fatal(1, "single-word ROM");
                tick = 1;
                @(negedge clk);
                tick = 0;
                repeat (3 + index % 4) @(negedge clk);
            end
        end
        $display("PASS song player signed stereo, prefetch, loop, end, reset and one-word ROM");
        $finish;
    end
endmodule
