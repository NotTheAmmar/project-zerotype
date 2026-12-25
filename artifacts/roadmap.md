# BazaarSetu — Implementation Roadmap

---

## Completed

- **Core Mobile Workflow (`lib/`)**:
  - 23-language onboarding (`LanguageSelectionScreen`) with Single Language and Bilingual display modes.
  - Open-ended multi-angle camera/gallery capture (`CaptureScreen`) with isolate blur/luminance checks and auto-flash off.
  - Guided 4-step voice interview (`VoiceScreen`) with Groq `whisper-large-v3-turbo` STT, Qwen structuring, Bhashini NMT translation, and Device Neural TTS readback.
  - Statutory Floor/Fair/Premium pricing corridor (`PricingCorridor`, `PricingController`) + tactile stock presets and custom dialogs.
  - Manual edit form, conversational AI voice edits (`CatalogController.applyVoiceUpdate`), and full localized string/TTS coverage.
  - Capture-time early System 1 + System 2 trigger (`CaptureController.startEarlyAnalysis`) paired with a **Product-Adaptive Voice Interview (`VoiceScreen`)**: adapts Step 1–4 prompts via System 2 `voice_prompts` + Bhashini NMT and switches Step 4 manual inputs to product-specific chips (saree length/care, pickle weight/shelf life, footwear/apparel sizes, vessel capacity), falling back to the standard 4-step script offline and reusing precomputed media in `ProcessingScreen`.
  - **Interactive SAM 2 Tap Refinement UI (`Sam2RefinementSheet`)**: Refine Studio cutouts on draft listings using Keep (`+`) / Remove (`-`) pins, Undo, Reset to Automatic BiRefNet Cutout, and Render/Supabase persistence.
  - Unified rich description synthesis (`synthesizeRichDescription`) combining artisan voice narrative with System 2 visual attributes across chosen languages and syncing updates + certification seal clears to Supabase.
  - System 2 UI integration (`System2IntelligenceSection`): live progress banner, duplicate alert, certification seal & technique pills, and verification MCQs.
  - Background sync (`CatalogController.syncPendingWithBackendAndKaggle`) for offline drafts and deferred Kaggle studio cutouts.
  - Artisan seller profile & onboarding UI (`SellerProfile`, `SellerProfileController`, `SellerProfileScreen`) persisting locally and posting to `/api/v1/bpp/sellers`.
  - Interactive SAM 2 tap-refinement UI (`Sam2RefineSheet` launched from `CatalogScreen` studio preview) wired to `POST /v1/jobs/{job_id}/refine`.
  - Product-adaptive voice interview support (`VoiceController`, `VoiceScreen`, early `CaptureController.ensurePendingCatalogId()` System 2 trigger + Bhashini NMT translation with fallback to the 4-step script when GPU is offline).
- **Always-On Beckn BPP Backend (`beckn_backend/`)**:
  - FastAPI ONDC BPP endpoints (`/beckn/search` -> async `/on_search`, plus protocol ACK handlers for `select`, `init`, `confirm`, `status`, `issue`).
  - Ed25519 + BLAKE2b-512 ONDC header signing/verification (`app/crypto.py`).
  - Supabase PostgreSQL + SQLite fallback + dual Supabase Storage buckets (`raw-craft-images` / `processed-craft-images`) with clean cascade deletion.
  - Render deployment config (`render.yaml`), UptimeRobot keep-alive support, and `scripts/reset_backend.py` CLI.
- **Dual-GPU AI Backend (`ai_backend/`)**:
  - **System 1**: Stages A–H pipeline (ingestion, quality gate, BiRefNet-HR FP16 matting, SAM 2.1 multi-pin Keep/Remove + GrabCut interactive refinement, deterministic polish with $\Delta E_{00} < 3.0$, $1200 \times 1200$ canvas rendering with contact shadow, fidelity verification).
  - **System 2**: Gemma 4 12B QAT structured inference (`cuda:1`), SigLIP encoder (`cuda:0`), ONDC taxonomy grounding (`RET12`/`RET16` -> `RET15`), duplicate visual search, high-res label escalation, verification MCQs, and archetype-adaptive `voice_prompts`.
- **Engineering & CI/CD**:
  - Automated CI for Flutter, `beckn_backend`, and `ai_backend` offline tests, CodeQL scanning, Dependabot, and SemVer APK release pipeline.

---

## Next / In Progress

- **Order Lifecycle Implementation (Phase 3)**: Implement full async `on_select`, `on_init`, `on_confirm` (atomic inventory decrement + logistics waybill QR), `on_status`, and `on_issue` callbacks in `beckn_backend/app/routes/beckn_routes.py`.
- **Artisan Seller Profiles & KYC**: Wire the provisioned `sellers` PostgreSQL table (`beckn_backend/app/db.py`) to an in-app artisan profile/onboarding flow instead of default cluster metadata.
- **Live ONDC Staging Registry Certification**: Enable `ENFORCE_INBOUND_AUTH = True` in `beckn_routes.py` after registering Ed25519 keys with the ONDC Pre-Production Registry.
