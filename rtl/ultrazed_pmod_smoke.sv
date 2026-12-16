module ultrazed_pmod_smoke (
    input  wire user_sys_clk_p,
    input  wire user_sys_clk_n,
    output wire [3:0] pmod_ja_out
);
    timeunit 1ns;
    timeprecision 1ps;

    wire sys_clk;
    reg [27:0] counter = 28'd0;

    IBUFDS #(
        .DIFF_TERM("FALSE"),
        .IBUF_LOW_PWR("TRUE")
    ) sys_clk_buf (
        .I(user_sys_clk_p),
        .IB(user_sys_clk_n),
        .O(sys_clk)
    );

    always @(posedge sys_clk) begin
        counter <= counter + 1'b1;
    end

    assign pmod_ja_out = {4{counter[27]}};
endmodule
