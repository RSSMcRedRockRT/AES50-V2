module tb_header;
    timeunit 1ns; timeprecision 1ps;
    logic clk = 0, rst = 1, valid = 0;
    logic [1:0] dibit = 0;
    always #10 clk = ~clk;
    wire [1:0] accepted, rejected, complete;
    wire [175:0] header [0:1];
    wire [7:0] errors [0:1];
    wire [288:0] pcm [0:1];
    logic [288:0] previous [0:1], expected_pcm [0:1];
    logic [7:0] expected_errors [0:1];
    logic [1:0] expected_accept;
    logic [1442*8-1:0] frame;
    logic [175:0] expected_header;
    string label;
    integer fd, report, length, total;
    logic [7:0] crc_ref [0:65535];

    for (genvar i = 0; i < 2; i++) begin : modes
        aes50_frame_rx #(.FILTER_DESTINATION(i == 1), .FILTER_SOURCE(i == 1),
            .FILTER_USER(i == 1), .DESTINATION(48'h123456789abc),
            .SOURCE(48'hfedcba987654), .USER_BYTE(8'h98)) dut (
            .clk, .rst, .valid, .error(1'b0), .dibit, .accepted(accepted[i]),
            .rejected(rejected[i]), .block_data(pcm[i]), .parity_rows(),
            .header_complete(complete[i]), .header_bytes(header[i]), .header_errors(errors[i]));
    end

    initial begin
        $readmemh("build/sim/crc8.hex", crc_ref);
        for (int n = 0; n < 65536; n++)
            if (aes50_frame_pkg::crc8_byte(n[15:8], n[7:0]) !== crc_ref[n])
                $fatal(1, "CRC state=%h input=%h", n[15:8], n[7:0]);
        $display("PASS CRC-8: 65536 state/byte transitions");
        fd = $fopen("build/sim/header.txt", "r");
        if (!fd) $fatal(1, "missing header vectors");
        report = $fopen("build/sim/header-results.csv", "w");
        if (!report) $fatal(1, "cannot write comparison report");
        $fdisplay(report, "case,strict,complete,python_errors_hex,rtl_errors_hex,python_accept,rtl_accept");
        $dumpfile("build/sim/header.vcd");
        $dumpvars(0, valid, accepted, rejected, complete, modes[0].dut.header_crc, modes[0].dut.header_bytes,
                  modes[0].dut.header_errors, modes[1].dut.header_errors, modes[0].dut.block_data);
        total = 0;
        repeat (2) @(negedge clk);
        rst = 0;
        while ($fscanf(fd, "%s %d %h %h %b %h %h %b %h", label, length, frame,
                expected_errors[0], expected_accept[0], expected_pcm[0],
                expected_errors[1], expected_accept[1], expected_pcm[1]) == 9) begin
            for (int i = 0; i < 2; i++) previous[i] = pcm[i];
            for (int b = 0; b < 22; b++) expected_header[175-8*b-:8] = frame[64+8*b+:8];
            valid = 1;
            for (int j = 0; j < length*4; j++) begin
                dibit = frame[2*j+:2];
                @(negedge clk);
                if ({accepted, rejected} !== 0) $fatal(1, "%s early event", label);
            end
            valid = 0;
            @(negedge clk);
            if (label.substr(0, 3) == "crc_" && modes[0].dut.header_crc !== expected_header[7:0])
                $fatal(1, "%s fixed CRC-8 mismatch", label);
            for (int i = 0; i < 2; i++) begin
                $fdisplay(report, "%s,%0d,%b,%02h,%02h,%b,%b", label, i, complete[i],
                          expected_errors[i], errors[i], expected_accept[i], accepted[i]);
                if (complete[i] !== (length >= 30) || (complete[i] && header[i] !== expected_header))
                    $fatal(1, "%s header capture mode=%d", label, i);
                if (errors[i] !== expected_errors[i] || accepted[i] !== expected_accept[i] ||
                    rejected[i] !== !expected_accept[i])
                    $fatal(1, "%s mode=%d errors=%h expected=%h accept=%b expected=%b", label,
                           i, errors[i], expected_errors[i], accepted[i], expected_accept[i]);
                if (pcm[i] !== (expected_accept[i] ? expected_pcm[i] : previous[i]))
                    $fatal(1, "%s PCM/ASSM mode=%d", label, i);
            end
            total++;
        end
        $fclose(report);
        if (total != 232 || !$feof(fd)) $fatal(1, "incomplete vectors: %d", total);
        $display("PASS header: %0d frames x default/strict", total);
        $finish;
    end
endmodule
