"""
Smart Car Parking AI & Dashboard for AMD Kria KV260 (USB Webcam or RPi Camera).
- On KV260 (Ubuntu + Kria-PYNQ): loads parking.bit (which already includes
  the Verilog RTL + Pmod J2 pin constraints) and communicates via AXI GPIO.
- On PC without PYNQ: runs in mock mode.

Controls:
  [s] Select 4 parking slot ROIs with mouse and save to slots.json
  [c] Calibrate empty parking lot reference frame
  [m] Toggle Mode 0 (Pure RTL) / Mode 1 (AI Co-design)
  [a] Toggle AI Car Authorization (ai_car_valid)
  [q] Quit
"""

import argparse
import json
import os
import time
import cv2
import numpy as np

try:
    from pynq import Overlay
    HAS_PYNQ = True
except ImportError:
    HAS_PYNQ = False

SLOTS_FILE = os.path.join(os.path.dirname(__file__), "slots.json")

DEFAULT_SLOTS = [
    ("A1", (60,  80, 120, 140)),
    ("A2", (200, 80, 120, 140)),
    ("B1", (60, 250, 120, 140)),
    ("B2", (200, 250, 120, 140)),
]

OCCUPANCY_DIFF_THRESHOLD = 28.0


def load_slots() -> list[tuple[str, tuple[int, int, int, int]]]:
    if os.path.exists(SLOTS_FILE):
        try:
            with open(SLOTS_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
            return [(item["name"], tuple(item["rect"])) for item in data]
        except Exception as exc:
            print(f"[WARN] Failed to load slots.json ({exc}), using defaults.")
    return DEFAULT_SLOTS


def save_slots(slots: list[tuple[str, tuple[int, int, int, int]]]) -> None:
    payload = [{"name": name, "rect": list(rect)} for name, rect in slots]
    with open(SLOTS_FILE, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)
    print(f"[INFO] Saved 4 parking slots to {SLOTS_FILE}")


def open_camera(cam_idx: int, use_rpi_gst: bool) -> cv2.VideoCapture:
    """Opens USB camera or Raspberry Pi MIPI CSI-2 camera on KV260 Ubuntu."""
    if use_rpi_gst:
        gst_pipeline = (
            f"v4l2src device=/dev/video{cam_idx} ! "
            "video/x-raw, width=640, height=480, framerate=30/1 ! "
            "videoconvert ! appsink"
        )
        cap = cv2.VideoCapture(gst_pipeline, cv2.CAP_GSTREAMER)
        if cap.isOpened():
            print(f"[INFO] Opened RPi Camera via GStreamer (/dev/video{cam_idx}).")
            return cap
        print("[WARN] GStreamer RPi pipeline failed, falling back to V4L2...")

    cap = cv2.VideoCapture(cam_idx)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 480)
    return cap


class FpgaBridge:
    """Interfaces with AXI GPIO in Vivado Block Design or mocks it locally."""

    def __init__(self, bitstream_path: str | None):
        self.mock = True
        self.gpio_out = None
        self.gpio_in = None

        if HAS_PYNQ and bitstream_path:
            overlay = Overlay(bitstream_path)
            self.gpio_out = overlay.axi_gpio_0.channel1
            self.gpio_in = overlay.axi_gpio_0.channel2
            self.mock = False
            print(f"[INFO] Loaded bitstream & Pmod J2 pins: {bitstream_path}")
        else:
            print("[INFO] Running in Mock Mode (no PYNQ FPGA hardware).")

    def write_ai_signals(self, mode_ai: bool, car_valid: bool, slot_bits: int) -> None:
        val = ((slot_bits & 0xF) << 2) | ((1 if car_valid else 0) << 1) | (1 if mode_ai else 0)
        if not self.mock and self.gpio_out is not None:
            self.gpio_out.write(val, 0x3F)

    def read_fpga_status(self, mode_ai: bool, slot_bits: int) -> tuple[int, bool, bool, int]:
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


def detect_slots(
    gray_frame: np.ndarray,
    ref_gray: np.ndarray | None,
    slots: list[tuple[str, tuple[int, int, int, int]]],
) -> int:
    if ref_gray is None:
        return 0

    diff = cv2.absdiff(gray_frame, ref_gray)
    slot_bits = 0
    for idx, (_, (x, y, w, h)) in enumerate(slots):
        if w <= 0 or h <= 0:
            continue
        roi_diff = diff[y : y + h, x : x + w]
        if float(np.mean(roi_diff)) > OCCUPANCY_DIFF_THRESHOLD:
            slot_bits |= (1 << idx)
    return slot_bits


def select_slots_interactively(frame: np.ndarray) -> list[tuple[str, tuple[int, int, int, int]]] | None:
    names = ["A1", "A2", "B1", "B2"]
    new_slots = []
    for name in names:
        win_title = f"Keo chon o {name} roi bam ENTER (ESC de huy)"
        rect = cv2.selectROI(win_title, frame, fromCenter=False, showCrosshair=True)
        cv2.destroyWindow(win_title)
        if rect[2] == 0 or rect[3] == 0:
            print("[WARN] Cancelled ROI selection.")
            return None
        new_slots.append((name, tuple(int(v) for v in rect)))
    save_slots(new_slots)
    return new_slots


def draw_dashboard(
    frame: np.ndarray,
    slots: list[tuple[str, tuple[int, int, int, int]]],
    slot_bits: int,
    mode_ai: bool,
    car_valid: bool,
    status: tuple[int, bool, bool, int],
    calibrated: bool,
) -> np.ndarray:
    free_slots, full_flag, barrier_open, fsm_state = status

    for idx, (name, (x, y, w, h)) in enumerate(slots):
        occupied = bool((slot_bits >> idx) & 1)
        color = (0, 0, 255) if occupied else (0, 200, 0)
        label = f"{name}: {'XE' if occupied else 'TRONG'}"
        cv2.rectangle(frame, (x, y), (x + w, y + h), color, 2)
        cv2.putText(frame, label, (x + 6, y + 24), cv2.FONT_HERSHEY_SIMPLEX, 0.6, color, 2)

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

    cv2.putText(panel, "[s] Chon 4 o  [c] Calib", (16, 420), cv2.FONT_HERSHEY_SIMPLEX, 0.48, (160, 160, 160), 1)
    cv2.putText(panel, "[m] Mode [a] Auth [q] Thoat", (16, 448), cv2.FONT_HERSHEY_SIMPLEX, 0.48, (160, 160, 160), 1)

    return np.hstack((frame, panel))


def main() -> None:
    parser = argparse.ArgumentParser(description="KV260 Smart Parking AI Dashboard")
    parser.add_argument("--bitstream", type=str, default=None, help="Path to parking.bit on KV260")
    parser.add_argument("--cam", type=int, default=0, help="Camera index (default: 0)")
    parser.add_argument("--rpi-cam", action="store_true", help="Use GStreamer pipeline for RPi Camera")
    args = parser.parse_args()

    fpga = FpgaBridge(args.bitstream)
    cap = open_camera(args.cam, args.rpi_cam)

    if not cap.isOpened():
        print("[ERROR] Cannot open camera. Try --cam 1 or --rpi-cam.")
        return

    slots = load_slots()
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

        slot_bits = detect_slots(gray, ref_gray, slots) if mode_ai else 0
        fpga.write_ai_signals(mode_ai, car_valid, slot_bits)
        status = fpga.read_fpga_status(mode_ai, slot_bits)

        dashboard = draw_dashboard(frame, slots, slot_bits, mode_ai, car_valid, status, ref_gray is not None)
        cv2.imshow("KV260 Smart Parking", dashboard)

        key = cv2.waitKey(1) & 0xFF
        if key == ord("q"):
            break
        elif key == ord("s"):
            updated = select_slots_interactively(frame)
            if updated is not None:
                slots = updated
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
