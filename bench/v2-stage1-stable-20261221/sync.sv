module aes50_sync_tx #(
    parameter integer ASSM_SAMPLES = 2048
) (
    input logic clk, rst,
    output logic sync_out, sample_ce, assm, prepare, bclk
);
    timeunit 1ns;
    timeprecision 1ps;

    localparam integer SW = $clog2(ASSM_SAMPLES);
    logic [9:0] phase;
    logic [SW-1:0] sample_index;
    logic started;
    logic [3:0] width;

    assign width = started && sample_index == 0 && phase[9:4] < 2 ?
                   (phase[4] ? 4'd10 : 4'd6) : 4'd8;
    assign sync_out = !rst && phase[3:0] < width;
    assign sample_ce = !rst && phase == 0;
    assign assm = sample_ce && started && sample_index == 0;
    assign prepare = sample_ce && started && sample_index == SW'(ASSM_SAMPLES-6);
    assign bclk = !phase[3];

    always_ff @(posedge clk) begin
        if (rst) begin
            phase <= 0;
            sample_index <= 0;
            started <= 0;
        end else begin
            phase <= phase + 1'b1;
            if (&phase) begin
                if (sample_index == SW'(ASSM_SAMPLES-1)) begin
                    sample_index <= 0;
                    started <= 1;
                end else sample_index <= sample_index + 1'b1;
            end
        end
    end
endmodule

module aes50_sync_rx #(
    parameter integer LOCK_TICKS = 0
) (
    input logic clk, rst, sync_in,
    output logic locked, assm, rising_edge, echo_level
);
    timeunit 1ns;
    timeprecision 1ps;

    localparam integer QW = $clog2(LOCK_TICKS+2);
    localparam logic [7:0] WATCHDOG = 8'd128;
    (* ASYNC_REG = "TRUE" *) logic meta, level;
    logic previous, seen, rising_seen;
    logic [7:0] elapsed;
    logic [QW-1:0] qualifying;
    logic expired, below_lock_ticks, qualified;

    assign echo_level = level;
    assign rising_edge = level && !previous;
    assign expired = elapsed >= WATCHDOG-1'b1;
    if (LOCK_TICKS == 0) begin : immediate_lock
        assign below_lock_ticks = 1'b0;
        assign qualified = 1'b1;
    end else begin : timed_lock
        assign below_lock_ticks = qualifying < QW'(LOCK_TICKS);
        assign qualified = seen && !expired && !below_lock_ticks;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            meta <= 0;
            level <= 0;
            previous <= 0;
            seen <= 0;
            rising_seen <= 0;
            elapsed <= 0;
            qualifying <= 0;
            locked <= 0;
            assm <= 0;
        end else begin
            meta <= sync_in;
            level <= meta;
            previous <= level;
            assm <= 0;
            if (level != previous) begin
                elapsed <= 0;
                seen <= 1;
                rising_seen <= level;
                locked <= qualified;
                if (!seen || expired) qualifying <= 1;
                else if (below_lock_ticks) qualifying <= qualifying + 1'b1;
                // At the falling edge, elapsed is the observed high width minus one.
                assm <= !level && rising_seen && !expired && qualified && elapsed >= 8'd9 && elapsed <= 8'd10;
            end else if (seen) begin
                if (expired) begin
                    seen <= 0;
                    rising_seen <= 0;
                    locked <= 0;
                    qualifying <= 0;
                end else begin
                    elapsed <= elapsed + 1'b1;
                    if (below_lock_ticks) qualifying <= qualifying + 1'b1;
                end
            end
        end
    end
endmodule
