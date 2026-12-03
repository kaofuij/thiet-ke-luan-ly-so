`timescale 1ns / 1ps

// Generates a 50 Hz (20 ms) PWM signal for SG90 barrier servo.
module pwm_servo #(
    parameter integer CLK_FREQ    = 100_000_000,
    parameter integer PULSE_CLOSE = 100_000, // 1.0 ms (0 deg)
    parameter integer PULSE_OPEN  = 150_000  // 1.5 ms (90 deg lift)
)(
    input  wire clk,
    input  wire rst_n,
    input  wire open_cmd,
    output reg  pwm_out
);
    localparam integer PERIOD_CYCLES = CLK_FREQ / 50; // 2,000,000 cycles = 20 ms

    reg [20:0] cnt;
    wire [20:0] pulse_width = open_cmd ? PULSE_OPEN[20:0] : PULSE_CLOSE[20:0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt     <= 21'd0;
            pwm_out <= 1'b0;
        end else begin
            if (cnt >= PERIOD_CYCLES - 1) begin
                cnt <= 21'd0;
            end else begin
                cnt <= cnt + 1'b1;
            end
            pwm_out <= (cnt < pulse_width);
        end
    end
endmodule
