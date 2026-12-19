module tb_lan8720_mdio;
    timeunit 1ns;
    timeprecision 1ps;
    logic clk = 0, reset = 1;
    always #10 clk = !clk;
    wire mdc, found, link_up;
    tri1 mdio;
    wire [4:0] phy_address;
    wire [15:0] phy_id;
    logic phy_driving = 0, phy_bit = 1;
    logic present = 1, cable = 1, full_duplex = 1;
    logic [15:0] bmcr = 0;
    logic [15:0] anar = 16'h01e1;
    logic [15:0] phy_reply, write_data;
    logic [13:0] header;
    integer bit_index = -1;
    integer writes = 0;
    assign mdio = phy_driving ? phy_bit : 1'bz;
    lan8720_mdio #(.POLL_TICKS(50)) dut (
        .clk, .reset, .mdc, .mdio, .found, .link_up, .phy_address, .phy_id
    );

    // A Clause 22 PHY at address 1. Reads become valid 300 ns after MDC rises.
    always @(posedge mdc) begin
        bit_index = bit_index == 63 ? 0 : bit_index + 1;
        if (bit_index < 32 && mdio !== 1'b1) $fatal(1, "missing preamble");
        if (bit_index == 32) header = 0;
        if (bit_index >= 32 && bit_index <= 45) header = {header[12:0], mdio};
        if (bit_index == 45) begin
            phy_reply = 16'hffff;
            case (header[4:0])
                2: phy_reply = 16'h0007;
                3: phy_reply = 16'hc0f1;
                0: phy_reply = bmcr;
                1: phy_reply = cable ? 16'h0024 : 16'h0000;
                4: phy_reply = anar;
                31: phy_reply = full_duplex ? 16'h0018 : 16'h0008;
            endcase
        end
        if (header[13:10] == 4'b0110 && header[9:5] == 1 && present) begin
            // Launch TA zero after the first turnaround edge, then D15..D0.
            if (bit_index == 46) begin
                phy_driving <= #300 1;
                phy_bit <= #300 0;
            end
            if (bit_index >= 47 && bit_index < 63) begin
                phy_driving <= #300 1;
                phy_bit <= #300 phy_reply[62-bit_index];
            end
        end
        if (header[13:10] == 4'b0101 && header[9:5] == 1 && present && bit_index >= 48) begin
            write_data = {write_data[14:0], mdio};
            if (bit_index == 63) begin
                case (header[4:0])
                    4: begin
                        if (write_data != 16'h0101) $fatal(1, "unexpected ANAR");
                        anar = write_data;
                    end
                    0: begin
                        if (write_data != 16'h1300 || anar != 16'h0101) $fatal(1, "unexpected BMCR");
                        bmcr = write_data & 16'hfdff; // Restart bit self clears.
                    end
                    default: $fatal(1, "unexpected PHY register");
                endcase
                writes++;
            end
        end
    end
    always @(negedge mdc) begin
        if (bit_index == 63) phy_driving <= 0;
    end

    initial begin
        repeat (4) @(negedge clk);
        reset = 0;
        wait(link_up);
        if (!found || phy_address != 1 || phy_id != 16'hc0f1 || writes != 2)
            $fatal(1, "PHY discovery/configuration mismatch");
        full_duplex = 0;
        wait(!link_up);
        full_duplex = 1;
        wait(link_up);
        cable = 0;
        wait(!link_up);
        cable = 1;
        wait(link_up);
        bmcr = 0;
        wait(!found);
        wait(link_up);
        if (writes != 4) $fatal(1, "lost PHY configuration was not restored");
        present = 0;
        wait(!found);
        if (link_up) $fatal(1, "missing PHY left link enabled");
        present = 1;
        wait(link_up);
        $display("PASS MDIO scan, 300 ns reads, 100/full advertisement and negotiated duplex, link loss, reconfiguration, rediscovery");
        $finish;
    end
    initial begin
        #20000000;
        $fatal(1, "MDIO timeout");
    end
endmodule
