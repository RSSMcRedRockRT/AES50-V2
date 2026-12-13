module aes50_i2s_tx (
    input logic bclk, rst,
    input logic [47:0] pcm,
    output logic ws, sd
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [5:0] slot;
    logic [47:0] shift;

    always_ff @(negedge bclk) begin
        if (rst) begin
            slot <= 0;
            shift <= 0;
            ws <= 1;
            sd <= 0;
        end else begin
            ws <= slot[5];
            sd <= 0;
            slot <= slot + 1'b1;
            if (slot == 0) shift <= pcm;
            if (slot[4:0] >= 1 && slot[4:0] <= 24) begin
                sd <= shift[47];
                shift <= {shift[46:0], 1'b0};
            end
        end
    end
endmodule

module aes50_i2s_rx (
    input logic bclk, rst, ws, sd,
    output logic valid,
    output logic [47:0] pcm
);
    timeunit 1ns;
    timeprecision 1ps;

    logic previous, left_seen;
    logic [4:0] bit_index;
    logic [23:0] shift, left;

    always_ff @(posedge bclk) begin
        if (rst) begin
            previous <= 1;
            bit_index <= 0;
            shift <= 0;
            left <= 0;
            left_seen <= 0;
            valid <= 0;
            pcm <= 0;
        end else begin
            valid <= 0;
            previous <= ws;
            if (ws != previous) begin
                bit_index <= 1;
                if (!ws) left_seen <= 0;
            end else if (bit_index >= 1 && bit_index <= 24) begin
                bit_index <= bit_index + 1'b1;
                shift <= {shift[22:0], sd};
                if (bit_index == 24) begin
                    if (!ws) begin
                        left <= {shift[22:0], sd};
                        left_seen <= 1;
                    end else if (left_seen) begin
                        pcm <= {left, shift[22:0], sd};
                        valid <= 1;
                    end
                end
            end
        end
    end
endmodule
