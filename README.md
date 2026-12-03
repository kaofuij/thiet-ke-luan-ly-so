# Hệ thống Bãi đỗ xe Ô tô thông minh (AMD Kria KV260)

Đồ án môn **Thiết kế Lý luận số**: Kết hợp **Mạch số Verilog thuần túy (PL)** với **Camera AI + Dashboard trên Ubuntu (PS)**.

## 1. Cấu trúc thư mục
* `rtl/`: Mã nguồn Verilog cho các khối mạch số (`debounce`, `parking_fsm`, `slot_counter`, `pwm_servo`, `driver_74hc595`, `parking_top`).
* `sim/`: Testbench `tb_parking_top.v` dùng để mô phỏng Waveform trên Vivado ở nhà.
* `constraints/`: File `kv260_pmod_j2.xdc` gán 8 chân **Pmod J2** (`LVCMOS33`).
* `software/`: Code Python OpenCV nhận diện ô đỗ trống + Dashboard giao tiếp `PYNQ Overlay`.

## 2. Sơ đồ phân bổ 8 chân Pmod J2 (KV260)
| Chân Pmod J2 | Package Pin | Tên cổng Verilog | Chức năng |
| :--- | :---: | :--- | :--- |
| Pin 1 (`IO0`) | `H12` | `ir_in_raw` | Cảm biến IR cổng VÀO *(qua chuyển mức 5V→3.3V)* |
| Pin 3 (`IO1`) | `E10` | `ir_out_raw` | Cảm biến IR cổng RA *(qua chuyển mức 5V→3.3V)* |
| Pin 5 (`IO2`) | `D10` | `btn_manual_raw` | Nút nhấn mở cổng thủ công / test *(3.3V)* |
| Pin 7 (`IO3`) | `C11` | `servo_pwm` | Xung PWM 50 Hz điều khiển Servo SG90 |
| Pin 2 (`IO4`) | `B10` | `buzzer_out` | Còi Buzzer báo đầy (`FULL`) |
| Pin 4 (`IO5`) | `C10` | `sr_data` | Chân `DS` (14) của 74HC595 |
| Pin 6 (`IO6`) | `A11` | `sr_clk` | Chân `SHCP` (11) của 74HC595 |
| Pin 8 (`IO7`) | `B11` | `sr_latch` | Chân `STCP` (12) của 74HC595 |

## 3. Hướng dẫn nhanh trên PC Windows (Ở nhà)
1. **Mô phỏng RTL:** Mở **Vivado**, tạo project chọn board **Kria KV260 Vision AI Starter Kit**, thêm các file trong `rtl/` và `sim/tb_parking_top.v` rồi chạy **Run Behavioral Simulation**.
2. **Tạo Bitstream:**
   * Tạo **Block Design**, thêm **Zynq UltraScale+ MPSoC** → chạy *Run Block Automation* → bật `pl_clk0` (`100 MHz`).
   * Kéo `parking_top` vào Block Design (*Add Module*), nối `clk` vào `pl_clk0`, nối `mode_ai`, `ai_car_valid`, `ai_slot_map` và các chân `*_dbg` vào **AXI GPIO** (`axi_gpio_0` dual-channel: Channel 1 Output 6-bit, Channel 2 Input 8-bit).
   * Thêm `constraints/kv260_pmod_j2.xdc` và bấm **Generate Bitstream** → lấy file `.bit` và `.hwh`.
3. **Test thử Camera trên PC:**
   ```bash
   pip install -r software/requirements.txt
   python software/parking_ai_demo.py
   ```

## 4. Chạy trên KV260 (Ubuntu tại Lab)
Copy `parking.bit`, `parking.hwh` và thư mục `software/` lên KV260, sau đó chạy:
```bash
sudo python3 software/parking_ai_demo.py --bitstream parking.bit
```
