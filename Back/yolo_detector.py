import logging
import os
from typing import Any, Dict, List, Optional, Tuple

import cv2
import numpy as np
import onnxruntime as ort

from response_utils import UNCERTAIN_CONFIDENCE

logger = logging.getLogger(__name__)
BASE_DIR = os.path.dirname(os.path.abspath(__file__))

MAX_SIDE = int(os.getenv("ANNOTATED_MAX_SIDE", "1280"))
WEBP_QUALITY = int(os.getenv("ANNOTATED_WEBP_QUALITY", "80"))

# Class order must match the trained YOLO model.
CLASS_NAMES = [
    "acne",
    "blackheads",
    "dark_spots",
    "dry_skin",
    "enlarged_pores",
    "eyebags",
    "oily_skin",
    "skin_redness",
    "whiteheads",
    "wrinkles",
]

INPUT_SIZE = int(os.getenv("YOLO_INPUT_SIZE", "640"))
NMS_IOU = float(os.getenv("YOLO_NMS_IOU", "0.45"))


def _encode_annotated(image: np.ndarray) -> tuple[bytes, str]:
    height, width = image.shape[:2]
    longest = max(height, width)
    if longest > MAX_SIDE:
        scale = MAX_SIDE / longest
        image = cv2.resize(
            image,
            (int(width * scale), int(height * scale)),
            interpolation=cv2.INTER_AREA,
        )

    ok, buffer = cv2.imencode(
        ".webp", image, [int(cv2.IMWRITE_WEBP_QUALITY), WEBP_QUALITY]
    )
    if ok:
        return buffer.tobytes(), "image/webp"

    logger.warning("WebP encoding failed; using JPEG.")
    ok, buffer = cv2.imencode(".jpg", image, [int(cv2.IMWRITE_JPEG_QUALITY), 80])
    if not ok:
        raise ValueError("Could not encode the annotated image.")
    return buffer.tobytes(), "image/jpeg"


def _letterbox(img: np.ndarray, new_shape: int = INPUT_SIZE):
    shape = img.shape[:2]
    ratio = min(new_shape / shape[0], new_shape / shape[1])
    new_unpad = (int(round(shape[1] * ratio)), int(round(shape[0] * ratio)))
    dw = new_shape - new_unpad[0]
    dh = new_shape - new_unpad[1]
    dw /= 2
    dh /= 2
    if shape[::-1] != new_unpad:
        img = cv2.resize(img, new_unpad, interpolation=cv2.INTER_LINEAR)
    top = int(round(dh - 0.1))
    bottom = int(round(dh + 0.1))
    left = int(round(dw - 0.1))
    right = int(round(dw + 0.1))
    img = cv2.copyMakeBorder(
        img, top, bottom, left, right, cv2.BORDER_CONSTANT, value=(114, 114, 114)
    )
    return img, ratio, (dw, dh)


class SkinDetector:
    def __init__(
        self,
        model_path: Optional[str] = None,
        confidence: Optional[float] = None,
    ):
        path = model_path or os.path.join(BASE_DIR, "models", "skin_trained.onnx")
        if not os.path.isabs(path):
            path = os.path.join(BASE_DIR, path)
        if not os.path.isfile(path):
            raise FileNotFoundError(f"ONNX model not found: {path}")
        self.session = ort.InferenceSession(path, providers=["CPUExecutionProvider"])
        self.input_name = self.session.get_inputs()[0].name
        self.confidence = (
            confidence
            if confidence is not None
            else float(os.getenv("YOLO_CONFIDENCE", "0.2"))
        )

    def predict(self, image_bytes: bytes, confidence: Optional[float] = None):
        nparr = np.frombuffer(image_bytes, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        if img is None:
            raise ValueError(
                "Could not decode image. Please ensure the file is a valid image format."
            )

        conf = self.confidence if confidence is None else confidence
        orig_h, orig_w = img.shape[:2]

        lb_img, ratio, (dw, dh) = _letterbox(img, INPUT_SIZE)
        rgb = cv2.cvtColor(lb_img, cv2.COLOR_BGR2RGB)
        x = rgb.transpose(2, 0, 1).astype(np.float32) / 255.0
        x = np.expand_dims(x, axis=0)

        outputs = self.session.run(None, {self.input_name: x})
        pred = outputs[0]

        # Normalize to (N, 4 + num_classes).
        if pred.ndim == 3:
            if pred.shape[1] == 4 + len(CLASS_NAMES) and pred.shape[2] != 4 + len(
                CLASS_NAMES
            ):
                pred = pred[0].T
            elif pred.shape[2] == 4 + len(CLASS_NAMES):
                pred = pred[0]
            else:
                pred = pred.reshape(-1, pred.shape[-1])
        else:
            pred = pred.reshape(-1, pred.shape[-1])

        if pred.shape[1] < 4 + 1:
            raise ValueError("Unexpected ONNX output shape.")

        boxes_xywh = pred[:, :4]
        class_scores = pred[:, 4:]
        class_ids = np.argmax(class_scores, axis=1)
        confidences = class_scores[np.arange(len(class_scores)), class_ids]

        keep = confidences > conf
        boxes_xywh = boxes_xywh[keep]
        confidences = confidences[keep]
        class_ids = class_ids[keep]

        # Convert center x,y,w,h to corner x1,y1,x2,y2 in letterboxed space.
        xc = boxes_xywh[:, 0]
        yc = boxes_xywh[:, 1]
        w = boxes_xywh[:, 2]
        h = boxes_xywh[:, 3]
        x1 = xc - w / 2
        y1 = yc - h / 2
        x2 = xc + w / 2
        y2 = yc + h / 2

        # Map back to original image space.
        x1 = (x1 - dw) / ratio
        y1 = (y1 - dh) / ratio
        x2 = (x2 - dw) / ratio
        y2 = (y2 - dh) / ratio

        x1 = np.clip(x1, 0, orig_w)
        y1 = np.clip(y1, 0, orig_h)
        x2 = np.clip(x2, 0, orig_w)
        y2 = np.clip(y2, 0, orig_h)

        boxes_xyxy = np.stack([x1, y1, x2, y2], axis=1)

        # NMS.
        nms_boxes = []
        for b in boxes_xyxy:
            nms_boxes.append([float(b[0]), float(b[1]), float(b[2] - b[0]), float(b[3] - b[1])])
        indices = cv2.dnn.NMSBoxes(
            nms_boxes, confidences.tolist(), conf, NMS_IOU
        )
        if len(indices) > 0:
            indices = np.array(indices).reshape(-1)
        else:
            indices = np.array([], dtype=int)

        detections: List[Dict[str, Any]] = []
        annotated = img.copy()
        for i in indices:
            cid = int(class_ids[i])
            label = CLASS_NAMES[cid] if cid < len(CLASS_NAMES) else str(cid)
            c = float(confidences[i])
            b = boxes_xyxy[i]
            detections.append(
                {
                    "label": label,
                    "confidence": round(c, 4),
                    "bbox": [round(float(v), 2) for v in b.tolist()],
                }
            )
            color = (15, 118, 110)
            cv2.rectangle(
                annotated,
                (int(b[0]), int(b[1])),
                (int(b[2]), int(b[3])),
                color,
                2,
            )
            text = f"{label} {c:.2f}"
            cv2.putText(
                annotated,
                text,
                (int(b[0]), max(15, int(b[1]) - 6)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                color,
                2,
                cv2.LINE_AA,
            )

        max_confidence = max((d["confidence"] for d in detections), default=0.0)
        annotated_bytes, mime = _encode_annotated(annotated)

        return {
            "detections": detections,
            "count": len(detections),
            "max_confidence": max_confidence,
            "is_uncertain": not detections or max_confidence < UNCERTAIN_CONFIDENCE,
            "annotated_image_bytes": annotated_bytes,
            "annotated_image_mime": mime,
            "image_shape": [orig_h, orig_w],
        }
