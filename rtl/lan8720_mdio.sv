module lan8720_mdio #(
    parameter integer MDC_HALF_TICKS = 50,
    parameter integer POLL_TICKS = 500000
) (
    input  logic clk, reset,
    output logic mdc = 0,
    inout  wire mdio,
    output logic found = 0, link_up = 0,
    output logic [4:0] phy_address = 0,
    output logic [15:0] phy_id = 0
);
    timeunit 1ns;
    timeprecision 1ps;

    // Clause 22, 500 kHz MDC at the 50 MHz RMII reference.
    // Sample before MDC rises. The PHY launches the next bit after that edge.
    localparam integer DW = $clog2(MDC_HALF_TICKS + 1);
    localparam integer PW = $clog2(POLL_TICKS + 1);
    localparam logic [8:0] ID1 = 9'b000000001;
    localparam logic [8:0] ID2 = 9'b000000010;
    localparam logic [8:0] ADVERTISE = 9'b000000100;
    localparam logic [8:0] CHECK_ADVERTISEMENT = 9'b000001000;
    localparam logic [8:0] CONFIGURE = 9'b000010000;
    localparam logic [8:0] CHECK_CONFIG = 9'b000100000;
    localparam logic [8:0] STATUS_CLEAR = 9'b001000000;
    localparam logic [8:0] STATUS_READ = 9'b010000000;
    localparam logic [8:0] CHECK_MODE = 9'b100000000;
    (* FSM_ENCODING = "none" *) logic [8:0] command = ID1;
    logic [DW-1:0] divider = 0;
    logic [PW-1:0] pause_ticks = 0;
    logic [6:0] bit_number = 0;
    logic active = 0, turnaround_ok = 0;
    wire [15:0] write_data = command == ADVERTISE ? 16'h0101 : 16'h1300;
    logic mdio_out_bit;
    logic [15:0] read_data = 0;
    logic [4:0] register_address;
    wire reading = command != CONFIGURE && command != ADVERTISE;
    wire drive_bit = active && (!reading || bit_number < 46);
    assign mdio = drive_bit ? mdio_out_bit : 1'bz;

    always_comb begin
        case (bit_number)
            0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
            16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31:
                mdio_out_bit = 1'b1;
            32: mdio_out_bit = 1'b0;
            33: mdio_out_bit = 1'b1;
            34: mdio_out_bit = reading;
            35: mdio_out_bit = !reading;
            36, 37, 38, 39, 40:
                mdio_out_bit = phy_address[40-bit_number];
            41, 42, 43, 44, 45:
                mdio_out_bit = register_address[45-bit_number];
            46: mdio_out_bit = 1'b1;
            47: mdio_out_bit = !reading;
            default: mdio_out_bit = write_data[63-bit_number];
        endcase
    end

    always_comb begin
        case (command)
            ID1: register_address = 5'd2;
            ID2: register_address = 5'd3;
            ADVERTISE, CHECK_ADVERTISEMENT: register_address = 5'd4;
            CHECK_MODE: register_address = 5'd31;
            CONFIGURE, CHECK_CONFIG: register_address = 5'd0;
            default: register_address = 5'd1;
        endcase
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            mdc <= 0;
            divider <= 0;
            pause_ticks <= PW'(POLL_TICKS);
            bit_number <= 0;
            active <= 0;
            read_data <= 0;
            turnaround_ok <= 0;
            command <= ID1;
            found <= 0;
            link_up <= 0;
            phy_address <= 0;
            phy_id <= 0;
        end else if (!active) begin
            mdc <= 0;
            divider <= 0;
            if (pause_ticks != 0) begin
                pause_ticks <= pause_ticks - 1'b1;
            end else begin
                read_data <= 0;
                turnaround_ok <= 0;
                bit_number <= 0;
                active <= 1;
            end
        end else if (divider != DW'(MDC_HALF_TICKS - 1)) begin
            divider <= divider + 1'b1;
            if (!mdc && divider == DW'(MDC_HALF_TICKS - 2)) begin
                if (reading && bit_number == 47) turnaround_ok <= !mdio;
                if (reading && bit_number >= 48) read_data <= {read_data[14:0], mdio};
            end
        end else begin
            divider <= 0;
            mdc <= !mdc;
            if (mdc && bit_number != 63) begin
                bit_number <= bit_number + 1'b1;
            end else if (mdc) begin
                active <= 0;
                if (reading && !turnaround_ok) begin
                    found <= 0;
                    link_up <= 0;
                    command <= ID1;
                    phy_address <= phy_address + 1'b1;
                    pause_ticks <= PW'(POLL_TICKS);
                end else begin
                    case (command)
                        ID1: begin
                            if (read_data == 16'h0007) command <= ID2;
                            else begin
                                phy_address <= phy_address + 1'b1;
                                pause_ticks <= PW'(POLL_TICKS);
                            end
                        end
                        ID2: begin
                            if (read_data[15:4] == 12'hc0f) begin
                                phy_id <= read_data;
                                command <= ADVERTISE;
                            end else begin
                                phy_address <= phy_address + 1'b1;
                                command <= ID1;
                            end
                        end
                        ADVERTISE: command <= CONFIGURE;
                        CONFIGURE: command <= CHECK_CONFIG;
                        CHECK_ADVERTISEMENT: begin
                            if ((read_data & 16'h0fff) == 16'h0101) command <= STATUS_CLEAR;
                            else begin
                                found <= 0;
                                link_up <= 0;
                                command <= ADVERTISE;
                                pause_ticks <= PW'(POLL_TICKS);
                            end
                        end
                        CHECK_CONFIG: begin
                            // BMCR duplex selection is ignored during auto-negotiation.
                            // CHECK_MODE verifies the negotiated duplex and speed.
                            if ((read_data & 16'hfe00) == 16'h1000) begin
                                found <= 1;
                                command <= CHECK_ADVERTISEMENT;
                            end else begin
                                found <= 0;
                                link_up <= 0;
                                command <= ADVERTISE;
                                pause_ticks <= PW'(POLL_TICKS);
                            end
                        end
                        STATUS_CLEAR: command <= STATUS_READ;
                        STATUS_READ: begin
                            if (read_data[5] && read_data[2]) command <= CHECK_MODE;
                            else begin
                                link_up <= 0;
                                command <= CHECK_CONFIG;
                                pause_ticks <= PW'(POLL_TICKS);
                            end
                        end
                        CHECK_MODE: begin
                            link_up <= read_data[4:2] == 3'b110;
                            command <= CHECK_CONFIG;
                            pause_ticks <= PW'(POLL_TICKS);
                        end
                        default: command <= ID1;
                    endcase
                end
            end
        end
    end
endmodule
