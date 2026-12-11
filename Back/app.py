import base64
import datetime
import io
import logging
import os
import traceback
from typing import Any, Dict, List, Optional

from dotenv import load_dotenv
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from PIL import Image
from starlette.concurrency import run_in_threadpool

# ---- Load .env before any other config ----
load_dotenv()

logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO"),
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
)
logger = logging.getLogger("derma_scan")

from llm_client import LLMClient  # noqa: E402
from rag_engine import SkinRAG  # noqa: E402
from response_utils import (  # noqa: E402
    DISCLAIMER,
    is_uncertain,
    recommendation_text,
    severity_tier,
)
from severity_score import SeverityAnalyzer  # noqa: E402
from yolo_detector import SkinDetector  # noqa: E402

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

app = FastAPI(title="DermaScan AI API", version="2.0.0")


# -------------------------------------------------
# CORS
# -------------------------------------------------
def _cors_origins() -> List[str]:
    required = [
        "https://derma-scan.anupguragain.com.np",
        "http://localhost:5173",
    ]
    default = (
        "https://derma-scan.anupguragain.com.np,"
        "https://www.derma-scan.anupguragain.com.np,"
        "http://localhost:3000,http://localhost:5173,http://localhost:8080,"
        "http://127.0.0.1:3000,http://127.0.0.1:5173,http://127.0.0.1:8080,"
        "http://localhost,capacitor://localhost"
    )
    raw = os.getenv("CORS_ORIGINS", default)
    origins = [item.strip().rstrip("/") for item in raw.split(",") if item.strip()]
    for origin in required:
        if origin not in origins:
            origins.insert(0, origin)
    # De-duplicate while keeping order.
    seen = set()
    unique = []
    for origin in origins:
        if origin not in seen:
            seen.add(origin)
            unique.append(origin)
    return unique


app.add_middleware(
    CORSMiddleware,
    allow_origins=_cors_origins(),
    allow_origin_regex=os.getenv(
        "CORS_ORIGIN_REGEX", r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"
    ),
    allow_credentials=True,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["*"],
    max_age=86400,
)


# -------------------------------------------------
# Load systems once. A failure must not stop the API from starting.
# -------------------------------------------------
def _safe_init(label: str, factory):
    try:
        return factory()
    except Exception as err:  # pragma: no cover - depends on local models
        logger.error("Could not load %s: %s", label, err)
        return None


detector: Optional[SkinDetector] = _safe_init(
    "YOLO detector",
    lambda: SkinDetector(
        model_path=os.getenv(
            "YOLO_MODEL_PATH", os.path.join(BASE_DIR, "models", "skin_trained.onnx")
        )
    ),
)
analyzer: Optional[SeverityAnalyzer] = _safe_init(
    "severity model",
    lambda: SeverityAnalyzer(
        model_path=os.getenv(
            "SEVERITY_MODEL_PATH",
            os.path.join(BASE_DIR, "models", "severity_model_v1.pkl"),
        )
    ),
)
llm = LLMClient()
rag_system: Optional[SkinRAG] = _safe_init(
    "RAG system",
    lambda: SkinRAG(
        persist_dir=os.getenv("CHROMA_DIR", os.path.join(BASE_DIR, "chroma_db")),
        pdf_dir=os.getenv("SKIN_DOCS_DIR", os.path.join(BASE_DIR, "skin_docs")),
        llm=llm,
    ),
)


# -------------------------------------------------
# Health check
# -------------------------------------------------
@app.get("/health")
def health():
    rag_ready = bool(rag_system and rag_system.matrix is not None)
    ml_ready = detector is not None and analyzer is not None
    status = "ok" if (rag_ready and ml_ready and llm.is_configured) else "degraded"
    body: Dict[str, Any] = {
        "status": status,
        "detector": detector is not None,
        "severity_model": analyzer is not None,
        "vector_store": rag_ready,
        "llm_configured": llm.is_configured,
        "llm_model": llm.model,
        "version": app.version,
    }
    # Always 200: the API serves results with fallback advice when a
    # dependency is missing, and platforms use this endpoint for liveness.
    return JSONResponse(body, status_code=200)


# -------------------------------------------------
# Skin analysis
# -------------------------------------------------
def _analyze_sync(image_bytes: bytes, user_query: str) -> Dict[str, Any]:
    if detector is None or analyzer is None:
        raise HTTPException(status_code=503, detail="Detection models are not loaded.")

    detection_data = detector.predict(image_bytes)
    detections: List[Dict[str, Any]] = detection_data["detections"]
    conditions: List[str] = sorted({d["label"] for d in detections})

    if detections:
        image_shape = detection_data.get("image_shape") or (0, 0)
        analysis = analyzer.calculate_score(detections, image_shape)
        score = float(analysis["score"])
        conditions = analysis.get("conditions") or conditions
    else:
        score = 0.0

    tier = severity_tier(score)
    uncertain = is_uncertain(detections)

    if rag_system is not None:
        recommendations = rag_system.get_recommendations(
            question=user_query, conditions=conditions, severity=score
        )
    else:
        from response_utils import fallback_recommendations

        recommendations = fallback_recommendations(conditions, score, tier)

    if uncertain and not recommendations.get("summary"):
        recommendations["summary"] = (
            "The image is not clear enough for a confident result. "
            "Try a sharp, well-lit photo."
        )

    annotated_bytes = detection_data.get("annotated_image_bytes")
    annotated_b64 = (
        base64.b64encode(annotated_bytes).decode("utf-8") if annotated_bytes else None
    )

    return {
        "status": "success",
        "timestamp": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "detected_conditions": conditions,
        "detections": detections,
        "severity_score": score,
        "severity_tier": tier,
        "is_uncertain": uncertain,
        "recommendations": recommendations,
        "recommendation": recommendation_text(recommendations),
        "disclaimer": DISCLAIMER,
        # both key names kept so old and new clients work
        "annotated_image": annotated_b64,
        "annotated_image_base64": annotated_b64,
        "annotated_image_mime": detection_data.get("annotated_image_mime"),
    }


@app.post("/analyze")
async def analyze_skin(
    image: UploadFile = File(...),
    user_query: str = Form("How can I treat this skin condition?"),
):
    try:
        image_bytes = await image.read()
        if not image_bytes:
            raise HTTPException(status_code=400, detail="Empty image file.")

        try:
            with Image.open(io.BytesIO(image_bytes)) as img:
                img.verify()
        except Exception:
            raise HTTPException(status_code=400, detail="Invalid image file")

        return await run_in_threadpool(_analyze_sync, image_bytes, user_query)

    except HTTPException:
        raise
    except ValueError as err:
        raise HTTPException(status_code=400, detail=str(err))
    except Exception as err:
        logger.error("Skin analysis failed: %s", err)
        traceback.print_exc()
        raise HTTPException(status_code=500, detail="Internal server error.")


# -------------------------------------------------
# Chat endpoint (OpenAI-compatible endpoint from env)
# -------------------------------------------------
@app.post("/chat")
async def chat_proxy(request: dict):
    messages = request.get("messages") or []
    if not messages:
        raise HTTPException(status_code=400, detail="Messages required")

    client = llm
    if request.get("model"):
        client = LLMClient(
            base_url=request.get("baseUrl") or llm.base_url,
            api_key=request.get("apiKey"),
            model=request["model"],
        )

    reply = await client.achat(messages, max_tokens=1024)
    if reply is None:
        return {
            "reply": (
                "The assistant is unavailable right now. Please try again later. "
                "For urgent skin problems, contact a dermatologist."
            ),
            "degraded": True,
        }
    return {"reply": reply}


# -------------------------------------------------
# Serve a built web frontend at / when present
# -------------------------------------------------
def _frontend_dir() -> Optional[str]:
    candidates = [
        os.getenv("FRONTEND_DIR", ""),
        os.path.join(BASE_DIR, "frontend_dist"),
        os.path.join(BASE_DIR, "front", "build", "web"),
        os.path.join(BASE_DIR, "..", "front", "skin_care", "build", "web"),
        os.path.join(BASE_DIR, "..", "front", "web", "dist"),
    ]
    for path in candidates:
        if path and os.path.isfile(os.path.join(path, "index.html")):
            return os.path.abspath(path)
    return None


def mount_frontend():
    frontend_dir = _frontend_dir()
    if frontend_dir:
        app.mount("/", StaticFiles(directory=frontend_dir, html=True), name="frontend")
        logger.info("Serving frontend from %s", frontend_dir)
    else:
        @app.get("/")
        def root():
            return {"status": "DermaScan API running"}


if os.getenv("SERVE_FRONTEND", "0") == "1":
    mount_frontend()
else:

    @app.get("/")
    def root():
        return {"status": "DermaScan API running"}


# -------------------------------------------------
# Local run
# -------------------------------------------------
if __name__ == "__main__":
    import uvicorn

    uvicorn.run(
        app,
        host=os.getenv("HOST", "0.0.0.0"),
        port=int(os.getenv("PORT", "8000")),
    )
