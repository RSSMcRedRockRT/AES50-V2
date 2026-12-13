package aes50_frame_pkg;
    timeunit 1ns;
    timeprecision 1ps;

    function automatic logic [7:0] header(input integer idx, input logic marked);
        case (idx)
            0: header = 8'h02;
            12: header = 8'h88;
            13: header = 8'hdd;
            14: header = 8'h01;
            16: header = 8'h31;
            17: header = marked ? 8'h11 : 8'h01;
            18: header = 8'h46;
            21: header = marked ? 8'haa : 8'h1a;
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
    logic [4:0] header_index, column;
    logic [3:0] row;
    logic [1:0] byte_index;
    logic [351:0] audio;
    logic [31:0] word_data, parity [0:5];

    assign block_ready = !active && body_ready && !rst;
    assign body_valid = active || block_valid;
    assign body_last = active && in_payload && row == 10 && column == 31 && byte_index == 3;
    assign body_byte = !active ? header(0, 1'b0) :
                       in_payload ? word_data[8*byte_index+:8] : header(int'(header_index), marked);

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
            audio <= 0; header_index <= 0; row <= 0; column <= 0; byte_index <= 0;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else if (block_valid && block_ready) begin
            active <= 1; in_payload <= 0; marked <= block_data[288];
            audio <= pack_audio(block_data[287:0]);
            header_index <= 1; row <= 0; column <= 0; byte_index <= 0;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else if (active && body_ready) begin
            if (!in_payload) begin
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

module aes50_frame_rx (
    input logic clk, rst, valid, error,
    input logic [1:0] dibit,
    output logic accepted, rejected,
    output logic [288:0] block_data,
    output logic [3:0] parity_rows
);
    timeunit 1ns;
    timeprecision 1ps;

    import aes50_frame_pkg::*;
    localparam logic [12:0] FRAME_DIBITS = 13'd5768;
    localparam logic [12:0] PAYLOAD_START = 13'd120, PAYLOAD_END = 13'd5752;
    logic [12:0] count;
    logic [31:0] crc, shift, word_next, parity [0:5];
    logic [351:0] audio;
    logic [3:0] row, bad_rows;
    logic [4:0] column;
    logic [7:0] frame_byte;
    logic [4:0] header_index;
    logic bad, marked, row_bad, parity_bad;

    assign frame_byte = {dibit, shift[31:26]};
    assign word_next = {dibit, shift[31:2]};
    assign header_index = count[6:2] - 5'd8;
    always @* begin
        parity_bad = 0;
        for (int p = 0; p < 6; p++)
            if (int'(column) == parity_column(p) && word_next != parity[p]) parity_bad = 1;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            accepted <= 0; rejected <= 0; block_data <= 0; parity_rows <= 0;
            count <= 0; crc <= '1; shift <= 0; audio <= 0; row <= 0; column <= 0;
            bad <= 0; marked <= 0; row_bad <= 0; bad_rows <= 0;
            for (int p = 0; p < 6; p++) parity[p] <= '1;
        end else begin
            accepted <= 0; rejected <= 0;
            if (valid) begin
                if (count <= FRAME_DIBITS) count <= count + 1'b1;
                shift <= word_next;
                if (error) bad <= 1;
                if (count < 32) begin
                    if (dibit != (count == 31 ? 2'b11 : 2'b01)) bad <= 1;
                end else begin
                    crc <= crc_dibit(crc, dibit);
                    if (count < PAYLOAD_START && count[1:0] == 3) begin
                        if (header_index == 17) begin
                            marked <= frame_byte == 8'h11;
                            if (frame_byte != 8'h11 && frame_byte != 8'h01) bad <= 1;
                        end else if (((header_index >= 12 && header_index <= 14) || header_index >= 16) &&
                                     frame_byte != header(int'(header_index), marked)) bad <= 1;
                    end else if (count >= PAYLOAD_START && count < PAYLOAD_END && count[3:0] == 4'd7) begin
                        column <= column + 1'b1;
                        if (column == 0) audio[32*row+:32] <= word_next;
                        if (column == 31) begin
                            row <= row + 1'b1;
                            if (row_bad || parity_bad) bad_rows <= bad_rows + 1'b1;
                            row_bad <= 0;
                            for (int p = 0; p < 6; p++) parity[p] <= '1;
                        end else begin
                            if (parity_bad) row_bad <= 1;
                            for (int p = 0; p < 6; p++)
                                if ((int'(column) & (31 ^ parity_column(p))) == 0)
                                    parity[p] <= parity[p] ^ word_next;
                        end
                    end
                end
            end else if (count != 0) begin
                if (count == FRAME_DIBITS && crc == 32'hdebb20e3 && !bad && !error) begin
                    accepted <= 1;
                    block_data <= {marked, unpack_audio(audio)};
                    parity_rows <= bad_rows;
                end else rejected <= 1;
                count <= 0; crc <= '1; row <= 0; column <= 0;
                bad <= 0; marked <= 0; row_bad <= 0; bad_rows <= 0;
                for (int p = 0; p < 6; p++) parity[p] <= '1;
            end
        end
    end
endmodule
