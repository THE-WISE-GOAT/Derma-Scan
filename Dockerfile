FROM python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PORT=7860 \
    HF_HOME=/app/.cache/huggingface

WORKDIR /app

# OpenCV and YOLO system libraries (headless build, no GUI needed).
RUN apt-get update && apt-get install -y --no-install-recommends \
        libgl1 \
        libglib2.0-0 \
        libgomp1 \
        && rm -rf /var/lib/apt/lists/*

COPY Back/requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Backend code, ONNX model, severity model and knowledge PDFs.
COPY Back/ ./

# Optional built frontend (ignored at runtime unless SERVE_FRONTEND=1).
COPY front/web/dist/ ./front/web/dist/

RUN useradd --create-home --uid 1000 appuser \
    && chown -R appuser:appuser /app
USER appuser

EXPOSE 7860

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD python -c "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:'+os.getenv('PORT','7860')+'/health', timeout=5)"

CMD ["sh", "-c", "uvicorn app:app --host 0.0.0.0 --port ${PORT:-7860}"]
