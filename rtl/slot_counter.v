`timescale 1ns / 1ps

// Tracks occupied and free parking slots with full/empty protection.
module slot_counter #(
    parameter integer MAX_SLOTS = 4
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       car_enter,
    input  wire       car_exit,
    output reg  [2:0] occupied_cnt,
    output wire [2:0] free_slots,
    output wire       full_flag
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            occupied_cnt <= 3'd0;
        end else begin
            if (car_enter && !car_exit && (occupied_cnt < MAX_SLOTS)) begin
                occupied_cnt <= occupied_cnt + 1'b1;
            end else if (car_exit && !car_enter && (occupied_cnt > 3'd0)) begin
                occupied_cnt <= occupied_cnt - 1'b1;
            end
        end
    end

    assign free_slots = MAX_SLOTS[2:0] - occupied_cnt;
    assign full_flag  = (occupied_cnt >= MAX_SLOTS[2:0]);
endmodule
