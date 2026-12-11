"""One-time helper: export the PyTorch YOLO model to ONNX.

Run this locally where ultralytics is installed:

    python export_model.py

The resulting file is Back/models/skin_trained.onnx.
"""

import os
import sys

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(BASE_DIR, "models", "skin_trained.pt")
DST = os.path.join(BASE_DIR, "models", "skin_trained.onnx")

try:
    from ultralytics import YOLO
except ImportError:
    print("ultralytics is not installed; cannot export.")
    sys.exit(1)

if not os.path.isfile(SRC):
    print(f"Source model not found: {SRC}")
    sys.exit(1)

model = YOLO(SRC)
model.export(format="onnx", imgsz=640, simplify=True, opset=12)
# ultralytics writes next to the source; move/rename if needed
produced = os.path.join(BASE_DIR, "models", "skin_trained.onnx")
if os.path.isfile(produced) and produced != DST:
    os.replace(produced, DST)
print(f"Exported to {DST}")
