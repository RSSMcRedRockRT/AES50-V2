// One 48-bit word per stereo sample, left channel in bits 47:24.
// The synchronous ROM prefetches between sample ticks. The consumer accepts
// the current word on sample_tick and the following word is ready two clocks later.
module pcm_song_player #(
    parameter integer SAMPLES = 1,
    parameter MEM_FILE = "song.hex",
    parameter bit LOOP = 1
) (
    input wire clk, reset, sample_tick,
    output wire [47:0] pcm,
    output logic finished = 0
);
    timeunit 1ns;
    timeprecision 1ps;
    localparam integer ADDRESS_BITS = SAMPLES > 1 ? $clog2(SAMPLES) : 1;
    (* rom_style = "block" *) logic [47:0] memory [0:SAMPLES-1];
    logic [ADDRESS_BITS-1:0] address = 0;
    logic [47:0] prefetched;

    initial $readmemh(MEM_FILE, memory);
    always_ff @(posedge clk) prefetched <= memory[address];
    assign pcm = reset || finished ? 48'd0 : prefetched;

    always_ff @(posedge clk) begin
        if (reset) begin
            address <= 0;
            finished <= 0;
        end else if (sample_tick && !finished) begin
            if (address == ADDRESS_BITS'(SAMPLES-1)) begin
                address <= 0;
                finished <= !LOOP;
            end else address <= address + 1'b1;
        end
    end
endmodule
