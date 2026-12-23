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
3. **Product-Adaptive Guided Voice Interview (Speech Input)**:
   - Immediately after `CaptureScreen`, `CaptureController.startEarlyAnalysis()` begins raw upload, Kaggle BiRefNet studio generation, and System 2 analysis while the seller opens `VoiceScreen`.
   - When System 2 completes (`voice_prompts`), `VoiceController.applySystem2Adaptation()` updates Step 1–4 questions (translated via Bhashini NMT) and Step 4 manual spec chips (`food_pack`, `saree_length`, `footwear_sizes`, `apparel_sizes`, `vessel_capacity`) while preserving recorded audio clips and falling back cleanly to the default 4-step interview offline.
   - `ProcessingScreen` reuses precomputed raw/studio/System 2 results from `CaptureController`, transcribes audio with **Groq `whisper-large-v3-turbo` STT**, and synthesizes a rich unified description combining voice story + System 2 visual attributes via Qwen + Bhashini NMT.
4. **Decoupled Cloud Persistence, SAM 2 Refinement & Dual-GPU AI Server**:
   - **Always-On Beckn Backend (`beckn_backend/` on Render)**: Hosts ONDC Beckn webhooks (`/beckn/*`), catalog CRUD (`/api/v1/bpp/draft`, `/publish`, `/listings`, `/upload-image`), and dual Supabase Storage buckets:
     - `raw-craft-images` — Original camera photos (displayed in-app only with an `Original Raw` badge; **never** sent to ONDC).
     - `processed-craft-images` — AI-processed BiRefNet / SAM 2-refined studio cutouts & gallery angles (exposed on ONDC `on_search`).
   - **Optional Kaggle Dual-T4 AI Backend (`ai_backend/` via `KAGGLE_URL`)**: Configured via the green/red GPU status icon. Runs **System 1** (`cuda:0`: BiRefNet-HR FP16 matting, SAM 2.1 multi-pin refinement with GrabCut fallback, deterministic polish, $1200 \times 1200$ canvas rendering) and **System 2** (`cuda:1` + `cuda:0`: Gemma 4 12B QAT catalog intelligence, SigLIP ONDC taxonomy grounding & duplicate detection, certification seal extraction, `voice_prompts`, and seller verification MCQs).
   - **Interactive SAM 2 Tap Refinement (`Sam2RefinementSheet`)**: Sellers can tap `Refine Cutout` on any draft listing image to place Keep (`+`) and Remove (`-`) pins, Undo, Reset to Automatic Cutout, preview live AI Studio output, and persist refined cutouts to `processed-craft-images`.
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
