// Two little-endian signed 32-bit words per stereo frame, left first.
module ddr_song_player (
    input wire clk, ready_n, calibrated, sample_tick,
    input wire [31:0] length,
    output wire [31:0] position,
    output wire [47:0] pcm,
    output wire [31:0] pcm_araddr,
    output logic pcm_arvalid,
    input wire pcm_arready, pcm_rvalid,
    input wire [31:0] pcm_rdata,
    input wire [1:0] pcm_rresp,
    output logic pcm_rready
);
    timeunit 1ns;
    timeprecision 1ps;
    // The host holds length at zero until every write has completed.
    logic [31:0] meta, synced;
    (* ASYNC_REG = "TRUE" *) logic [1:0] init, cal;
    logic [31:0] previous, frames;
    always_ff @(posedge clk or negedge ready_n)
        if (!ready_n) init <= 0;
        else init <= {init[0], 1'b1};
    always_ff @(posedge clk) begin
        cal <= {cal[0], calibrated};
        meta <= length;
        synced <= meta;
        previous <= synced;
    end

    logic [47:0] fifo [0:63];
    logic [6:0] head, tail;
    logic [26:0] fetch, index;
    logic right, running, fault, underrun;
    logic [23:0] left;
    wire [6:0] level = tail - head;
    wire active = frames != 0 && frames == previous && cal[1] && !fault;
    assign pcm = active && running && level != 0 ? fifo[head[5:0]] : 48'd0;
    assign pcm_araddr = {2'b00, fetch, right, 2'b00};
    assign position = {cal[1], fault, underrun, running, 1'b0, index};

    always_ff @(posedge clk) begin
        if (!init[1]) begin
            frames <= 0;
            pcm_arvalid <= 0;
            pcm_rready <= 0;
            fault <= 0;
        end else begin
            // Finish an outstanding AXI transfer before accepting a new song.
            if (pcm_arvalid && pcm_arready) begin
                pcm_arvalid <= 0;
                pcm_rready <= 1;
            end
            if (pcm_rready && pcm_rvalid) pcm_rready <= 0;
            if (!pcm_arvalid && !pcm_rready) begin
                if (!active) begin
                    if (previous == synced && cal[1] && previous <= 32'h08000000)
                        frames <= previous;
                    else frames <= 0;
                    if (previous == 0) fault <= 0;
                end else if (level < 64) pcm_arvalid <= 1;
            end
        end
        if (!init[1] || !active) begin
            head <= 0;
            tail <= 0;
            index <= 0;
            running <= 0;
            underrun <= 0;
            if (!init[1] || !pcm_arvalid) begin
                fetch <= 0;
                right <= 0;
            end
        end else begin
            if (pcm_rready && pcm_rvalid) begin
                if (pcm_rresp != 0) fault <= 1;
                right <= !right;
                if (!right) left <= pcm_rdata[31:8];
                else begin
                    fifo[tail[5:0]] <= {left, pcm_rdata[31:8]};
                    tail <= tail + 1'b1;
                    fetch <= fetch == frames-1 ? 0 : fetch + 1'b1;
                end
            end
            if (level >= 32) running <= 1;
            if (running && sample_tick) begin
                if (level == 0) begin
                    running <= 0;
                    underrun <= 1;
                end else begin
                    head <= head + 1'b1;
                    index <= index == frames-1 ? 0 : index + 1'b1;
                end
            end
        end
    end
endmodule
