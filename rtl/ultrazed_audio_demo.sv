module ultrazed_audio_demo #(
    parameter bit ENABLE_ILA = 1
) (
    input  wire user_sys_clk_p,
    input  wire user_sys_clk_n,
    output wire dac_bck,
    output wire dac_lrck,
    output wire dac_din
);
    timeunit 1ns;
    timeprecision 1ps;

    wire sys_clk;
    wire feedback, feedback_buf, audio_ref, ila_clk, bclk, locked;
    IBUFDS sys_clk_buf (.I(user_sys_clk_p), .IB(user_sys_clk_n), .O(sys_clk));

    // 300 MHz / 5 * 16 / 78.125 = 12.288 MHz nominal.
    MMCME4_BASE #(
        .CLKIN1_PERIOD(3.333),
        .DIVCLK_DIVIDE(5),
        .CLKFBOUT_MULT_F(16.0),
        .CLKOUT0_DIVIDE_F(78.125)
    ) audio_mmcm (
        .CLKIN1(sys_clk), .CLKFBIN(feedback_buf), .CLKFBOUT(feedback),
        .CLKOUT0(audio_ref), .LOCKED(locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG feedback_clock (.I(feedback), .O(feedback_buf));
    BUFGCE_DIV #(.BUFGCE_DIVIDE(4)) bit_clock (
        .I(audio_ref), .CE(1'b1), .CLR(1'b0), .O(bclk)
    );
    ODDRE1 forward_bclk (
        .C(bclk), .D1(1'b1), .D2(1'b0), .SR(1'b0), .Q(dac_bck)
    );

    (* ASYNC_REG = "TRUE" *) logic [1:0] reset_sync = '1;
    always_ff @(posedge bclk or negedge locked) begin
        if (!locked) reset_sync <= '1;
        else reset_sync <= {reset_sync[0], 1'b0};
    end
    wire rst = reset_sync[1];

    logic [5:0] frame_bit;
    always_ff @(posedge bclk) begin
        if (rst) frame_bit <= '0;
        else frame_bit <= frame_bit + 1'b1;
    end

    wire signed [23:0] sample;
    // Update PCM before the I²S transmitter latches the next stereo frame.
    pcm_test_tone tone (
        .clk(bclk), .rst(rst), .sample_tick(frame_bit == 6'd62),
        .sample_valid(), .sample(sample)
    );
    aes50_i2s_tx tx (
        .bclk(bclk), .rst(rst), .pcm({sample, sample}),
        .ws(dac_lrck), .sd(dac_din)
    );

    if (ENABLE_ILA) begin : debug_capture
        BUFG debug_clock (.I(audio_ref), .O(ila_clk));
        // Sample halfway between the reference clock's rising edges.
        logic [2:0] pins;
        always_ff @(negedge ila_clk) begin
            pins <= {bclk, dac_lrck, dac_din};
        end
        audio_ila ila (
            .clk(ila_clk), .probe0(pins[2]), .probe1(pins[1]), .probe2(pins[0])
        );
    end
endmodule
