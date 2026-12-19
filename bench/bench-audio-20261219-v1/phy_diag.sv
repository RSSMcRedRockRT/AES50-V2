module phy_diag (
    input wire sysclk_p, sysclk_n,
    output wire phy_reset_n,
    output logic mdc = 0,
    inout wire mdio
);
    wire clk_in, clk;
    IBUFDS sysclk (.I(sysclk_p), .IB(sysclk_n), .O(clk_in));
    BUFG clk_buf (.I(clk_in), .O(clk));
    logic [23:0] startup = 0;
    always_ff @(posedge clk) if (!startup[23]) startup <= startup + 1'b1;
    assign phy_reset_n = |startup[23:22];

    logic [8:0] divider = 0;
    logic [5:0] bit_index = 0;
    logic [4:0] reg_index = 0;
    logic [15:0] sampled_word = 0;
    logic ack = 0;
    logic [31:0] acknowledged = 0;
    logic [31:0] sweep_count = 0;
    logic [15:0] values [0:31];
    localparam logic [4:0] PHY_ADDR = 5'd7;
    wire [45:0] header = {32'hffffffff, 2'b01, 2'b10, PHY_ADDR, reg_index};
    assign mdio = (bit_index < 46 && !header[45-bit_index]) ? 1'b0 : 1'bz;

    always_ff @(posedge clk) begin
        if (!startup[23]) begin
            divider <= 0;
        end else if (divider == 9'd299) begin
            divider <= 0;
            mdc <= !mdc;
            if (!mdc) begin
                if (bit_index == 47)
                    ack <= !mdio;
                if (bit_index >= 48)
                    sampled_word <= {sampled_word[14:0], mdio};
                if (bit_index == 63) begin
                    values[reg_index] <= {sampled_word[14:0], mdio};
                    acknowledged[reg_index] <= ack;
                    reg_index <= reg_index + 1'b1;
                    if (reg_index == 31)
                        sweep_count <= sweep_count + 1'b1;
                end
            end else begin
                bit_index <= bit_index + 1'b1;
            end
        end else begin
            divider <= divider + 1'b1;
        end
    end

    phy_ila analyzer (
        .clk(clk),
        .probe0(sweep_count),
        .probe1(acknowledged),
        .probe2({values[27], values[17], values[10], values[9],
                 values[5], values[4], values[3], values[2], values[1], values[0]})
    );
endmodule
