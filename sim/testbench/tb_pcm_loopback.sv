module tb_pcm_loopback;
    timeunit 1ns;
    timeprecision 1ps;

    localparam int COUNT = 4800;
    localparam real PI = 3.141592653589793;
    typedef logic signed [23:0] sample_t;
    logic clk = 0, rst = 1;
    logic in_valid = 0, in_ready, out_valid, out_ready = 0;
    sample_t in_left = 0, in_right = 0, out_left, out_right;
    sample_t left_samples [COUNT], right_samples [COUNT];
    int sent = 0, received = 0, cycle = 0, stalls = 0;
    logic stalled = 0;
    logic [47:0] held_samples;

    pcm_loopback dut (.*);
    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (!rst) begin
            if (stalled && (out_valid !== 1'b1 ||
                {out_left, out_right} !== held_samples))
                $fatal(1, "Output changed during backpressure");
            stalled = out_valid && !out_ready;
            if (stalled) begin
                held_samples = {out_left, out_right};
                stalls++;
            end
            if (out_valid && out_ready) begin
                if (received >= sent || received >= COUNT)
                    $fatal(1, "Unexpected output at index %0d", received);
                if (out_left !== left_samples[received] ||
                    out_right !== right_samples[received])
                    $fatal(1, "PCM mismatch at index %0d", received);
                received++;
            end
            if (in_valid && in_ready) sent++;
        end
    end

    initial begin
        for (int i = 0; i < COUNT; i++) begin
            left_samples[i] = sample_t'($rtoi(4194304.0 * $sin(2.0 * PI * 1000.0 * i / 48000.0)));
            right_samples[i] = sample_t'($rtoi(2097152.0 * $sin(2.0 * PI * 1500.0 * i / 48000.0)));
        end
        left_samples[1] = 24'sh800000;
        right_samples[1] = 24'sh7fffff;
        left_samples[2] = 24'sh7fffff;
        right_samples[2] = 24'sh800000;
        repeat (3) @(negedge clk);
        if (out_valid !== 1'b0) $fatal(1, "Output valid during reset");
        rst = 0;
        while (received < COUNT) begin
            out_ready = (cycle % 11 < 8);
            in_valid = sent < COUNT;
            if (in_valid) begin
                in_left = left_samples[sent];
                in_right = right_samples[sent];
            end
            cycle++;
            @(negedge clk);
        end
        in_valid = 0;
        out_ready = 1;
        repeat (4) @(negedge clk);
        if (out_valid !== 1'b0 || sent != COUNT || stalls == 0)
            $fatal(1, "Incomplete transfer, drain, or stall coverage");
        $display("PASS: %0d stereo sample pairs, %0d stalled cycles", received, stalls);
        $finish;
    end

    initial begin
        #1000000;
        $fatal(1, "Timed out: sent=%0d received=%0d", sent, received);
    end
endmodule
