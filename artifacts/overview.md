# BazaarSetu (Project ZeroType) — Overview

**BazaarSetu** (बाज़ारसेतु) is a voice-first, zero-typing mobile cataloging application that helps Indian artisans, weavers, and local sellers create ONDC-ready product listings using only their phone camera, spoken descriptions, and tactile touch controls.

---

## Current Project State

| Component | Location | Status | Purpose |
| :--- | :--- | :--- | :--- |
| **Flutter Mobile App** | [`lib/`](file:///home/ammar/Programs/project-zerotype/lib) | Active | 23-language onboarding (Single/Bilingual), open-ended multi-angle capture with early GPU pre-analysis, product-adaptive voice interview (Groq Whisper + Qwen + Bhashini NMT + Device Neural TTS), unified voice+visual descriptions, interactive SAM 2 cutout refinement, fair-price corridor, System 2 MCQ verification UI, and 1-tap ONDC publishing. |
| **Beckn Backend (BPP)** | [`beckn_backend/`](file:///home/ammar/Programs/project-zerotype/beckn_backend) | Live on Render | Always-on FastAPI ONDC Beckn Provider Platform (`/beckn/*`, `/api/v1/bpp/*`), Supabase PostgreSQL persistence, and dual Supabase Storage buckets (`raw-craft-images` vs `processed-craft-images`). |
| **AI Backend (GPU)** | [`ai_backend/`](file:///home/ammar/Programs/project-zerotype/ai_backend) | Ready for Kaggle Dual T4 | **System 1** (`cuda:0`): BiRefNet-HR FP16 matting, SAM 2.1 interactive Keep/Remove refinement (GrabCut fallback), deterministic polish, and $1200 \times 1200$ canvas rendering. **System 2** (`cuda:1` + `cuda:0`): Gemma 4 12B QAT catalog intelligence, SigLIP ONDC taxonomy grounding & duplicate search, archetype-adaptive `voice_prompts`, and seller verification MCQs. |

---

## Key Design Principles

- **Strict Modality Partitioning**: Camera handles visual ingestion, voice handles craft narrative/details, and tactile touch handles pricing tiers and stock quantities.
- **Offline & GPU Resilience**: Catalog creation, draft saving, and ONDC publishing work even when the optional Kaggle GPU server (`KAGGLE_URL`) is offline; missing studio cutouts sync automatically in the background once the GPU server is reconnected.
- **Raw vs. Processed Image Isolation**: Original smartphone captures are stored in `raw-craft-images` for in-app reference and never exposed on ONDC `on_search`; only AI-processed studio photos in `processed-craft-images` are published to buyer apps.
- **Distress-Selling Protection**: Statutory minimum-wage Floor, Fair, and Premium pricing tiers ensure artisans never accidentally list below cost.
