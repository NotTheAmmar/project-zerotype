# BazaarSetu AI Backend (`ai_backend/`)

> High-throughput, dual-GPU AI inference server optimized for **Dual NVIDIA Tesla T4 GPUs (Turing Compute 7.5, FP16)** on Kaggle.

Hosts two coordinated visual AI systems behind a single FastAPI service (`api/server.py`):
- **System 1 (`cuda:0`) — Product Image Intelligence**: Quality gate, BiRefNet-HR FP16 matting, SAM 2 single-tap refinement, deterministic photographic polish ($\Delta E_{00} < 3.0$), and $1200 \times 1200$ grounded marketplace rendering.
- **System 2 (`cuda:1` + `cuda:0`) — Visual Catalog Intelligence**: Gemma 4 12B QAT structured product extraction, certification seal detection (`Silk Mark`, `Handloom Mark`, `GI Tag`, `FSSAI`), SigLIP ONDC taxonomy grounding & duplicate visual search, high-res label escalation, and seller verification MCQs.

---

## 1. System 1 Pipeline Architecture (Stages A–H)

```
[ Raw Smartphone Upload ] (JPEG / PNG / WebP)
          │
          ▼
   Stage A: Ingestion ──> Stored in Immutable Product Master (products/{id}/original/)
          │
          ▼
   Stage B: Quality Gate ──> Checks Laplacian Sharpness, Exposure, Framing
          │                  (Emits: BLURRY, TOO_DARK, TOO_BRIGHT, TOO_SMALL, CUT_OFF_FRAME)
          ▼
   Stage C & D: BiRefNet-HR ──> Aspect-Ratio-Safe Letterboxed Matting (FP16 on cuda:0)
          │                      (Fallback: SAM 2 Single-Tap Interactive Refinement)
          ▼
   Stage E: Product Master ──> Immutable Write-Protected Asset Bundle
          │
          ▼
   Stage F: Deterministic Polish ──> Auto White Balance + Bilateral Denoise + Unsharp Mask
          │                          (Governor: Enforces Delta E00 < 3.0 Color Fidelity)
          ▼
   Stage G: Rendering & Grounding ──> 1200x1200 Canvas (72% Dominance) + Contact Shadow
          │
          ▼
   Stage H: Fidelity Gate ──> Validates CIEDE2000 Delta E00, Boundary F1, and Mask IoU
          │
          ▼
[ Final Marketplace Hero & Thumbnail WebP ] ──> Auto-triggers System 2 (when enabled)
```

---

## 2. System 2 Pipeline Architecture

1. **Gemma 4 12B QAT (`cuda:1`)** via `llama-cpp-python` (`system2/engine.py`): Produces compact wire JSON normalized to `ProductIntelligenceOutput` (`system2/schemas.py`), serialized behind a per-event-loop `asyncio.Lock` for thread safety.
2. **SigLIP Encoder (`cuda:0`)** (`system2/siglip_encoder.py`): Shared `google/siglip-base-patch16-384` encoder powering:
   - **Taxonomy Grounder (`system2/taxonomy_grounder.py`)**: Grounds ONDC domain (`ONDC:RET10`, `ONDC:RET12`, `ONDC:RET16` -> `ONDC:RET15` gateway export) and category.
   - **Visual Duplicate Search & Escalation (`system2/visual_search.py`)**: Cosine similarity index (`threshold = 0.88`) and Gemma-native high-res crop escalation for legible labels/seals.
3. **MCQ Generator (`system2/question_generator.py`)**: Generates seller verification & missing-spec MCQs (`/api/v1/system2/verify/{product_id}`).

---

## 3. Quantitative Acceptance Targets

| Metric | Target Gate | Purpose |
| :--- | :--- | :--- |
| **Segmentation Mask IoU** | $\ge 0.94$ | Accurate foreground extraction on cluttered backgrounds |
| **Boundary F1-Score** | $\ge 0.92$ | Preservation of thin jewellery, handloom threads, and filigree |
| **Color Fidelity ($\Delta E_{00}$)** | $< 3.0$ | Strict color preservation of natural dyes, terracotta, and labels |
| **GPU Inference Latency** | $< 400\text{ ms}$ / image | High-throughput FP16 execution on Tesla T4 |
| **Total Turnaround Time** | $< 3.5\text{ s}$ end-to-end | Finished before seller completes voice note recording |

---

## 4. Kaggle Setup Instructions (Dual Tesla T4)

### Step 1: Enable Dual GPUs in Kaggle
In your Kaggle Notebook settings:
- **Accelerator:** `GPU T4 x 2`
- **Internet:** `On`

### Step 2: Run Setup
```bash
bash ai_backend/kaggle/setup_kaggle.sh
```

### Step 3: Start Live API Server & Cloudflare Tunnel
```bash
python ai_backend/kaggle/start_api_tunnel.py
```
This starts Uvicorn (`api/server.py`) with `SYSTEM2_AUTO_TRIGGER=1` and `SYSTEM2_PRELOAD=1`, opens a `trycloudflare.com` tunnel, and prints the `KAGGLE_URL` to set in `.env` or in the Flutter app's GPU settings sheet (`ExploreScreen` -> sensors icon). Keep `BPP_BACKEND_URL` pointing to the persistent Render BPP (`beckn_backend/`).

### Step 4: Batch Inference & Evaluations
```bash
cd ai_backend
# Single/batch System 1 processing
python kaggle/run_kaggle.py --input_images /path/to/photo1.jpg --product_id my_artisan_pot

# System 1 benchmark
python eval/benchmark_runner.py --data_dir /kaggle/input/bazarsetu-benchmark/

# System 2 offline unit tests (no GPU required)
PYTHONPATH=. pytest eval/test_product_master_security.py eval/test_system2_engine.py eval/test_system2_eval.py eval/test_system2_steps5_6.py -v

# System 2 full Kaggle evaluation (requires Dual T4)
python eval/run_system2_kaggle_eval.py --auto-restore
```

---

## 5. Directory Structure

```text
ai_backend/
├── config.py                      # Paths, quality gates, model & rendering configs
├── requirements.txt               # Core Python/PyTorch/FastAPI dependencies
├── api/
│   ├── schemas.py                 # System 1, System 2, and BPP bridge Pydantic schemas
│   └── server.py                  # FastAPI server (/v1/*, /api/v1/bpp/*, /api/v1/system2/*)
├── core/
│   ├── device.py                  # Dual Tesla T4 stream manager & FP16 enforcement
│   └── product_master.py          # Immutable Product Master bundle & path sanitization
├── pipeline/
│   ├── stage_a_ingestion.py       # Stage A: Format/size/resolution validation & hashing
│   ├── stage_b_quality.py         # Stage B: Blur, exposure, and framing quality gate
│   ├── stage_cd_segmentation.py   # Stage C & D: BiRefNet-HR letterboxed matting
│   ├── stage_d_sam2.py            # Stage D fallback: SAM 2 interactive tap refinement
│   ├── stage_f_polish.py          # Stage F: Deterministic white balance, gamma, denoise, unsharp
│   ├── stage_g_rendering.py       # Stage G: 1200x1200 white canvas + contact shadow
│   ├── stage_h_fidelity.py        # Stage H: CIEDE2000 Delta E00 & boundary verification
│   └── orchestrator.py            # Full Stage A–H coordinator
├── system2/
│   ├── engine.py                  # Gemma 4 12B QAT inference engine (cuda:1)
│   ├── schemas.py                 # ProductIntelligenceOutput & MCQ schemas
│   ├── siglip_encoder.py          # Shared SigLIP-base-patch16-384 encoder (cuda:0)
│   ├── taxonomy_grounder.py       # ONDC taxonomy grounding & gateway domain mapping
│   ├── visual_search.py           # SigLIP duplicate index & high-res label escalation
│   └── question_generator.py      # Seller verification MCQ generator
├── dataset/
│   ├── README.md                  # 43-product / 52-image evaluation dataset layout
│   ├── dataset_manifest.json      # Product-to-image manifest
│   └── raw/                       # Unmodified craft photographs
├── eval/                          # Benchmarks, golden dataset, and offline/live test suites
├── kaggle/                        # Kaggle setup script, batch runner, and tunnel launcher
├── System1_DOD.txt                # System 1 Definition of Done reference
└── V3_plan.txt                    # AI/ML 9-system architectural blueprint
