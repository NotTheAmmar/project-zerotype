# Project ZeroType: BazaarSetu Technical Specification

> **Project Name:** Project ZeroType  
> **Brand Name:** BazaarSetu / बाज़ारसेतु  
> **Target Network:** Open Network for Digital Commerce (ONDC) v1.2.0 (`ONDC:RET12` / `ONDC:RET16` / `ONDC:RET10`)  
> **Stack:** Flutter 3.x (Dart 3.x) + FastAPI `beckn_backend` + Dual-GPU `ai_backend`  
> **Pattern:** MVC (Model–View–Controller) with Provider State Management  

---

## 1. System Philosophy: Strict Modality Partitioning

Project ZeroType removes typing and literacy barriers for rural Indian artisans by partitioning catalog creation into Camera, Voice, and Tactile Touch steps while keeping backend Supabase + ONDC persistence independent of temporary GPU hardware.

```
┌──────────────────────────────────────────────────────────────────────┐
│                         Screen Architecture                          │
│                                                                      │
│  LanguageSelection ──> ExploreScreen ──> CaptureScreen               │
│  (23 Langs / 1 or 2)   (Hub + Sync)      (Open-ended + Auto-Flash Off)│
│                                                    │                 │
│                                                    ▼                 │
│  CatalogScreen     <── ProcessingScreen <── VoiceScreen              │
│  (Tactile Corridor)    (BPP + AI GPU)       (4-Step Guided Interview)│
└──────────────────────────────────────────────────────────────────────┘
```

---

## 2. Backend Separation, Dual Buckets & Offline Resilience

| Component | Location | URL Source (`AppConstants`) | Role |
| :--- | :--- | :--- | :--- |
| **Persistent Beckn Backend** | `beckn_backend/` | `bppBackendUrl` (`BPP_BACKEND_URL` -> Render) | Always-on ONDC `/beckn/*` webhooks, Supabase Postgres catalog storage, and raw/processed image storage (`/api/v1/bpp/*`). Never overridden by temporary Kaggle URLs. |
| **Optional AI Backend** | `ai_backend/` | `kaggleUrl` (`KAGGLE_URL` / in-app GPU modal) | Temporary Kaggle Dual-T4 server hosting **System 1** (BiRefNet-HR + SAM 2 studio processing) and **System 2** (Gemma 4 12B QAT + SigLIP catalog intelligence). Status indicated by the green/red `Icons.sensors_rounded` button on `ExploreScreen`. |

- **Dual Supabase Storage Buckets**:
  - `raw-craft-images`: Stores `<catalog_id>_raw.<ext>` and `raw_gallery_*` (always uploaded directly via `beckn_backend` when online; displayed in-app only, **never** included in ONDC `on_search`).
  - `processed-craft-images`: Stores `<catalog_id>_studio.<ext>` and processed gallery angles (`gallery_*`), which are exposed in `beckn_backend/app/ondc_mapper.py`.
- **Offline Kaggle Fallback & Deferred Background Sync**:
  - When Kaggle is offline, `isKaggleHealthy()` fails fast (4s timeout) and catalog creation/publish proceeds cleanly via Render with `studioImagePath = null`.
  - When Kaggle later comes online, `CatalogController.syncPendingWithBackendAndKaggle()` automatically processes pending raw and gallery photos in the background, saves permanent URLs to `processed-craft-images`, and updates Supabase + ONDC.
- **Storage Cleanup on Delete & Test Reset**:
  - `DELETE /api/v1/bpp/listings/{catalog_id}` deletes the PostgreSQL/SQLite row **and** removes associated objects from both `raw-craft-images` and `processed-craft-images` buckets (plus local `uploads/`).
  - `beckn_backend/scripts/reset_backend.py` clears remote Render in-memory cache, Supabase PostgreSQL tables, SQLite, and both Supabase Storage buckets.

---

## 3. AI Backend Subsystems (`ai_backend/`)

1. **System 1 — Product Image Intelligence (`pipeline/`)**:
   - Stages A–H: non-destructive Product Master ingestion (`core/product_master.py`), blur/exposure/framing quality gate, BiRefNet-HR FP16 matting (`cuda:0`), SAM 2 tap refinement fallback, deterministic color-preserving polish ($\Delta E_{00} < 3.0$), $1200 \times 1200$ canvas + contact shadow rendering, and automated fidelity gate.
2. **System 2 — Visual Catalog Intelligence (`system2/`)**:
   - Auto-triggered on `ai_backend` after System 1 completes (`SYSTEM2_AUTO_TRIGGER=1`) and polled by `LiveApiService`.
   - Extracts identity, ONDC taxonomy (`domain_code`, `category`, `subcategory`), materials, craft techniques, certification seals (`Silk Mark`, `Handloom Mark`, `GI Tag`, `FSSAI`), duplicate matches (`SigLIPEncoder` + `VisualDuplicateIndex`), and verification MCQs (`System2IntelligenceSection`).

---

## 4. Key Screens & Controls

1. **`LanguageSelectionScreen` (`/language-selection`)**:
   - All 23 Bhashini languages (`hi`, `en`, `mr`, `gu`, `bn`, `ta`, `te`, `kn`, `ml`, `or`, `pa`, `as`, `ur`, `brx`, `doi`, `ks`, `kok`, `mai`, `mni`, `ne`, `sa`, `sat`, `sd`).
   - User picks **Single Language** or **Bilingual (2 languages)**.
2. **`ExploreScreen` (`/`)**:
   - Compact AppBar (`BazaarSetu`, green/red GPU settings icon, selected-language pill, `Add` button).
   - Search bar with Whisper voice search.
   - Craft grid, Quick View modal with localized Craft Story Device Neural TTS playback, and pull-to-refresh / network sync.
3. **`CaptureScreen` (`/capture`)**:
   - Open-ended multi-photo tray (`Main #1`, `#2`, ...) at `ResolutionPreset.medium` with downscaled (200px width) isolate quality checks.
   - Strict shutter/quality timeouts and `try/finally` state cleanup so shutter never hangs; hardware flash automatically turns off on Next, Back, Pop, Retake, Dispose, or App background.
   - Moving to `VoiceScreen` triggers `CaptureController.startEarlyAnalysis()` to upload the primary raw photo, run Kaggle BiRefNet cutout generation, and poll System 2 asynchronously.
4. **`VoiceScreen` (`/voice`)**:
   - Product-adaptive 4-step guided voice interview + Step 4 manual input / category spec chips (`food_pack`, `saree_length`, `footwear_sizes`, `apparel_sizes`, `vessel_capacity`), adapting dynamically when System 2 `voice_prompts` finish without interrupting recorded clips.
   - Spoken questions in the user's selected language via Bhashini NMT + Device Neural TTS (`FlutterTts`), transcribed via Groq `whisper-large-v3-turbo` in sorted step order (`orderedStepAudioPaths`).
5. **`ProcessingScreen` (`/processing`)**:
   - Fully localized progress headlines, rotating tips, and draft fallback controls; reuses precomputed capture-time raw/studio/System 2 results to avoid duplicate GPU calls and synthesizes a unified voice+visual description.
6. **`CatalogScreen` (`/catalog`)**:
   - Localized UI respecting `AppStrings` & `BilingualText` in Single/Bilingual mode.
   - **Interactive SAM 2 Refinement (`Sam2RefinementSheet`)**: Accessible from `Refine Cutout` on draft hero/gallery images; supports Keep (`+`) / Remove (`-`) pins, Undo, Reset to Automatic Cutout, and persistent Render/Supabase saving.
   - **System 2 Intelligence Card**: Displays detected craft techniques, certification seals, duplicate warnings, and seller MCQ confirmation chips (re-synthesizing descriptions and syncing seal changes back to Supabase).
   - **3 Fair-Price Corridor Cards** (Floor, Recommended Fair, Premium) + Custom Price dialog + Tactile Stock chips + Custom Stock dialog.
   - Manual Edit form, AI Voice Edit sheet (synchronizing `localizedTitles` & `localizedDescriptions` across edited fields and active languages), Unlist/Delete dialogs, Network Info modal, and 1-tap `Publish to ONDC` with immediate confirmation dialog.
