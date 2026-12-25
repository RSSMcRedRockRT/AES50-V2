package aes50_frame_pkg;
    timeunit 1ns;
    timeprecision 1ps;

    // Candidate header CRC: init FF, input bit 0 first, direct output.
    function automatic logic [7:0] crc8_byte(input logic [7:0] state, data);
        logic [7:0] c;
        c = state;
        for (int i = 0; i < 8; i++)
            c = {c[6:0], 1'b0} ^ ((c[7] ^ data[i]) ? 8'h07 : 8'h00);
        return c;
    endfunction

    function automatic logic [7:0] header(input integer idx, input logic marked);
        case (idx)
            0: header = 8'h02;
            12: header = 8'h88;
            13: header = 8'hdd;
            14: header = 8'h01;
            16: header = 8'h31;
            17: header = marked ? 8'h11 : 8'h01;
            18: header = 8'h46;
            default: header = 0;
        endcase
    endfunction

    function automatic integer parity_column(input integer idx);
        case (idx)
            0: parity_column = 15;
            1: parity_column = 23;
            2: parity_column = 27;
            3: parity_column = 29;
            4: parity_column = 30;
            default: parity_column = 31;
        endcase
    endfunction

    function automatic integer pcm_position(input integer bit_index);
        return bit_index + ((bit_index >= 26) ? 2 : 0);
    endfunction

    function automatic logic [351:0] pack_audio(input logic [287:0] pcm);
        logic [351:0] result;
        result = 0;
        for (int s = 0; s < 6; s++)
            for (int b = 0; b < 48; b++)
                result[58*s+pcm_position(b)] = pcm[287-48*s-24*(b%2)-b/2];
        return result;
    endfunction

    function automatic logic [287:0] unpack_audio(input logic [351:0] segment);
        logic [287:0] result;
        for (int s = 0; s < 6; s++)
            for (int b = 0; b < 48; b++)
                result[287-48*s-24*(b%2)-b/2] = segment[58*s+pcm_position(b)];
        return result;
    endfunction

    function automatic logic [351:0] aux_segment(input integer lane);
        for (int b = 0; b < 352; b++)
            aux_segment[b] = (2*b+lane)%11 != 0 && (2*b+lane)%11 != 10;
    endfunction

    function automatic logic [31:0] crc_dibit(input logic [31:0] seed, input logic [1:0] dibit);
        logic [31:0] next_crc;
        next_crc = seed;
        for (int b = 0; b < 2; b++)
            next_crc = (next_crc >> 1) ^ ((next_crc[0] ^ dibit[b]) ? 32'hedb88320 : 32'd0);
        return next_crc;
    endfunction
endpackage

module aes50_frame_tx (
    input logic clk, rst,
    input logic block_valid,
    output logic block_ready,
    input logic [288:0] block_data,
    output logic body_valid,
    input logic body_ready,
    output logic [7:0] body_byte,
    output logic body_last
);
    timeunit 1ns;
    timeprecision 1ps;

    import aes50_frame_pkg::*;
    localparam logic [351:0] AUX_EVEN = aux_segment(0), AUX_ODD = aux_segment(1);
    logic active, marked, in_payload;
    logic [7:0] header_crc;
    logic [4:0] header_index, column;
    logic [3:0] row;
    logic [1:0] byte_index;
    logic [351:0] audio;
    logic [31:0] word_data, parity [0:5];

    assign block_ready = !active && body_ready && !rst;
    assign body_valid = active || block_valid;
    assign body_last = active && in_payload && row == 10 && column == 31 && byte_index == 3;
    assign body_byte = !active ? header(0, 1'b0) :
                       in_payload ? word_data[8*byte_index+:8] :
                       header_index == 21 ? header_crc : header(int'(header_index), marked);

    always @* begin
        word_data = 0;
        case (column)
            0: word_data = audio[32*row+:32];
            26: word_data = AUX_EVEN[32*row+:32];
            28: word_data = AUX_ODD[32*row+:32];
            default: for (int p = 0; p < 6; p++)
                if (int'(column) == parity_column(p)) word_data = parity[p];
        endcase
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            active <= 0; in_payload <= 0; marked <= 0;
            header_crc <= '1;
            audio <= 0; header_index <= 0; row <= 0; column <= 0; byte_index <= 0;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else if (block_valid && block_ready) begin
            active <= 1; in_payload <= 0; marked <= block_data[288];
            header_crc <= '1;
            audio <= pack_audio(block_data[287:0]);
            header_index <= 1; row <= 0; column <= 0; byte_index <= 0;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else if (active && body_ready) begin
            if (!in_payload) begin
                if (header_index >= 16 && header_index < 21)
                    header_crc <= crc8_byte(header_crc, body_byte);
                if (header_index == 21) in_payload <= 1;
                else header_index <= header_index + 1'b1;
            end else begin
                byte_index <= byte_index + 1'b1;
                if (byte_index == 3) begin
                    column <= column + 1'b1;
                    if (column == 31) begin
                        row <= row + 1'b1;
                        for (int p = 0; p < 6; p++) parity[p] <= '1;
                    end else for (int p = 0; p < 6; p++)
                        if ((int'(column) & (31 ^ parity_column(p))) == 0)
                            parity[p] <= parity[p] ^ word_data;
                    if (body_last) active <= 0;
                end
            end
        end
    end
endmodule

module aes50_frame_rx #(
    parameter bit ENABLE_FEC = 1,
    parameter bit FILTER_DESTINATION = 0, FILTER_SOURCE = 0, FILTER_USER = 0,
    parameter logic [47:0] DESTINATION = 48'h020000000000, SOURCE = 48'd0,
    parameter logic [7:0] USER_BYTE = 8'd0
) (
    input logic clk, rst, valid, error,
    input logic [1:0] dibit,
    output logic accepted, rejected,
    output logic [288:0] block_data,
    output logic [3:0] parity_rows,
    // Sample alongside accepted/rejected. A truncated header has no valid fields.
    output logic header_complete,
    output logic [175:0] header_bytes,
    output wire [7:0] header_errors,
    output logic [8:0] corrected_bits
);
    timeunit 1ns;
    timeprecision 1ps;

    import aes50_frame_pkg::*;
    localparam logic [12:0] FRAME_DIBITS = 13'd5768;
    localparam logic [12:0] PAYLOAD_START = 13'd120, PAYLOAD_END = 13'd5752;
    logic [12:0] count;
    logic in_payload;
    logic [31:0] crc, shift, word_next, parity [0:5];
    logic [351:0] audio;
    logic [3:0] row, bad_rows;
    logic [4:0] column;
    logic [7:0] frame_byte;
    logic [7:0] header_crc;
    logic bad, uncorrectable;
    logic [351:0] audio_fix;
    logic [8:0] fix_count;
    logic [31:0] syndrome [0:4];
    logic [31:0] lanes, delta, payload_crc;
    logic [4:0] pair_idx;
    wire [31:0] odd = parity[5] ^ word_next;
    wire [31:0] any_check = parity[0] | parity[1] | parity[2] | parity[3] | parity[4];
    wire [31:0] column_zero = odd & parity[0] & parity[1] & parity[2] & parity[3] & parity[4];

    // CRC is linear in the error pattern. Scan two correction words per
    // clock, so the last row finishes within the 16 dibits of the FCS.
    // Precompute the parallel 64-bit reflected CRC transform at elaboration.
    function automatic logic [63:0] crc_mask(input integer output_bit);
        logic [31:0] impulse;
        impulse = 32'hedb88320;
        for (int i = 63; i >= 0; i--) begin
            crc_mask[i] = impulse[output_bit];
            impulse = (impulse >> 1) ^ (impulse[0] ? 32'hedb88320 : 32'd0);
        end
    endfunction
    logic [31:0] matching;
    always @* begin
        matching = lanes;
        for (int p = 0; p < 4; p++)
            matching = matching & (pair_idx[3-p] ? ~syndrome[p] : syndrome[p]);
    end
    wire [63:0] crc_input = {matching & ~syndrome[4], (matching & syndrome[4]) ^ delta};
    wire [31:0] next_delta;
    for (genvar k = 0; k < 32; k++) begin : delta_bit
        localparam logic [63:0] MASK = crc_mask(k);
        assign next_delta[k] = ^(crc_input & MASK);
    end
    wire intact = crc == 32'hdebb20e3;
    wire repaired = ENABLE_FEC && !uncorrectable && fix_count != 0 && pair_idx == 16 &&
                    (payload_crc ^ delta) == ~shift;

    // First wire octet is the most significant byte. Match sw.wire.HeaderError.
    wire [47:0] destination = header_bytes[175:128];
    wire [47:0] source = header_bytes[127:80];
    wire [7:0] flags = header_bytes[39:32];
    wire marked = flags == 8'h11;
    wire [7:0] mismatch;
    assign mismatch[0] = FILTER_DESTINATION && destination != DESTINATION;
    assign mismatch[1] = FILTER_SOURCE && source != SOURCE;
    assign mismatch[2] = FILTER_USER && header_bytes[55:48] != USER_BYTE;
    assign mismatch[3] = header_bytes[79:64] != 16'h88dd;
    assign mismatch[4] = header_bytes[63:56] != 8'h01;
    assign mismatch[5] = header_bytes[47:40] != 8'h31 || header_bytes[31:8] != 24'h460000;
    assign mismatch[6] = !marked && flags != 8'h01;
    assign mismatch[7] = header_bytes[7:0] != header_crc;
    assign header_errors = header_complete ? mismatch : 8'd0;

    assign frame_byte = {dibit, shift[31:26]};
    assign word_next = {dibit, shift[31:2]};

    always_ff @(posedge clk) begin
        if (rst) begin
            accepted <= 0; rejected <= 0; block_data <= 0; parity_rows <= 0;
            in_payload <= 0;
            count <= 0; crc <= '1; shift <= 0; audio <= 0; row <= 0; column <= 0;
            bad <= 0; header_complete <= 0; header_bytes <= 0; bad_rows <= 0;
            uncorrectable <= 0; corrected_bits <= 0; fix_count <= 0; audio_fix <= 0;
            pair_idx <= 16; lanes <= 0; delta <= 0; payload_crc <= 0;
            for (int p = 0; p < 5; p++) syndrome[p] <= 0;
            header_crc <= '1;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else begin
            accepted <= 0; rejected <= 0;
            if (valid) begin
                if (ENABLE_FEC && pair_idx < 16) begin
                    delta <= next_delta;
                    pair_idx <= pair_idx + 1'b1;
                end
                if (count <= FRAME_DIBITS) count <= count + 1'b1;
                if (count == PAYLOAD_START - 1'b1) in_payload <= 1;
                if (count == PAYLOAD_END - 1'b1) in_payload <= 0;
                shift <= word_next;
                if (error) bad <= 1;
                if (count < 32) begin
                    header_crc <= '1;
                    header_complete <= 0;
                    if (dibit != (count == 31 ? 2'b11 : 2'b01)) bad <= 1;
                end else begin
                    crc <= crc_dibit(crc, dibit);
                    if (count < PAYLOAD_START && count[1:0] == 3) begin
                        // Four dibits per byte; exclude the final check octet.
                        if (count >= PAYLOAD_START - 24 && count < PAYLOAD_START - 4)
                            header_crc <= crc8_byte(header_crc, frame_byte);
                        header_bytes <= {header_bytes[167:0], frame_byte};
                        header_complete <= count == PAYLOAD_START - 1'b1;
                    end
                    if (in_payload && count[3:0] == 4'd7) begin
                        column <= column + 1'b1;
                        if (column == 0) audio[32*row+:32] <= word_next;
                        if (column == 31) begin
                            // Five failed checks encode the complemented column
                            // per bit lane. Even parity with a syndrome is not SEC.
                            if (ENABLE_FEC) begin
                                for (int p = 0; p < 5; p++) syndrome[p] <= parity[p];
                                lanes <= odd;
                                pair_idx <= 0;
                                if (|(any_check & ~odd)) uncorrectable <= 1;
                                if (|(any_check | odd)) bad_rows <= bad_rows + 1'b1;
                                fix_count <= fix_count + 9'($countones(odd));
                                audio_fix[32*row+:32] <= column_zero;
                                if (row == 10) payload_crc <= crc_dibit(crc, dibit);
                            end
                            row <= row + 1'b1;
                            for (int p = 0; p < 6; p++) parity[p] <= '1;
                        end else begin
                            for (int p = 0; p < 6; p++)
                                if ((int'(column) & (31 ^ parity_column(p))) == 0)
                                    parity[p] <= parity[p] ^ word_next;
                        end
                    end
                end
            end else if (count != 0) begin
                corrected_bits <= 0;
                if (count == FRAME_DIBITS && (intact || repaired) && !bad && !error &&
                    header_complete && header_errors == 0) begin
                    accepted <= 1;
                    block_data <= {marked, unpack_audio(intact || !ENABLE_FEC ? audio : audio ^ audio_fix)};
                    corrected_bits <= intact ? 0 : fix_count;
                    parity_rows <= bad_rows;
                end else rejected <= 1;
                count <= 0; crc <= '1; row <= 0; column <= 0;
                in_payload <= 0;
                bad <= 0; bad_rows <= 0;
                uncorrectable <= 0; fix_count <= 0; pair_idx <= 16; delta <= 0;
                for (int p = 0; p < 6; p++) parity[p] <= '1;
            end
        end
    end
endmodule
