`timescale 1ns / 1ps

// Top-level RTL module for Smart Car Parking System on AMD Kria KV260.
// Connects to Pmod J2 (8 GPIO pins) and PS AXI GPIO registers.
module parking_top #(
    parameter integer CLK_FREQ      = 100_000_000,
    parameter integer DEBOUNCE_MS   = 10,
    parameter         IR_ACTIVE_LOW = 1'b1
)(
    input  wire       clk,            // From Zynq PS pl_clk0 (100 MHz)
    input  wire       rst_n,          // Active-low reset

    // Pmod J2 Hardware I/O
    input  wire       ir_in_raw,      // J2 IO0
    input  wire       ir_out_raw,     // J2 IO1
    input  wire       btn_manual_raw, // J2 IO2
    output wire       servo_pwm,      // J2 IO3
    output wire       buzzer_out,     // J2 IO4
    output wire       sr_data,        // J2 IO5 (74HC595 DS)
    output wire       sr_clk,         // J2 IO6 (74HC595 SHCP)
    output wire       sr_latch,       // J2 IO7 (74HC595 STCP)

    // PS / AI Interface (via AXI GPIO)
    input  wire       mode_ai,        // 0: Pure RTL, 1: AI Co-design
    input  wire       ai_car_valid,   // 1: AI authorizes car entry
    input  wire [3:0] ai_slot_map,    // 4-bit slot occupancy from Camera AI
    output wire [2:0] free_slots_dbg, // Readback to PS Dashboard
    output wire       full_flag_dbg,  // Readback to PS Dashboard
    output wire       barrier_dbg,    // Readback to PS Dashboard
    output wire [2:0] fsm_state_dbg   // Readback to PS Dashboard
);
    wire ir_in_clean, ir_out_clean, btn_clean;
    wire ir_in_active  = IR_ACTIVE_LOW ? ~ir_in_clean  : ir_in_clean;
    wire ir_out_active = IR_ACTIVE_LOW ? ~ir_out_clean : ir_out_clean;

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(DEBOUNCE_MS),
        .INIT_VAL(IR_ACTIVE_LOW)
    ) u_db_ir_in (
        .clk(clk), .rst_n(rst_n), .noisy_in(ir_in_raw), .clean_out(ir_in_clean)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(DEBOUNCE_MS),
        .INIT_VAL(IR_ACTIVE_LOW)
    ) u_db_ir_out (
        .clk(clk), .rst_n(rst_n), .noisy_in(ir_out_raw), .clean_out(ir_out_clean)
    );

    debounce #(
        .CLK_FREQ(CLK_FREQ),
        .DEBOUNCE_MS(DEBOUNCE_MS)
    ) u_db_btn (
        .clk(clk), .rst_n(rst_n), .noisy_in(btn_manual_raw), .clean_out(btn_clean)
    );

    wire car_enter_pulse, car_exit_pulse;
    wire [2:0] occupied_cnt, free_slots_cnt;
    wire full_flag_cnt;

    slot_counter #(.MAX_SLOTS(4)) u_counter (
        .clk(clk),
        .rst_n(rst_n),
        .car_enter(car_enter_pulse),
        .car_exit(car_exit_pulse),
        .occupied_cnt(occupied_cnt),
        .free_slots(free_slots_cnt),
        .full_flag(full_flag_cnt)
    );

    // In AI mode, slot occupancy map comes from Camera AI; in Pure RTL mode, synthesize bar graph from occupied_cnt
    wire [2:0] ai_occupied_sum = ai_slot_map[0] + ai_slot_map[1] + ai_slot_map[2] + ai_slot_map[3];
    wire [2:0] active_free_slots = mode_ai ? (3'd4 - ai_occupied_sum) : free_slots_cnt;
    wire       active_full_flag  = mode_ai ? (ai_occupied_sum >= 3'd4) : full_flag_cnt;

    reg [3:0] rtl_slot_map;
    always @(*) begin
        case (occupied_cnt)
            3'd0:    rtl_slot_map = 4'b0000;
            3'd1:    rtl_slot_map = 4'b0001;
            3'd2:    rtl_slot_map = 4'b0011;
            3'd3:    rtl_slot_map = 4'b0111;
            default: rtl_slot_map = 4'b1111;
        endcase
    end
    wire [3:0] display_slot_map = mode_ai ? ai_slot_map : rtl_slot_map;

    wire barrier_open;
    parking_fsm u_fsm (
        .clk(clk),
        .rst_n(rst_n),
        .ir_in_active(ir_in_active),
        .ir_out_active(ir_out_active),
        .btn_manual(btn_clean),
        .mode_ai(mode_ai),
        .ai_car_valid(ai_car_valid),
        .full_flag(active_full_flag),
        .barrier_open(barrier_open),
        .car_enter_pulse(car_enter_pulse),
        .car_exit_pulse(car_exit_pulse),
        .buzzer_alarm(buzzer_out),
        .state_dbg(fsm_state_dbg)
    );

    pwm_servo #(.CLK_FREQ(CLK_FREQ)) u_servo (
        .clk(clk),
        .rst_n(rst_n),
        .open_cmd(barrier_open),
        .pwm_out(servo_pwm)
    );

    driver_74hc595 #(.CLK_FREQ(CLK_FREQ)) u_disp (
        .clk(clk),
        .rst_n(rst_n),
        .free_slots(active_free_slots),
        .slot_occupied_map(display_slot_map),
        .sr_data(sr_data),
        .sr_clk(sr_clk),
        .sr_latch(sr_latch)
    );

    assign free_slots_dbg = active_free_slots;
    assign full_flag_dbg  = active_full_flag;
    assign barrier_dbg    = barrier_open;
endmodule
