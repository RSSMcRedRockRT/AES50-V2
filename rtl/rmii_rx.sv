module rmii_rx (
    input logic clk, rst, crs_dv, rx_er,
    input logic [1:0] rxd,
    output logic valid, error,
    output logic [1:0] dibit
);
    timeunit 1ns;
    timeprecision 1ps;

    logic active, second, pending_valid, pending_error, tail_candidate;
    logic [1:0] pending;

    // The first dibit of a tail nibble is valid if the next CRS_DV is high.
    assign valid = pending_valid || (tail_candidate && crs_dv);
    assign dibit = valid ? pending : 2'b00;
    assign error = valid && pending_error;

    always_ff @(posedge clk) begin
        if (rst) begin
            active <= 0; second <= 0; pending_valid <= 0; pending_error <= 0;
            pending <= 0; tail_candidate <= 0;
        end else begin
            pending <= rxd;
            pending_error <= rx_er || (!active && crs_dv && pending_error);
            pending_valid <= crs_dv && (active || rxd != 0);
            tail_candidate <= active && !second && !crs_dv;
            if (!active) begin
                if (crs_dv && rxd != 0) begin
                    active <= 1;
                    second <= 1;
                end
            end else if (second && !crs_dv) begin
                active <= 0;
                second <= 0;
            end else second <= !second;
        end
    end
endmodule
