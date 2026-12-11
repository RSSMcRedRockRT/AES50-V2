module pcm_loopback #(
    parameter int SAMPLE_BITS = 24
) (
    input logic clk, rst,
    input logic in_valid,
    output logic in_ready,
    input logic signed [SAMPLE_BITS-1:0] in_left, in_right,
    output logic out_valid,
    input logic out_ready,
    output logic signed [SAMPLE_BITS-1:0] out_left, out_right
);
    timeunit 1ns;
    timeprecision 1ps;

    assign in_ready = !rst && (!out_valid || out_ready);

    always_ff @(posedge clk) begin
        if (rst) begin
            out_valid <= 1'b0;
            out_left <= '0;
            out_right <= '0;
        end else if (in_ready) begin
            out_valid <= in_valid;
            if (in_valid) begin
                out_left <= in_left;
                out_right <= in_right;
            end
        end
    end
endmodule
