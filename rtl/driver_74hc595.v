`timescale 1ns / 1ps

// Drives two cascaded 74HC595 shift registers (16 outputs total):
// - Byte 1 (second 74HC595): 7-segment display (segments a..g + dp)
// - Byte 0 (first 74HC595):  4 green LEDs (bits 3:0) + 4 red LEDs (bits 7:4)
module driver_74hc595 #(
    parameter integer CLK_FREQ     = 100_000_000,
    parameter integer SHIFT_HZ     = 1_000_000,
    parameter         COMMON_ANODE = 1'b0
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire [2:0] free_slots,
    input  wire [3:0] slot_occupied_map, // 1 = occupied (red), 0 = free (green)
    output reg        sr_data,
    output reg        sr_clk,
    output reg        sr_latch
);
    localparam integer HALF_DIV = CLK_FREQ / (SHIFT_HZ * 2);

    // 7-segment encoding: {dp, g, f, e, d, c, b, a}
    reg [7:0] seg_pattern;
    always @(*) begin
        case (free_slots)
            3'd0:    seg_pattern = 8'b0011_1111; // 0
            3'd1:    seg_pattern = 8'b0000_0110; // 1
            3'd2:    seg_pattern = 8'b0101_1011; // 2
            3'd3:    seg_pattern = 8'b0100_1111; // 3
            3'd4:    seg_pattern = 8'b0110_0110; // 4
            default: seg_pattern = 8'b0111_1001; // E
        endcase
        if (COMMON_ANODE) begin
            seg_pattern = ~seg_pattern;
        end
    end

    wire [3:0] green_leds = ~slot_occupied_map;
    wire [3:0] red_leds   = slot_occupied_map;
    wire [15:0] frame     = {seg_pattern, red_leds, green_leds};

    reg [15:0] shift_reg;
    reg [15:0] div_cnt;
    reg [4:0]  bit_idx;
    reg [1:0]  phase; // 0: setup data, 1: rising clk, 2: latch

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div_cnt   <= 16'd0;
            bit_idx   <= 5'd0;
            phase     <= 2'd0;
            shift_reg <= 16'd0;
            sr_data   <= 1'b0;
            sr_clk    <= 1'b0;
            sr_latch  <= 1'b0;
        end else begin
            if (div_cnt < HALF_DIV - 1) begin
                div_cnt <= div_cnt + 1'b1;
            end else begin
                div_cnt <= 16'd0;
                case (phase)
                    2'd0: begin
                        sr_latch <= 1'b0;
                        sr_clk   <= 1'b0;
                        if (bit_idx == 5'd0) begin
                            shift_reg <= frame;
                            sr_data   <= frame[15];
                        end else begin
                            sr_data   <= shift_reg[15];
                        end
                        phase <= 2'd1;
                    end
                    2'd1: begin
                        sr_clk <= 1'b1;
                        if (bit_idx == 5'd15) begin
                            bit_idx <= 5'd0;
                            phase   <= 2'd2;
                        end else begin
                            shift_reg <= {shift_reg[14:0], 1'b0};
                            bit_idx   <= bit_idx + 1'b1;
                            phase     <= 2'd0;
                        end
                    end
                    2'd2: begin
                        sr_clk   <= 1'b0;
                        sr_latch <= 1'b1;
                        phase    <= 2'd0;
                    end
                    default: phase <= 2'd0;
                endcase
            end
        end
    end
endmodule
