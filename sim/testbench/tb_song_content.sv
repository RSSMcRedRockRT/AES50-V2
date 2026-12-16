// Check every address of a prepared clip and its loop boundary using a short
// clock interval between consumer requests. Network timing is tested separately.
module tb_song_content;
    timeunit 1ns;
    timeprecision 1ps;
    parameter integer SAMPLES = 480000;
    parameter MEM_FILE = "build/music/song.hex";
    logic clk = 0, reset = 1, tick = 0;
    always #5 clk = !clk;
    logic [47:0] expected [0:SAMPLES-1];
    wire [47:0] pcm;
    wire finished;
    pcm_song_player #(.SAMPLES(SAMPLES), .MEM_FILE(MEM_FILE)) player (
        .clk, .reset, .sample_tick(tick), .pcm, .finished);
    initial begin
        $readmemh(MEM_FILE, expected);
        repeat (4) @(negedge clk);
        reset = 0;
        repeat (4) @(negedge clk);
        for (int index = 0; index < 2*SAMPLES+7; index++) begin
            if (pcm !== expected[index % SAMPLES] || finished)
                $fatal(1, "song ROM index %0d got %h expected %h", index, pcm, expected[index % SAMPLES]);
            tick = 1;
            @(negedge clk);
            tick = 0;
            repeat (3) @(negedge clk);
        end
        $display("PASS complete song ROM %0d stereo pairs, two loops and boundary", 2*SAMPLES+7);
        $finish;
    end
endmodule
