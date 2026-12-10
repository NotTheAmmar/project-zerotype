# Setup & Deployment Guide — BazaarSetu

This guide covers local development setup and test execution across all three parts of the repository: the Flutter mobile app, `beckn_backend/`, and `ai_backend/`.

---

## 1. Prerequisites

- **Flutter SDK** (3.x / Dart ^3.13.2) + Android Studio / Android device or emulator
- **Python 3.11+**
- Optional for live services:
  - **Groq API key** (`QWEN_API_KEY`) for Whisper STT + Qwen structuring
  - **Bhashini ULCA / Dhruva keys** (`BHASHINI_*`) for 23-language NMT translation
  - **Supabase project** (IPv4 connection pooler + public `raw-craft-images` & `processed-craft-images` buckets) for persistent BPP storage
  - **Kaggle Notebook (`GPU T4 x 2`)** for `ai_backend/` System 1 & System 2 inference

---

## 2. Environment Files

### Root `.env` (Flutter App)
```bash
cp .env.example .env
```
- `BPP_BACKEND_URL`: Persistent ONDC BPP server (`https://project-zerotype-bpp.onrender.com` or `http://10.0.2.2:8000` on Android emulator).
- `KAGGLE_URL`: Optional temporary Kaggle tunnel URL (leave blank when offline; can also be configured in-app via the GPU status icon in `ExploreScreen`).
- `QWEN_API_KEY`, `QWEN_MODEL`, `QWEN_API_URL`: Groq Whisper STT and Qwen catalog structuring.
- `BHASHINI_*`: Bhashini Dhruva NMT translation credentials.

### `beckn_backend/.env` (Always-On ONDC BPP Server)
```bash
cp beckn_backend/.env.example beckn_backend/.env
```
See [`backend-quickstart.md`](file:///home/ammar/Programs/project-zerotype/artifacts/backend-quickstart.md) and [`backend-deployment-guide.md`](file:///home/ammar/Programs/project-zerotype/artifacts/backend-deployment-guide.md) for Render + Supabase configuration.

---

## 3. Running & Testing Each Component

### Flutter App (`lib/`, `test/`)
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

### Always-On ONDC Beckn Backend (`beckn_backend/`)
```bash
cd beckn_backend
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```
Run tests:
```bash
cd beckn_backend
PYTHONPATH=. pytest tests/ -v
```
Reset Supabase / local test listings via CLI:
```bash
cd beckn_backend
python scripts/reset_backend.py --yes
```

### Kaggle Dual-T4 AI Backend (`ai_backend/`)
On a Kaggle Notebook with `GPU T4 x 2` and Internet enabled:
```bash
bash ai_backend/kaggle/setup_kaggle.sh
python ai_backend/kaggle/start_api_tunnel.py
```
Copy the printed `KAGGLE_URL` into `.env` or the in-app GPU settings sheet. For full step-by-step instructions and endpoints, see [`ai-backend-guide.md`](file:///home/ammar/Programs/project-zerotype/artifacts/ai-backend-guide.md).

Run offline unit tests locally (only requires `pydantic`, `numpy`, `pillow`, `pytest`):
```bash
cd ai_backend
PYTHONPATH=. pytest eval/test_product_master_security.py eval/test_system2_engine.py eval/test_system2_eval.py eval/test_system2_steps5_6.py -v
```

---

## 4. CI/CD & Releases

- **CI (`.github/workflows/ci.yml`)**: Runs `flutter analyze`, `flutter test`, `beckn_backend` compile + `pytest`, and `ai_backend` compile + offline `pytest` on every PR and push to `main`.
- **Render Deploy Hook (`.github/workflows/backend-deploy.yml`)**: Automatically triggers Render redeployment when `beckn_backend/**` changes on `main`.
- **Android APK Releases (`.github/workflows/release-apk.yml`)**: Triggered by `v*` tags or workflow dispatch; injects `APP_ENV` secret into `.env` and builds a versioned ARM64 APK. See [`release-and-versioning-guide.md`](file:///home/ammar/Programs/project-zerotype/artifacts/release-and-versioning-guide.md).
