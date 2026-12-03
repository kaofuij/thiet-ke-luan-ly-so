`timescale 1ns / 1ps

// Synchronizes and debounces asynchronous button/sensor inputs.
module debounce #(
    parameter integer CLK_FREQ    = 100_000_000,
    parameter integer DEBOUNCE_MS = 10,
    parameter         INIT_VAL    = 1'b0
)(
    input  wire clk,
    input  wire rst_n,
    input  wire noisy_in,
    output reg  clean_out
);
    localparam integer MAX_COUNT = (CLK_FREQ / 1000) * DEBOUNCE_MS;
    localparam integer CNT_WIDTH = $clog2(MAX_COUNT + 1);

    reg sync_0, sync_1;
    reg [CNT_WIDTH-1:0] count;

    // 2-stage flip-flop synchronizer to prevent metastability
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_0 <= INIT_VAL;
            sync_1 <= INIT_VAL;
        end else begin
            sync_0 <= noisy_in;
            sync_1 <= sync_0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count     <= {CNT_WIDTH{1'b0}};
            clean_out <= INIT_VAL;
        end else if (sync_1 != clean_out) begin
            if (count == MAX_COUNT - 1) begin
                clean_out <= sync_1;
                count     <= {CNT_WIDTH{1'b0}};
            end else begin
                count <= count + 1'b1;
            end
        end else begin
            count <= {CNT_WIDTH{1'b0}};
        end
    end
endmodule
