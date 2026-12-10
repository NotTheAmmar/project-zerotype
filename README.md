# BazaarSetu (Project ZeroType)

> **From a simple photo and voice note to a live ONDC storefront.**  
> **बस फोटो खींचो, बोल कर बताओ, और अपने उत्पाद को ऑनलाइन बेचने के लिए तैयार करो।**

BazaarSetu is a voice-first, zero-typing mobile cataloging engine built to onboard Indian artisans, weavers, and local sellers onto the **Open Network for Digital Commerce (ONDC)** using only their camera, voice, and tactile touch controls.

---

## Repository Architecture

This monorepo houses three coordinated components:

| Directory | Role | Stack | Hosting |
| :--- | :--- | :--- | :--- |
| [`lib/`](file:///home/ammar/Programs/project-zerotype/lib) | Cross-platform mobile app (23 languages, open-ended camera, 4-step guided voice interview, tactile price corridor, ONDC lifecycle) | Flutter 3.x / Dart 3.x, Provider | Android APK / iOS / Web |
| [`beckn_backend/`](file:///home/ammar/Programs/project-zerotype/beckn_backend) | Always-on ONDC Beckn Provider Platform (BPP) + Supabase PostgreSQL & dual-bucket media storage | Python 3.11+, FastAPI, `asyncpg`, PyNaCl | Render (24/7) |
| [`ai_backend/`](file:///home/ammar/Programs/project-zerotype/ai_backend) | Dual-GPU AI/ML inference server: **System 1** (BiRefNet-HR + SAM 2 studio image pipeline) & **System 2** (Gemma 4 12B QAT + SigLIP catalog intelligence) | Python 3.11+, PyTorch, Transformers, `llama-cpp-python`, FastAPI | Kaggle Dual Tesla T4 (via tunnel) |
| [`artifacts/`](file:///home/ammar/Programs/project-zerotype/artifacts) | Living engineering documentation, setup guides, architecture specs, and ONDC testing playbooks | Markdown | Repository |

---

## Core Workflow: Strict Modality Partitioning

1. **Language Onboarding (23 Languages)**: Artisans choose **Single Language** or **Bilingual (2 languages)** across all 22 Scheduled Indian Languages + English (powered by Bhashini NMT and Device Neural TTS).
2. **Open-Ended Multi-Angle Capture**: Unlimited camera/gallery capture with downscaled isolate blur and low-light checks, plus automatic hardware torch turn-off.
3. **Guided 4-Step Voice Interview**: Spoken prompts for (1) Craft Name, (2) Materials & Technique, (3) Selling Price, Raw Cost & Labor Days, and (4) Dimensions & Weight (with optional manual dimensions entry). Audio is transcribed via **Groq Whisper (`whisper-large-v3-turbo`)** and structured by **Qwen**.
4. **AI Image & Catalog Intelligence (`ai_backend/`)**:
   - **System 1 (`cuda:0`)**: Quality Gate, BiRefNet-HR FP16 matting, SAM 2 interactive tap refinement, deterministic color-preserving polish ($\Delta E_{00} < 3.0$), and $1200 \times 1200$ grounded canvas rendering.
   - **System 2 (`cuda:1` + `cuda:0`)**: Gemma 4 12B QAT visual catalog extraction, certification seal detection (`Silk Mark`, `Handloom Mark`, `GI Tag`, `FSSAI`), SigLIP ONDC taxonomy grounding & duplicate detection, and seller verification MCQs.
   - **Offline Resilience**: When the Kaggle GPU server is offline, listings save and publish cleanly via `beckn_backend/` and automatically sync missing studio cutouts once Kaggle is back online.
5. **Tactile Corridor & 1-Tap ONDC Publish (`beckn_backend/`)**: Statutory minimum-wage Floor, Fair, and Premium price corridor cards, preset stock pills, spoken readback, and 1-tap publish to Supabase PostgreSQL + ONDC `/beckn/search` -> `/on_search` rails. Raw photos remain in `raw-craft-images` (in-app only); only AI-processed images in `processed-craft-images` are exposed to ONDC.

---

## Quick Start

### 1. Environment Configuration
Copy `.env.example` to `.env` in the repository root and configure your keys:
```bash
cp .env.example .env
```
Key variables: `BPP_BACKEND_URL`, `KAGGLE_URL` (optional), `QWEN_API_KEY` (Groq Whisper + Qwen), and `BHASHINI_*` (NMT translation).

### 2. Run the Flutter App
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### 3. Run the Always-On ONDC BPP Backend (`beckn_backend/`)
```bash
cd beckn_backend
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```
Run backend tests:
```bash
cd beckn_backend
PYTHONPATH=. pytest tests/ -v
```

### 4. Run the Kaggle GPU AI Backend (`ai_backend/`)
On Kaggle (`GPU T4 x 2`, Internet `On`):
```bash
bash ai_backend/kaggle/setup_kaggle.sh
python ai_backend/kaggle/start_api_tunnel.py
```
Copy the printed `KAGGLE_URL` into `.env` or paste it into the GPU status dialog inside the app.  
Run offline AI backend tests locally:
```bash
cd ai_backend
PYTHONPATH=. pytest eval/test_product_master_security.py eval/test_system2_engine.py eval/test_system2_eval.py eval/test_system2_steps5_6.py -v
```

---

## Documentation Index

- **[Project Overview](file:///home/ammar/Programs/project-zerotype/artifacts/overview.md)** — Vision, current status, and system summary
- **[Setup Guide](file:///home/ammar/Programs/project-zerotype/artifacts/setup.md)** — Complete local & cloud setup for Flutter, `beckn_backend`, and `ai_backend`
- **[Architecture](file:///home/ammar/Programs/project-zerotype/artifacts/architecture.md)** — End-to-end architecture and modality partitioning
- **[Technical Details](file:///home/ammar/Programs/project-zerotype/artifacts/technical-details.md)** — Screen architecture, Supabase dual buckets, and AI subsystems
- **[Voice Pipeline](file:///home/ammar/Programs/project-zerotype/artifacts/voice-pipeline-architecture.md)** — Groq Whisper STT, Qwen structuring, Bhashini NMT, Device Neural TTS
- **[Pricing Model](file:///home/ammar/Programs/project-zerotype/artifacts/pricing-model-architecture.md)** — Statutory floor, fair-price corridor, and MRP derivations
- **[Beckn Backend Quickstart](file:///home/ammar/Programs/project-zerotype/artifacts/backend-quickstart.md)** & **[Deployment Guide](file:///home/ammar/Programs/project-zerotype/artifacts/backend-deployment-guide.md)** — Render, Supabase, UptimeRobot, and reset CLI
- **[AI Backend Kaggle Guide](file:///home/ammar/Programs/project-zerotype/artifacts/ai-backend-guide.md)** — Step-by-step Kaggle Dual-T4 setup, tunnel linking, and System 1 + 2 endpoints
- **[ONDC Requirements](file:///home/ammar/Programs/project-zerotype/artifacts/ondc-requirements.md)** & **[ONDC Workbench Testing Guide](file:///home/ammar/Programs/project-zerotype/artifacts/ondc-workbench-testing-guide.md)** — Beckn v1.2.0 schema & Workbench certification
- **[Release & Versioning Guide](file:///home/ammar/Programs/project-zerotype/artifacts/release-and-versioning-guide.md)** — Android APK SemVer releases & `APP_ENV` secrets
- **[Roadmap](file:///home/ammar/Programs/project-zerotype/artifacts/roadmap.md)** — Completed milestones and upcoming work
