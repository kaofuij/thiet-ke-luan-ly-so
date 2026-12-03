# AMD Kria KV260 Carrier Card - Pmod J2 Constraints (3.3V LVCMOS)
# Note: Clock (clk) and PS signals come from Zynq UltraScale+ MPSoC IP (pl_clk0 & AXI GPIO)
# inside Vivado Block Design, so only external Pmod J2 pins are constrained here.

# J2 Pin 1 (HDA11) - IO0: Entry IR Sensor (via 5V->3.3V level shifter)
set_property PACKAGE_PIN H12 [get_ports {ir_in_raw}]
set_property IOSTANDARD LVCMOS33 [get_ports {ir_in_raw}]

# J2 Pin 3 (HDA12) - IO1: Exit IR Sensor (via 5V->3.3V level shifter)
set_property PACKAGE_PIN E10 [get_ports {ir_out_raw}]
set_property IOSTANDARD LVCMOS33 [get_ports {ir_out_raw}]

# J2 Pin 5 (HDA13) - IO2: Manual Open / Test Pushbutton (3.3V)
set_property PACKAGE_PIN D10 [get_ports {btn_manual_raw}]
set_property IOSTANDARD LVCMOS33 [get_ports {btn_manual_raw}]

# J2 Pin 7 (HDA14) - IO3: Servo SG90 PWM Output (50 Hz)
set_property PACKAGE_PIN C11 [get_ports {servo_pwm}]
set_property IOSTANDARD LVCMOS33 [get_ports {servo_pwm}]

# J2 Pin 2 (HDA15) - IO4: Active Buzzer Output
set_property PACKAGE_PIN B10 [get_ports {buzzer_out}]
set_property IOSTANDARD LVCMOS33 [get_ports {buzzer_out}]

# J2 Pin 4 (HDA16) - IO5: 74HC595 Serial Data (DS / Pin 14)
set_property PACKAGE_PIN C10 [get_ports {sr_data}]
set_property IOSTANDARD LVCMOS33 [get_ports {sr_data}]

# J2 Pin 6 (HDA17) - IO6: 74HC595 Shift Clock (SHCP / Pin 11)
set_property PACKAGE_PIN A11 [get_ports {sr_clk}]
set_property IOSTANDARD LVCMOS33 [get_ports {sr_clk}]

# J2 Pin 8 (HDA18) - IO7: 74HC595 Latch Clock (STCP / Pin 12)
set_property PACKAGE_PIN B11 [get_ports {sr_latch}]
set_property IOSTANDARD LVCMOS33 [get_ports {sr_latch}]
