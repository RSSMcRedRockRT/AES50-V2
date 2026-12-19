module pcm_test_tone (
    input  logic               clk, rst,
    input  logic               sample_tick,
    output logic               sample_valid,
    output logic signed [23:0] sample
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [5:0] phase;

    // A 48-sample period at 48 kHz gives 1 kHz at approximately -6 dBFS.
    function automatic logic signed [23:0] quarter_sine(input logic [3:0] index);
        case (index)
            4'd0: return 24'sd0;
            4'd1: return 24'sd547467;
            4'd2: return 24'sd1085566;
            4'd3: return 24'sd1605091;
            4'd4: return 24'sd2097152;
            4'd5: return 24'sd2553330;
            4'd6: return 24'sd2965821;
            4'd7: return 24'sd3327565;
            4'd8: return 24'sd3632374;
            4'd9: return 24'sd3875032;
            4'd10: return 24'sd4051387;
            4'd11: return 24'sd4158421;
            4'd12: return 24'sd4194304;
            default: return '0;
        endcase
    endfunction

    function automatic logic signed [23:0] sine(input logic [5:0] position);
        if (position <= 6'd12) return quarter_sine(4'(position));
        if (position < 6'd24) return quarter_sine(4'(6'd24 - position));
        if (position <= 6'd36) return -quarter_sine(4'(position - 6'd24));
        return -quarter_sine(4'(6'd48 - position));
    endfunction

    always_ff @(posedge clk) begin
        if (rst) begin
            phase <= '0;
            sample <= '0;
            sample_valid <= 1'b0;
        end else begin
            sample_valid <= sample_tick;
            if (sample_tick) begin
                sample <= sine(phase);
                phase <= (phase == 6'd47) ? '0 : phase + 1'b1;
            end
        end
    end
endmodule
