module aes50_block_fifo #(parameter integer WIDTH = 289) (
    input logic reset,
    input logic write_clk, write_valid,
    input logic [WIDTH-1:0] write_data,
    output logic write_ready,
    input logic read_clk, read_ready,
    output logic read_valid,
    output logic [WIDTH-1:0] read_data
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [WIDTH-1:0] storage [0:1];
    logic [1:0] write_pointer, read_pointer, write_gray, read_gray;
    wire [1:0] write_next = write_pointer + 2'd1;
    wire [1:0] read_next = read_pointer + 2'd1;
    (* ASYNC_REG = "TRUE" *) logic [1:0] write_meta, write_seen, read_meta, read_seen;
    (* ASYNC_REG = "TRUE" *) logic [1:0] write_reset, read_reset;

    always_ff @(posedge write_clk or posedge reset)
        if (reset) write_reset <= '1;
        else write_reset <= {write_reset[0], 1'b0};
    always_ff @(posedge read_clk or posedge reset)
        if (reset) read_reset <= '1;
        else read_reset <= {read_reset[0], 1'b0};

    assign write_ready = !write_reset[1] && write_gray != ~read_seen;
    assign read_valid = !read_reset[1] && read_gray != write_seen;
    assign read_data = storage[read_pointer[0]];

    always_ff @(posedge write_clk)
        if (write_valid && write_ready) storage[write_pointer[0]] <= write_data;

    always_ff @(posedge write_clk or posedge reset) begin
        if (reset) begin
            write_pointer <= 0; write_gray <= 0; read_meta <= 0; read_seen <= 0;
        end else if (!write_reset[1]) begin
            read_meta <= read_gray;
            read_seen <= read_meta;
            if (write_valid && write_ready) begin
                write_pointer <= write_next;
                write_gray <= write_next ^ (write_next >> 1);
            end
        end
    end

    always_ff @(posedge read_clk or posedge reset) begin
        if (reset) begin
            read_pointer <= 0; read_gray <= 0; write_meta <= 0; write_seen <= 0;
        end else if (!read_reset[1]) begin
            write_meta <= write_gray;
            write_seen <= write_meta;
            if (read_valid && read_ready) begin
                read_pointer <= read_next;
                read_gray <= read_next ^ (read_next >> 1);
            end
        end
    end
endmodule

module aes50_collect (
    input logic clk, rst, sample_ce,
    input logic [47:0] pcm,
    output logic valid,
    output logic [288:0] block_data
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [2:0] index;
    logic [9:0] sequence_number;
    logic complete;
    logic [287:0] samples;
    assign valid = sample_ce && complete && !rst;
    assign block_data = {sequence_number == 0, samples};
    always_ff @(posedge clk) begin
        if (rst) begin
            index <= 0; sequence_number <= 0; complete <= 0; samples <= 0;
        end else if (sample_ce) begin
            if (complete) sequence_number <= sequence_number + 1'b1;
            samples <= {samples[239:0], pcm};
            complete <= index == 5;
            index <= index == 5 ? 3'd0 : index + 1'b1;
        end
    end
endmodule

module aes50_playback (
    input logic clk, rst, sample_ce,
    input logic valid,
    output logic ready,
    input logic [9:0] block_slot,
    input logic [288:0] block_data,
    output logic [47:0] pcm,
    output logic missing
);
    timeunit 1ns;
    timeprecision 1ps;

    logic [3:0] priming;
    logic [2:0] index;
    logic [9:0] expected_slot, distance;
    logic [239:0] remaining;
    logic deadline, use_block;
    assign distance = block_slot - expected_slot;
    assign deadline = sample_ce && priming == 12 && index == 0;
    assign use_block = deadline && valid && distance == 0 && block_data[288] == (expected_slot == 0);
    assign ready = valid && (distance[9] || (deadline && distance == 0));
    always_ff @(posedge clk) begin
        if (rst) begin
            priming <= 0; index <= 0; expected_slot <= 0; remaining <= 0; pcm <= 0; missing <= 0;
        end else begin
            missing <= 0;
            if (sample_ce) begin
                if (priming != 12) begin
                    priming <= priming + 1'b1;
                    pcm <= 0;
                end else if (index == 0) begin
                    pcm <= use_block ? block_data[287:240] : 48'd0;
                    remaining <= use_block ? block_data[239:0] : 240'd0;
                    expected_slot <= expected_slot + 1'b1;
                    index <= 1;
                    missing <= !use_block;
                end else begin
                    pcm <= remaining[239:192];
                    remaining <= {remaining[191:0], 48'd0};
                    index <= index == 5 ? 3'd0 : index + 1'b1;
                end
            end
        end
    end
endmodule
