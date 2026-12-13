module rmii_tx (
    input  logic       clk, rst,
    input  logic       in_valid,
    output logic       in_ready,
    input  logic [7:0] in_data,
    input  logic       in_last,
    output logic       tx_en,
    output logic [1:0] txd,
    output logic       underflow
);
    timeunit 1ns;
    timeprecision 1ps;

    typedef enum logic [2:0] {IDLE, PREAMBLE, BODY, FCS, GAP} state_t;
    state_t state;
    logic [5:0] symbol;
    logic [1:0] byte_phase;
    logic [7:0] octet;
    logic last_octet;
    logic [31:0] crc, crc_next, fcs_shift;

    function automatic logic [31:0] crc_dibit(
        input logic [31:0] seed, input logic [1:0] bits_in
    );
        logic [31:0] value;
        value = seed;
        for (int bit_index = 0; bit_index < 2; bit_index++) begin
            value = (value >> 1) ^ ((value[0] ^ bits_in[bit_index]) ?
                    32'hedb88320 : 32'h00000000);
        end
        return value;
    endfunction

    // Supply a padded MAC body starting at the destination address. Once a
    // frame starts, every in_ready strobe requires the next byte.
    assign in_ready = !rst && (state == IDLE ||
                               (state == BODY && byte_phase == 2'd3 && !last_octet));
    assign crc_next = crc_dibit(crc, octet[1:0]);

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            tx_en <= 1'b0;
            txd <= '0;
            underflow <= 1'b0;
            symbol <= '0;
            byte_phase <= '0;
            octet <= '0;
            last_octet <= 1'b0;
            crc <= '1;
            fcs_shift <= '0;
        end else begin
            tx_en <= 1'b0;
            txd <= '0;
            underflow <= 1'b0;
            case (state)
                IDLE: if (in_valid) begin
                    octet <= in_data;
                    last_octet <= in_last;
                    crc <= '1;
                    symbol <= '0;
                    state <= PREAMBLE;
                end
                PREAMBLE: begin
                    tx_en <= 1'b1;
                    txd <= (symbol == 6'd31) ? 2'b11 : 2'b01;
                    symbol <= symbol + 1'b1;
                    if (symbol == 6'd31) begin
                        byte_phase <= '0;
                        state <= BODY;
                    end
                end
                BODY: begin
                    tx_en <= 1'b1;
                    txd <= octet[1:0];
                    octet <= octet >> 2;
                    crc <= crc_next;
                    byte_phase <= byte_phase + 1'b1;
                    if (byte_phase == 2'd3) begin
                        if (last_octet) begin
                            fcs_shift <= ~crc_next;
                            symbol <= '0;
                            state <= FCS;
                        end else if (in_valid) begin
                            octet <= in_data;
                            last_octet <= in_last;
                        end else begin
                            // Abort at the byte boundary without appending an FCS.
                            underflow <= 1'b1;
                            symbol <= '0;
                            state <= GAP;
                        end
                    end
                end
                FCS: begin
                    tx_en <= 1'b1;
                    txd <= fcs_shift[1:0];
                    fcs_shift <= fcs_shift >> 2;
                    symbol <= symbol + 1'b1;
                    if (symbol == 6'd15) begin
                        symbol <= '0;
                        state <= GAP;
                    end
                end
                GAP: begin
                    symbol <= symbol + 1'b1;
                    if (symbol == 6'd47) state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
