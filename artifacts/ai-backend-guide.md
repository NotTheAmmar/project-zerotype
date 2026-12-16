# BazaarSetu AI Backend (`ai_backend/`) — Kaggle Setup & Operations Guide

This guide explains how to run the **AI Backend** ([`ai_backend/`](file:///home/ammar/Programs/project-zerotype/ai_backend)) on **Kaggle (`GPU T4 x 2`)** and connect it to the BazaarSetu Flutter app.

---

## 1. What `ai_backend/` Does

`ai_backend/` runs two GPU-accelerated pipelines behind one FastAPI server ([`ai_backend/api/server.py`](file:///home/ammar/Programs/project-zerotype/ai_backend/api/server.py)):

1. **System 1 — Studio Image Pipeline (`cuda:0`)**:
   - Checks photo quality (blur, brightness, framing).
   - Removes cluttered backgrounds using **BiRefNet-HR** (FP16) with interactive **SAM 2.1** Keep (`+`) / Remove (`-`) tap refinement (`GrabCut` fallback on CPU).
   - Polishes lighting/color ($\Delta E_{00} < 3.0$) and renders a $1200 \times 1200$ white-background studio photo with a contact shadow.
2. **System 2 — Visual Catalog Intelligence (`cuda:1` + `cuda:0`)**:
   - Auto-triggers after System 1 completes (when `SYSTEM2_AUTO_TRIGGER=1`), starting right after `CaptureScreen` so results can adapt `VoiceScreen` mid-interview.
   - Uses **Gemma 4 12B QAT** (`cuda:1`) to detect product identity, ONDC category (`ONDC:RET12`, `ONDC:RET16`, `ONDC:RET10`), materials, craft techniques, and certification seals (`Silk Mark`, `Handloom Mark`, `GI Tag`, `FSSAI`).
   - Uses **SigLIP** (`cuda:0`) for ONDC taxonomy grounding and duplicate product detection.
   - Generates product-specific verification MCQs (`CatalogScreen`) and `voice_prompts` (`VoiceScreen`).

> [!NOTE]
> Because Kaggle notebooks are session-based (not 24/7), `beckn_backend/` on Render handles all 24/7 persistence and ONDC publishing. When Kaggle is offline, the Flutter app still works and automatically backfills missing studio cutouts once Kaggle is back online.

---

## 2. Step-by-Step: Running on Kaggle (`GPU T4 x 2`)

### Step 1: Create & Configure a Kaggle Notebook
1. Open [kaggle.com](https://www.kaggle.com) and create a **New Notebook**.
2. In the right sidebar (**Notebook options / Settings**):
   - **Accelerator:** `GPU T4 x 2`
   - **Internet:** `On`

### Step 2: Clone the Repo & Install Dependencies
Run in a notebook cell:
```bash
!git clone https://github.com/NotTheAmmar/project-zerotype.git
%cd project-zerotype
!bash ai_backend/kaggle/setup_kaggle.sh
```
`setup_kaggle.sh` installs System 1/2 + SAM 2.1 packages (constraining `numpy<2.3`, `pillow<13`, and `protobuf<7` to avoid Kaggle dependency conflicts) and the CUDA-enabled `llama-cpp-python` wheel for `Gemma4ChatHandler`.

### Step 3: Start the API Server & Public Tunnel
Run in the next cell:
```bash
!python ai_backend/kaggle/start_api_tunnel.py
```
This script:
1. Sets `SYSTEM2_AUTO_TRIGGER=1` and `SYSTEM2_PRELOAD=1` (preloads Gemma 4 12B + SigLIP on startup).
2. Silences noisy `httpx`/`httpcore`/`urllib3` download chatter so cell logs stay readable.
3. Starts Uvicorn (`ai_backend/api/server.py`) on port `8000`.
4. Downloads `cloudflared`, drains tunnel logs in a background thread (preventing pipe-buffer stalls), auto-restarts if `cloudflared` drops, and emits a 5-minute keepalive heartbeat.
5. Prints the live `https://*.trycloudflare.com` tunnel URL in the cell output.

*(Optional: to use a persistent static-style domain with ngrok, pass `--provider ngrok --ngrok_token YOUR_TOKEN`.)*

---

## 3. Preventing Kaggle Idle Timeouts (Long-Running Sessions)

Kaggle's **interactive notebook editor** automatically terminates idle GPU sessions after ~20–40 minutes if no browser interaction occurs.

- **Recommended for Extended Testing / Demos — Background Commit Run**:
  1. Paste both setup and tunnel commands into a single notebook cell (or two cells) with **Accelerator: `GPU T4 x 2`** and **Internet: `On`**.
  2. Click **Save Version** → choose **Save & Run All (Commit)** → **Save**.
  3. Batch/commit runs have **no browser idle timeout** (they stay alive up to Kaggle's GPU quota window, ~9–12 hours, and survive closing your laptop tab).
  4. Open the saved version's **Logs** tab after ~2 minutes to copy `KAGGLE_URL=https://xxxx.trycloudflare.com` and paste it into BazaarSetu's GPU status modal (`ExploreScreen`).
  5. Stop the run from **Active Events** when finished so you don't burn weekly GPU quota.
- **If using the Interactive Editor**: keep the Kaggle tab open, or check the printed heartbeat (`Kaggle API & tunnel heartbeat OK`) if requests stop responding. Note that Quick Tunnel (`trycloudflare.com`) URLs are ephemeral per tunnel start—if the session restarts, re-paste the new URL into `ExploreScreen`.

---

## 4. Connecting Kaggle to the Flutter App

Once `start_api_tunnel.py` prints `Public HTTPS URL: https://xxxx.trycloudflare.com`:

- **Option A — In-App (Recommended for demos, no rebuild needed):**
  1. Open BazaarSetu on your phone → `ExploreScreen`.
  2. Tap the **GPU status icon** (`Icons.sensors_rounded`, red when offline) in the top bar.
  3. Paste `https://xxxx.trycloudflare.com` → tap **Test** → tap **Save & Connect**.
  4. The icon turns green and `syncPendingWithBackendAndKaggle()` automatically processes any pending raw photos.
- **Option B — Via `.env` (for local `flutter run`):**
  Set `KAGGLE_URL=https://xxxx.trycloudflare.com` in `.env` while keeping `BPP_BACKEND_URL=https://project-zerotype-bpp.onrender.com`.

> [!IMPORTANT]
> Do **not** overwrite `BPP_BACKEND_URL` with the temporary Kaggle URL—keep `BPP_BACKEND_URL` pointing to Render so Supabase DB/Storage and ONDC Beckn webhooks stay 24/7.

---

## 5. Key Endpoints (`ai_backend/api/server.py`)

| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/health` | GPU device status (`cuda:0`, `cuda:1`) checked by Flutter |
| `POST` | `/api/v1/bpp/upload-image` | Studio/raw image ingestion (`image_type=studio` auto-triggers System 2) |
| `POST` | `/api/v1/bpp/studio-image` | Synchronous studio image endpoint |
| `POST` | `/api/v1/bpp/products/{product_id}/refine` | Interactive multi-pin SAM 2 / GrabCut cutout refinement & `reset_to_auto` |
| `POST` | `/v1/products/upload` | Async HTTP 202 upload + `/v1/jobs/{job_id}` polling |
| `POST` | `/v1/jobs/{job_id}/refine` | Job-scoped SAM 2 tap edge refinement |
| `POST` | `/api/v1/system2/analyze` | Queue System 2 Gemma 4 + SigLIP analysis |
| `GET` | `/api/v1/system2/status/{product_id}` | Poll System 2 results, seals, duplicates, MCQs, and `voice_prompts` |
| `POST` | `/api/v1/system2/verify/{product_id}` | Submit seller MCQ answers |
| `POST` | `/api/v1/system2/search-duplicates` | SigLIP cosine-similarity duplicate check |

---

## 6. Offline Testing & Benchmarks

- **Local offline tests (no GPU required):**
  ```bash
  cd ai_backend
  PYTHONPATH=. pytest eval/test_product_master_security.py eval/test_system2_engine.py eval/test_system2_eval.py eval/test_system2_steps5_6.py -v
  ```
- **Kaggle Dual-T4 full System 2 evaluation:**
  ```bash
  cd ai_backend
  python eval/run_system2_kaggle_eval.py --auto-restore
  ```
