module vcu108_led_smoke (
    input  wire sysclk_p,
    input  wire sysclk_n,
    output wire user_led
);
    timeunit 1ns;
    timeprecision 1ps;

    wire sysclk;
    logic [27:0] counter = 28'd0;

    IBUFDS sysclk_buffer (
        .I(sysclk_p),
        .IB(sysclk_n),
        .O(sysclk)
    );

    always_ff @(posedge sysclk) begin
        counter <= counter + 1'b1;
    end

    assign user_led = counter[27];
endmodule
