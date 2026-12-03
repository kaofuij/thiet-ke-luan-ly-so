`timescale 1ns / 1ps

// Finite State Machine for Smart Parking Gate Control.
// Supports Mode 0 (Pure Hardware RTL) and Mode 1 (AI Co-design via AXI).
module parking_fsm (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       ir_in_active,   // 1 when car detected at entry
    input  wire       ir_out_active,  // 1 when car detected at exit
    input  wire       btn_manual,     // 1 when manual open pressed
    input  wire       mode_ai,        // 0: Pure RTL mode, 1: AI mode
    input  wire       ai_car_valid,   // From PS/AI: 1 if car/plate authorized
    input  wire       full_flag,      // 1 when parking lot is full
    output reg        barrier_open,
    output reg        car_enter_pulse,
    output reg        car_exit_pulse,
    output reg        buzzer_alarm,
    output reg  [2:0] state_dbg
);
    localparam [2:0]
        S_IDLE       = 3'd0,
        S_WAIT_AI    = 3'd1,
        S_OPEN_IN    = 3'd2,
        S_PASS_IN    = 3'd3,
        S_OPEN_OUT   = 3'd4,
        S_PASS_OUT   = 3'd5,
        S_FULL_ALARM = 3'd6;

    reg [2:0] state, next_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (btn_manual) begin
                    next_state = S_OPEN_IN;
                end else if (ir_in_active) begin
                    if (full_flag) begin
                        next_state = S_FULL_ALARM;
                    end else if (mode_ai) begin
                        next_state = S_WAIT_AI;
                    end else begin
                        next_state = S_OPEN_IN;
                    end
                end else if (ir_out_active) begin
                    next_state = S_OPEN_OUT;
                end
            end

            S_WAIT_AI: begin
                if (!ir_in_active) begin
                    next_state = S_IDLE;
                end else if (ai_car_valid || btn_manual) begin
                    next_state = S_OPEN_IN;
                end
            end

            S_OPEN_IN: begin
                // Wait until car moves past the entry sensor or manual released
                if (!ir_in_active && !btn_manual) begin
                    next_state = S_PASS_IN;
                end
            end

            S_PASS_IN: begin
                next_state = S_IDLE;
            end

            S_OPEN_OUT: begin
                if (!ir_out_active) begin
                    next_state = S_PASS_OUT;
                end
            end

            S_PASS_OUT: begin
                next_state = S_IDLE;
            end

            S_FULL_ALARM: begin
                if (!ir_in_active) begin
                    next_state = S_IDLE;
                end
            end

            default: next_state = S_IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            barrier_open    <= 1'b0;
            car_enter_pulse <= 1'b0;
            car_exit_pulse  <= 1'b0;
            buzzer_alarm    <= 1'b0;
            state_dbg       <= S_IDLE;
        end else begin
            state_dbg       <= state;
            car_enter_pulse <= (state == S_PASS_IN);
            car_exit_pulse  <= (state == S_PASS_OUT);
            barrier_open    <= (state == S_OPEN_IN) || (state == S_OPEN_OUT);
            buzzer_alarm    <= (state == S_FULL_ALARM);
        end
    end
endmodule
