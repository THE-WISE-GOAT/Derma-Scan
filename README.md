# Skin Analysis and Recommendation System

[![Download Android APK](https://img.shields.io/badge/Download-Android%20APK-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/THE-WISE-GOAT/Derma-Scan/releases/latest/download/DermaScan.AI.apk)

An end-to-end AI application that detects visible skin conditions from images and provides recommendations through a chatbot interface using retrieval-augmented generation (RAG).

This project integrates **computer vision, backend APIs, mobile development, and LLM-powered recommendations** into a single deployable system.

## Download & Install (Android)

[Download the latest Android APK](https://github.com/THE-WISE-GOAT/Derma-Scan/releases/latest/download/DermaScan.AI.apk)

If the direct download is unavailable, visit the [latest releases page](https://github.com/THE-WISE-GOAT/Derma-Scan/releases/latest).

1. Download `DermaScan.AI.apk` on your Android device.
2. Open the downloaded APK.
3. If prompted, allow installation from unknown sources for the app you're using to install it, then finish installation.

Android 7.0 or later is required. You can also use the [live web app](https://derma-scan.anupguragain.com.np).

---

## Project Architecture

The system consists of four main components:

* Flutter Android application
* FastAPI backend server
* YOLO detection model
* RAG-based chatbot recommendation system

Application flow:

```
Flutter App → FastAPI → YOLO Detection
                          ↓
                        RAG System
                          ↓
                        Chatbot Response
```

A **Streamlit interface** is also included for testing and demonstration.

---

## Features

* Skin condition detection from images
* YOLO object detection model
* FastAPI inference API
* Flutter Android application (APK)
* Retrieval-Augmented Generation recommendation system
* Chatbot interface for explanation and guidance
* Streamlit testing dashboard
* Cloud-ready backend (Docker, OpenAI-compatible LLM endpoint, no local Ollama)

---

## Tech Stack

### Frontend

* Flutter
* Streamlit

### Backend

* FastAPI
* Any OpenAI-compatible LLM endpoint (OpenRouter by default)
* Docker

### AI / Machine Learning

* YOLO object detection
* Roboflow dataset preprocessing
* Retrieval-Augmented Generation (RAG)
* Chatbot system

---

## Machine Learning Pipeline

The detection model is trained using a **dermatology image dataset prepared with Roboflow**.
YOLO is used to detect and classify visible skin conditions in uploaded images.

Pipeline:

```
Image → Preprocessing → YOLO Detection → Condition Label
```

The detected condition is then passed to the recommendation system.

---

## Recommendation System (RAG)

The project uses a **Retrieval-Augmented Generation pipeline** to provide skincare recommendations.

Steps:

1. Condition detected by YOLO
2. Relevant documents retrieved from knowledge base
3. Chatbot generates explanation and recommendations

This prevents hallucinated medical advice and keeps responses grounded in stored knowledge.

---

## Running the Backend

Run the commands from the `Back/` folder:

```
cd Back
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
uvicorn app:app --reload --port 8000
```

The API is at `http://127.0.0.1:8000`. Health check: `GET /health`.

### Environment

Copy `Back/.env.example` to `Back/.env` and set these values:

| Variable | Default | Meaning |
| --- | --- | --- |
| `LLM_BASE_URL` | `https://openrouter.ai/api/v1` | OpenAI-compatible endpoint |
| `LLM_API_KEY` | empty | API key for the endpoint |
| `LLM_MODEL` | `google/gemini-2.0-flash-001` | Model name |
| `LLM_TIMEOUT` | `30` | Request timeout in seconds |
| `LLM_MAX_RETRIES` | `2` | Retries on timeout and 5xx/429 |
| `CORS_ORIGINS` | site + localhost | Comma-separated allowed origins |
| `PORT` | `7860` | Server port in Docker |
| `CHROMA_DIR` | `chroma_db` | Pre-baked ChromaDB folder |

If the LLM times out or has no key, `/analyze` still returns results with
rule-based recommendations.

### API response (`POST /analyze`)

Send `multipart/form-data` with `image` and optional `user_query`.

```json
{
  "status": "success",
  "detections": [{"label": "acne", "confidence": 0.87, "bbox": [12, 30, 140, 180]}],
  "detected_conditions": ["acne"],
  "severity_score": 62.5,
  "severity_tier": "high",
  "is_uncertain": false,
  "recommendations": {
    "summary": "...",
    "routine": ["..."],
    "ingredients": ["..."],
    "see_dermatologist": "..."
  },
  "recommendation": "plain text version",
  "disclaimer": "This is an automated screening tool, not a medical diagnosis.",
  "annotated_image_base64": "<WebP base64>"
}
```

Tiers: `low` < 30, `moderate` 30 to 59, `high` >= 60. `is_uncertain` is true
when there are no detections or the best confidence is below 0.45.

### Web frontend

A lightweight React/Vite app lives in `front/web`. It builds to static assets
that FastAPI serves at `/`:

```
cd front/web
npm install
npm run build
```

The build output goes to `front/web/dist`, which the backend picks up
automatically. In development, `npm run dev` proxies `/analyze`, `/chat` and
`/health` to `http://127.0.0.1:8000`.

### Docker

```
docker build -t derma-scan .
docker run -p 7860:7860 -e LLM_API_KEY=your_key derma-scan
```

Set `PORT` to change the port. If a built Flutter web app exists at
`front/skin_care/build/web`, the container serves it at `/`.

deploy test 