module tb_fec;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, rst = 1, valid = 0;
    logic [1:0] dibit = 0;
    always #10 clk = ~clk;
    wire accepted, rejected;
    wire [8:0] corrected_bits;
    wire [3:0] parity_rows;
    wire [288:0] block_data;
    aes50_frame_rx dut (.clk, .rst, .valid, .error(1'b0), .dibit, .accepted,
        .rejected, .block_data, .corrected_bits, .parity_rows);
    wire lean_accepted, lean_rejected;
    wire [8:0] lean_corrected;
    wire [3:0] lean_parity_rows;
    wire [288:0] lean_block;
    aes50_frame_rx #(.ENABLE_FEC(0)) lean (.clk, .rst, .valid, .error(1'b0), .dibit,
        .accepted(lean_accepted), .rejected(lean_rejected), .block_data(lean_block),
        .corrected_bits(lean_corrected), .parity_rows(lean_parity_rows));

    logic [1442*8-1:0] frame;
    logic [288:0] expected, previous;
    logic [288:0] lean_previous;
    logic accept;
    logic lean_accept;
    logic [8:0] fixes;
    logic [3:0] rows;
    integer fd, report, total = 0;
    string label;
    initial begin
        fd = $fopen("build/sim/fec.txt", "r");
        report = $fopen("build/sim/fec-results.csv", "w");
        if (!fd || !report) $fatal(1, "FEC files");
        $fdisplay(report, "case,python_accept,rtl_accept,python_bits,rtl_bits,rows");
        $dumpfile("build/sim/fec.vcd");
        $dumpvars(0, valid, accepted, rejected, corrected_bits, parity_rows, block_data,
                  dut.lanes, dut.delta, dut.uncorrectable, dut.payload_crc, dut.audio_fix);
        repeat (2) @(negedge clk);
        rst = 0;
        while ($fscanf(fd, "%s %h %b %d %d %h", label, frame, accept, fixes, rows, expected) == 6) begin
            previous = block_data;
            lean_previous = lean_block;
            lean_accept = accept && fixes == 0;
            valid = 1;
            for (int i = 0; i < 5768; i++) begin
                dibit = frame[2*i+:2];
                @(negedge clk);
                if ({accepted, rejected} !== 0) $fatal(1, "%s early delivery", label);
                if ({lean_accepted, lean_rejected} !== 0) $fatal(1, "%s early lean delivery", label);
            end
            valid = 0;
            @(negedge clk);
            $fdisplay(report, "%s,%b,%b,%0d,%0d,%0d", label, accept, accepted, fixes,
                      corrected_bits, accepted ? parity_rows : 0);
            if (accepted !== accept || rejected !== !accept || corrected_bits !== fixes ||
                (accept && rows !== parity_rows) || block_data !== (accept ? expected : previous))
                $fatal(1, "%s accept=%b fixes=%d rows=%d delta=%h", label, accepted,
                       corrected_bits, parity_rows, dut.delta);
            if (lean_accepted !== lean_accept || lean_rejected !== !lean_accept ||
                lean_corrected !== 9'd0 || lean_parity_rows !== 4'd0 ||
                lean_block !== (lean_accept ? expected : lean_previous))
                $fatal(1, "%s FEC-disabled receive", label);
            total++;
        end
        $fclose(report);
        if (total != 114 || !$feof(fd)) $fatal(1, "incomplete FEC vectors: %0d", total);
        $display("PASS FEC: %0d full frames, enabled and disabled", total);
        $finish;
    end
endmodule
