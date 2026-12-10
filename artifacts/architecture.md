# Project ZeroType: BazaarSetu Architecture

**Project ZeroType** (User-facing brand: **BazaarSetu** / **बाज़ारसेतु**) is a mobile cataloging engine designed to onboard non-literate and semi-literate rural Indian artisans into the Open Network for Digital Commerce (ONDC) without requiring them to type a single character.

---

## 1. Core Paradigm: Strict Modality Partitioning

BazaarSetu segments data acquisition by input modality across three coordinated services:

```
┌─────────────────┐       ┌────────────────────────┐       ┌────────────────────────┐
│  Vision/Camera  │ ────> │ Guided Voice Interview │ ────> │ Tactile Corridor /     │
│  (Open-ended)   │       │ (4-Step Open Speech)   │       │ Stepper (Zero-Typing)  │
└─────────────────┘       └────────────────────────┘       └────────────────────────┘
        │                             │                                 │
        ▼                             ▼                                 ▼
ai_backend (Kaggle T4x2)     Groq Whisper Turbo STT            Fair-Price Corridor
System 1: BiRefNet + SAM2    + Qwen Structuring                Floor / Fair / Premium
System 2: Gemma 4 + SigLIP   + Bhashini NMT -> Device TTS      -> beckn_backend (Render)
```

1. **Multilingual & Bilingual Onboarding (`LanguageSelectionScreen`)**:
   - Supports **all 23 Bhashini languages** (22 Scheduled Indian Languages + English).
   - Artisans choose between **Single Language mode** (1 chosen language across the UI and catalog) or **Bilingual mode** (any 2 chosen languages displayed side by side).
   - **Data & ONDC Contract**: In-app screens and catalog cards display in the artisan's chosen language(s), while Supabase PostgreSQL and ONDC (`on_search`) always receive **English (`title_en`, `description_en`) + Hindi (`title_hi`, `description_hi`)**, with `localized_titles` / `localized_descriptions` preserved in JSONB.
2. **Vision / Camera Modality (Open-Ended Capture)**:
   - Open-ended multi-photo capture (`#1 Main` + optional unlimited additional angles) with grid, hardware torch auto-off on navigation/pause, and fast downscaled Laplacian blur + luminance checks.
3. **Guided 4-Step Voice Interview (Speech Input)**:
   - Structured 4-stage guided prompts: (1) Craft Name, (2) Materials & Craft Technique, (3) Selling Price, Raw Cost & Labor Days, (4) Dimensions & Weight (with optional manual dimensions entry).
   - Open-ended recording (16 kHz Mono WAV, no 15-second limit).
   - Uses **Groq `whisper-large-v3-turbo` STT + Qwen Structuring + Bhashini NMT (Translation Only) + Device Neural TTS (`FlutterTts`)** across all 23 supported languages.
4. **Decoupled Cloud Persistence & Dual-GPU AI Server**:
   - **Always-On Beckn Backend (`beckn_backend/` on Render)**: Hosts ONDC Beckn webhooks (`/beckn/*`), catalog CRUD (`/api/v1/bpp/draft`, `/publish`, `/listings`, `/upload-image`), and dual Supabase Storage buckets:
     - `raw-craft-images` — Original camera photos (displayed in-app only with an `Original Raw` badge; **never** sent to ONDC).
     - `processed-craft-images` — AI-processed BiRefNet studio cutouts & gallery angles (exposed on ONDC `on_search`).
   - **Optional Kaggle Dual-T4 AI Backend (`ai_backend/` via `KAGGLE_URL`)**: Configured via the green/red GPU status icon. Runs **System 1** (`cuda:0`: BiRefNet-HR FP16 matting, SAM 2 refinement, deterministic polish, $1200 \times 1200$ canvas rendering) and **System 2** (`cuda:1` + `cuda:0`: Gemma 4 12B QAT catalog intelligence, SigLIP ONDC taxonomy grounding & duplicate detection, certification seal extraction, and seller verification MCQs).
   - **Offline Fallback & Deferred Sync**: If Kaggle is offline, drafts and ONDC publishes succeed cleanly via `beckn_backend/`; once Kaggle comes back online, `CatalogController.syncPendingWithBackendAndKaggle()` automatically processes missing studio/gallery photos in the background and syncs them to Supabase.
   - **Clean Deletion**: Deleting a catalog permanently removes both its PostgreSQL/SQLite record and its image objects from both Supabase Storage buckets.
5. **Tactile Controls & Auditory Readback**:
   - Tactile stock preset pills (`1`, `2`, `5`, `10`, `25`, `50`) + custom batch dialog (`+10` to `+500`), Fair-Price Corridor cards (**Floor**, **Fair**, **Premium**), and Custom Price dialog.
   - Auditory readback and non-blocking post-publish confirmation in the artisan's selected language.

---

## 2. Tech Stack

- **Frontend (`lib/`)**: Flutter (Android / iOS / Web) with Provider state management
- **Speech & Structuring**: Groq `whisper-large-v3-turbo` STT + Qwen LLM (`QWEN_MODEL` via OpenAI-compatible `QWEN_API_URL`) + Bhashini NMT (Translation Only) + Device Neural TTS (`FlutterTts`)
- **Beckn Backend (`beckn_backend/`)**: FastAPI BPP on Render (`https://project-zerotype-bpp.onrender.com`), Supabase PostgreSQL + Dual Storage Buckets (`raw-craft-images`, `processed-craft-images`), Ed25519/BLAKE2b ONDC auth, and `beckn_backend/scripts/reset_backend.py` CLI
- **AI Backend (`ai_backend/`)**: FastAPI dual-GPU inference server on Kaggle Dual T4 (PyTorch FP16, BiRefNet-HR, SAM 2, Gemma 4 12B QAT via `llama-cpp-python`, SigLIP-base-patch16-384)

---

## 3. Environment Configuration (`.env`)

```env
# Persistent ONDC BPP + Supabase Backend (Render Cloud or local FastAPI)
BPP_BACKEND_URL=https://project-zerotype-bpp.onrender.com

# Optional Temporary Kaggle GPU Tunnel (ai_backend; blank when offline)
KAGGLE_URL=
BACKEND_URL=
API_BASE_URL=https://api.bazaarsetu.in/v1

# AI Voice STT & Catalog Extraction (Groq Whisper + Qwen LLM)
AI_EXTRACTION_PROVIDER=qwen
QWEN_MODEL=qwen/qwen3.8-27b
QWEN_API_URL=https://api.groq.com/openai/v1/chat/completions
QWEN_API_KEY=your_qwen_api_key_here

# Bhashini Configuration (Dhruva NMT Translation Only)
BHASHINI_API_KEY=your_bhashini_api_key
BHASHINI_ULCA_KEY=your_bhashini_ulca_key
BHASHINI_USER_ID=your_bhashini_user_id
BHASHINI_PIPELINE_ID=64392f96daac500b55c543cd
BHASHINI_API_URL=https://dhruva-api.bhashini.gov.in
```
