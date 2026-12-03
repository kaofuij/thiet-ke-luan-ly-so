`timescale 1ns / 1ps

// Testbench for parking_top using scaled clock/debounce parameters for fast simulation.
module tb_parking_top;
    reg        clk;
    reg        rst_n;
    reg        ir_in_raw;
    reg        ir_out_raw;
    reg        btn_manual_raw;
    reg        mode_ai;
    reg        ai_car_valid;
    reg  [3:0] ai_slot_map;

    wire       servo_pwm;
    wire       buzzer_out;
    wire       sr_data;
    wire       sr_clk;
    wire       sr_latch;
    wire [2:0] free_slots_dbg;
    wire       full_flag_dbg;
    wire       barrier_dbg;
    wire [2:0] fsm_state_dbg;

    // Scale CLK_FREQ=100_000 and DEBOUNCE_MS=1 => 100 cycles debounce for fast sim
    parking_top #(
        .CLK_FREQ(100_000),
        .DEBOUNCE_MS(1),
        .IR_ACTIVE_LOW(1'b1)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .ir_in_raw(ir_in_raw),
        .ir_out_raw(ir_out_raw),
        .btn_manual_raw(btn_manual_raw),
        .servo_pwm(servo_pwm),
        .buzzer_out(buzzer_out),
        .sr_data(sr_data),
        .sr_clk(sr_clk),
        .sr_latch(sr_latch),
        .mode_ai(mode_ai),
        .ai_car_valid(ai_car_valid),
        .ai_slot_map(ai_slot_map),
        .free_slots_dbg(free_slots_dbg),
        .full_flag_dbg(full_flag_dbg),
        .barrier_dbg(barrier_dbg),
        .fsm_state_dbg(fsm_state_dbg)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    task automatic car_enter_rtl;
        begin
            ir_in_raw = 1'b0; // Active-low IR detects car
            #2000;
            ir_in_raw = 1'b1; // Car passes barrier
            #2000;
        end
    endtask

    task automatic car_exit_rtl;
        begin
            ir_out_raw = 1'b0;
            #2000;
            ir_out_raw = 1'b1;
            #2000;
        end
    endtask

    initial begin
        rst_n          = 1'b0;
        ir_in_raw      = 1'b1;
        ir_out_raw     = 1'b1;
        btn_manual_raw = 1'b0;
        mode_ai        = 1'b0;
        ai_car_valid   = 1'b0;
        ai_slot_map    = 4'b0000;

        #100;
        rst_n = 1'b1;
        #500;

        // 1. Mode 0 (Pure RTL): 4 cars enter until FULL
        repeat (4) car_enter_rtl();
        if (!full_flag_dbg || free_slots_dbg !== 3'd0) begin
            $display("[FAIL] Expected FULL after 4 cars, got free=%0d full=%b", free_slots_dbg, full_flag_dbg);
        end else begin
            $display("[PASS] Mode 0: 4 cars entered, lot is FULL.");
        end

        // 2. 5th car tries to enter -> buzzer alarm should trigger, barrier stays closed
        ir_in_raw = 1'b0;
        #1500;
        if (!buzzer_out || barrier_dbg) begin
            $display("[FAIL] Expected buzzer_out=1 and barrier_dbg=0 when FULL");
        end else begin
            $display("[PASS] Mode 0: Buzzer alarm active and barrier locked when FULL.");
        end
        ir_in_raw = 1'b1;
        #1500;

        // 3. 1 car exits -> free_slots should become 1
        car_exit_rtl();
        if (free_slots_dbg !== 3'd1) begin
            $display("[FAIL] Expected 1 free slot after exit, got %0d", free_slots_dbg);
        end else begin
            $display("[PASS] Mode 0: 1 car exited, free_slots=1.");
        end

        // 4. Mode 1 (AI Co-design): Camera detects 2 occupied slots, car waits for AI valid
        mode_ai     = 1'b1;
        ai_slot_map = 4'b0101;
        #200;
        if (free_slots_dbg !== 3'd2) begin
            $display("[FAIL] Expected 2 free slots in AI mode, got %0d", free_slots_dbg);
        end

        ir_in_raw = 1'b0;
        #1500;
        if (barrier_dbg) begin
            $display("[FAIL] Barrier should wait for ai_car_valid in AI mode");
        end

        ai_car_valid = 1'b1;
        #500;
        if (!barrier_dbg) begin
            $display("[FAIL] Barrier should open once ai_car_valid=1");
        end else begin
            $display("[PASS] Mode 1: AI authorized entry, barrier opened.");
        end
        ir_in_raw    = 1'b1;
        ai_car_valid = 1'b0;
        #2000;

        $display("Simulation finished.");
        $finish;
    end
endmodule
