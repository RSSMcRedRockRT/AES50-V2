module tb_demo_blocks;
    timeunit 1ns;
    timeprecision 1ps;

    localparam real PI = 3.141592653589793;
    logic clk = 0, rst = 1;
    logic in_valid = 0, in_ready, in_last = 0;
    logic [7:0] in_data = 0;
    logic tx_en, underflow;
    logic [1:0] txd;
    logic sample_tick = 0, sample_valid;
    logic signed [23:0] sample;
    bit tone_done, rmii_done;

    rmii_tx rmii (.*);
    pcm_test_tone tone (.*);
    always #10 clk = ~clk;

    task automatic send_byte(input logic [7:0] data, input logic last);
        @(negedge clk);
        in_data = data;
        in_last = last;
        in_valid = 1;
        do @(posedge clk); while (!in_ready);
    endtask

    task automatic expect_byte(input logic [7:0] data, input bit abort_after = 0);
        for (int phase = 0; phase < 4; phase++) begin
            if (tx_en !== 1'b1 || txd !== data[phase * 2 +: 2] ||
                underflow !== (abort_after && phase == 3))
                $fatal(1, "Unexpected RMII signal for byte %h at dibit %d", data, phase);
            @(negedge clk);
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst = 0;
        wait (tone_done && rmii_done);
        $display("PASS: PCM tone and RMII framing, CRC, gap, underflow recovery");
        $finish;
    end

    initial begin
        wait (!rst);
        for (int i = 0; i < 96; i++) begin
            @(negedge clk);
            sample_tick = 1;
            @(negedge clk);
            if (sample_valid !== 1'b1 ||
                sample !== 24'($rtoi($floor(4194304.0 * $sin(2.0 * PI * i / 48.0) + 0.5))))
                $fatal(1, "Wrong PCM tone sample %d: %d", i, sample);
            sample_tick = 0;
            @(negedge clk);
            if (sample_valid !== 1'b0) $fatal(1, "Tone advanced without sample_tick");
        end
        tone_done = 1;
    end

    initial begin
        wait (!rst);
        fork
            begin
                for (int i = 0; i < 60; i++) send_byte(8'(i), i == 59);
                send_byte(8'h12, 0);
                @(negedge clk);
                in_valid = 0;
                do @(posedge clk); while (!in_ready);
                for (int i = 60; i < 120; i++) send_byte(8'(i), i == 119);
                @(negedge clk);
                in_valid = 0;
            end
            begin
                for (int frame_index = 0; frame_index < 3; frame_index++) begin
                    logic [31:0] expected_fcs;
                    int idle_cycles;
                    idle_cycles = 0;
                    while (!tx_en) begin
                        @(negedge clk);
                        idle_cycles++;
                    end
                    if (frame_index != 0 && idle_cycles < 48)
                        $fatal(1, "RMII interframe gap too short");
                    repeat (7) expect_byte(8'h55);
                    expect_byte(8'hd5);
                    if (frame_index == 1) begin
                        expect_byte(8'h12, 1);
                    end else begin
                        for (int i = 0; i < 60; i++)
                            expect_byte(8'(i + (frame_index == 0 ? 0 : 60)));
                        // Reference values from zlib.crc32 over the two byte sequences.
                        expected_fcs = frame_index == 0 ? 32'hb0ec7fee : 32'h7b9fa49e;
                        for (int i = 0; i < 4; i++) expect_byte(expected_fcs[i * 8 +: 8]);
                    end
                    if (tx_en !== 1'b0 || underflow !== 1'b0)
                        $fatal(1, "RMII frame or underflow pulse did not end");
                end
            end
        join
        rmii_done = 1;
    end

    initial begin
        #100000;
        $fatal(1, "Demo block simulation timed out");
    end
endmodule
