"""
Smart Car Parking AI & Dashboard for AMD Kria KV260 (and Local PC Testing).
- On KV260 (Ubuntu + Kria-PYNQ): loads parking.bit and communicates via AXI GPIO.
- On Windows/PC without PYNQ: runs in simulation/mock mode for camera & UI testing.

Controls:
  [m] Toggle Mode 0 (Pure RTL) / Mode 1 (AI Co-design)
  [a] Toggle AI Car Authorization (ai_car_valid)
  [c] Calibrate empty parking lot reference frame
  [q] Quit
"""

import argparse
import time
import cv2
import numpy as np

try:
    from pynq import Overlay
    HAS_PYNQ = True
except ImportError:
    HAS_PYNQ = False


# 4 Parking Slot ROIs: (x, y, w, h) normalized to 640x480 frame
SLOT_ROIS = [
    ("A1", (60,  80, 120, 140)),
    ("A2", (200, 80, 120, 140)),
    ("B1", (60, 250, 120, 140)),
    ("B2", (200, 250, 120, 140)),
]

OCCUPANCY_DIFF_THRESHOLD = 28.0


class FpgaBridge:
    """Interfaces with AXI GPIO in Vivado Block Design or mocks it locally."""

    def __init__(self, bitstream_path: str | None):
        self.mock = True
        self.gpio_out = None
        self.gpio_in = None
        self._last_written = 0

        if HAS_PYNQ and bitstream_path:
            overlay = Overlay(bitstream_path)
            # Match AXI GPIO IP names in your Vivado Block Design
            self.gpio_out = overlay.axi_gpio_0.channel1
            self.gpio_in = overlay.axi_gpio_0.channel2
            self.mock = False
            print(f"[INFO] Loaded bitstream: {bitstream_path}")
        else:
            print("[INFO] Running in PC Mock Mode (no PYNQ FPGA hardware).")

    def write_ai_signals(self, mode_ai: bool, car_valid: bool, slot_bits: int) -> None:
        """Packs {ai_slot_map[3:0], ai_car_valid, mode_ai} into 6-bit AXI GPIO output."""
        val = ((slot_bits & 0xF) << 2) | ((1 if car_valid else 0) << 1) | (1 if mode_ai else 0)
        self._last_written = val
        if not self.mock and self.gpio_out is not None:
            self.gpio_out.write(val, 0x3F)

    def read_fpga_status(self, mode_ai: bool, slot_bits: int) -> tuple[int, bool, bool, int]:
        """Returns (free_slots, full_flag, barrier_open, fsm_state)."""
        if not self.mock and self.gpio_in is not None:
            raw = self.gpio_in.read()
            free_slots = raw & 0x7
            full_flag = bool((raw >> 3) & 0x1)
            barrier_open = bool((raw >> 4) & 0x1)
            fsm_state = (raw >> 5) & 0x7
            return free_slots, full_flag, barrier_open, fsm_state

        occupied = bin(slot_bits & 0xF).count("1") if mode_ai else 0
        free_slots = max(0, 4 - occupied)
        return free_slots, (free_slots == 0), False, 0


def detect_slots(gray_frame: np.ndarray, ref_gray: np.ndarray | None) -> int:
    """Detects occupied slots by comparing against calibrated empty-lot reference."""
    if ref_gray is None:
        return 0

    diff = cv2.absdiff(gray_frame, ref_gray)
    slot_bits = 0
    for idx, (_, (x, y, w, h)) in enumerate(SLOT_ROIS):
        roi_diff = diff[y : y + h, x : x + w]
        if float(np.mean(roi_diff)) > OCCUPANCY_DIFF_THRESHOLD:
            slot_bits |= (1 << idx)
    return slot_bits


def draw_dashboard(
    frame: np.ndarray,
    slot_bits: int,
    mode_ai: bool,
    car_valid: bool,
    status: tuple[int, bool, bool, int],
    calibrated: bool,
) -> np.ndarray:
    free_slots, full_flag, barrier_open, fsm_state = status

    for idx, (name, (x, y, w, h)) in enumerate(SLOT_ROIS):
        occupied = bool((slot_bits >> idx) & 1)
        color = (0, 0, 255) if occupied else (0, 200, 0)
        label = f"{name}: {'XE' if occupied else 'TRONG'}"
        cv2.rectangle(frame, (x, y), (x + w, y + h), color, 2)
        cv2.putText(frame, label, (x + 6, y + 24), cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)

    # Side status panel
    panel = np.zeros((480, 280, 3), dtype=np.uint8)
    panel[:] = (30, 30, 35)

    lines = [
        ("SMART PARKING KV260", (0, 220, 255), 0.65),
        (f"Mode: {'AI Co-design' if mode_ai else 'Pure RTL'}", (255, 255, 255), 0.55),
        (f"Cho trong: {free_slots} / 4", (0, 255, 120) if not full_flag else (0, 0, 255), 0.7),
        (f"Trang thai: {'DAY (FULL)' if full_flag else 'CON CHO'}", (0, 0, 255) if full_flag else (0, 255, 120), 0.55),
        (f"Barie: {'MO' if barrier_open else 'DONG'}", (255, 200, 0), 0.55),
        (f"AI Auth: {'OK' if car_valid else 'WAIT'}", (0, 255, 0) if car_valid else (180, 180, 180), 0.55),
        (f"FSM State: {fsm_state}", (200, 200, 200), 0.5),
        (f"Calibrated: {'YES' if calibrated else 'NO (Press c)'}", (0, 220, 0) if calibrated else (0, 140, 255), 0.5),
    ]

    for i, (text, color, scale) in enumerate(lines):
        cv2.putText(panel, text, (16, 42 + i * 42), cv2.FONT_HERSHEY_SIMPLEX, scale, color, 2)

    cv2.putText(panel, "[m] Mode  [a] Auth", (16, 425), cv2.FONT_HERSHEY_SIMPLEX, 0.48, (160, 160, 160), 1)
    cv2.putText(panel, "[c] Calib [q] Quit", (16, 452), cv2.FONT_HERSHEY_SIMPLEX, 0.48, (160, 160, 160), 1)

    return np.hstack((frame, panel))


def main() -> None:
    parser = argparse.ArgumentParser(description="KV260 Smart Parking AI Dashboard")
    parser.add_argument("--bitstream", type=str, default=None, help="Path to parking.bit on KV260")
    parser.add_argument("--cam", type=int, default=0, help="Camera index (default: 0)")
    args = parser.parse_args()

    fpga = FpgaBridge(args.bitstream)
    cap = cv2.VideoCapture(args.cam)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 480)

    if not cap.isOpened():
        print("[ERROR] Cannot open camera. Check USB webcam or RPi Camera connection.")
        return

    mode_ai = True
    car_valid = False
    ref_gray = None

    while True:
        ret, frame = cap.read()
        if not ret:
            time.sleep(0.05)
            continue

        frame = cv2.resize(frame, (640, 480))
        gray = cv2.GaussianBlur(cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY), (9, 9), 0)

        slot_bits = detect_slots(gray, ref_gray) if mode_ai else 0
        fpga.write_ai_signals(mode_ai, car_valid, slot_bits)
        status = fpga.read_fpga_status(mode_ai, slot_bits)

        dashboard = draw_dashboard(frame, slot_bits, mode_ai, car_valid, status, ref_gray is not None)
        cv2.imshow("KV260 Smart Parking", dashboard)

        key = cv2.waitKey(1) & 0xFF
        if key == ord("q"):
            break
        elif key == ord("m"):
            mode_ai = not mode_ai
        elif key == ord("a"):
            car_valid = not car_valid
        elif key == ord("c"):
            ref_gray = gray.copy()
            print("[INFO] Empty lot background calibrated.")

    cap.release()
    cv2.destroyAllWindows()


if __name__ == "__main__":
    main()
