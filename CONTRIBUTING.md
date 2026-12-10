# Contributing to BazaarSetu (Project ZeroType)

Thank you for contributing to **BazaarSetu** (बाज़ारसेतु)! Our mission is to bridge Indian artisans and local sellers into the Open Network for Digital Commerce (ONDC) using voice, computer vision, and zero-typing tactile mobile interfaces.

---

## Branching Model & Protected `main`

1. **Direct pushes to `main` are restricted.**
2. Develop all changes on a dedicated feature, fix, or chore branch.
3. Submit changes as a **Pull Request (PR)** against `main`.
4. Automated CI (`flutter-ci`, `beckn-backend-ci`, `ai-backend-ci`) must pass before merging.

### Branch Naming Conventions
- `feat/<short-description>`: New features or capabilities (e.g., `feat/audio-readback`)
- `fix/<issue-description>`: Bug fixes or error resolution (e.g., `fix/voice-timer-leak`)
- `chore/<task-name>`: Cleanup, tooling, CI/CD, or documentation (e.g., `chore/repo-cleanup-and-docs`)

---

## Development Workflow

### 1. Create a Branch
```bash
git checkout main
git pull origin main
git checkout -b feat/your-feature-name
```

### 2. Run Local Checks & Tests
Before committing, verify all components affected by your changes:

```bash
# Flutter app
flutter analyze
flutter test

# Always-on ONDC Beckn Backend
cd beckn_backend
python -m py_compile main.py generate_keys.py app/*.py app/routes/*.py scripts/*.py
PYTHONPATH=. pytest tests/ -v

# AI Backend (offline tests)
cd ../ai_backend
python -m py_compile config.py api/*.py core/*.py pipeline/*.py system2/*.py kaggle/*.py eval/*.py
PYTHONPATH=. pytest eval/test_product_master_security.py eval/test_system2_engine.py eval/test_system2_eval.py eval/test_system2_steps5_6.py -v
```

### 3. Commit with Conventional Messages
```bash
git add -A
git commit -m "feat(voice): add Gujarati spoken category anchor"
```

### 4. Push & Open a Pull Request
```bash
git push -u origin feat/your-feature-name
```
Open a Pull Request on GitHub using `.github/pull_request_template.md`.

---

## Security & Living Documentation
- **Never commit `.env`, API keys, database files (`*.db`), or model weights.**
- Keep CI/release secrets in GitHub Repository Secrets (`APP_ENV`, `RENDER_DEPLOY_HOOK_URL`).
- Update relevant files in [`artifacts/`](file:///home/ammar/Programs/project-zerotype/artifacts) whenever architecture, setup steps, or conventions change (see [`AGENTS.md`](file:///home/ammar/Programs/project-zerotype/AGENTS.md)).
