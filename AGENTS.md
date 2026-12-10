# AGENTS.md

## Project Context

This repo keeps its working context in `artifacts/`. That folder is for the
human maintainer as much as for you — it's how both of us track project state
across sessions, not agent scratch space.

Before starting any non-trivial task, read whichever of these exist in
`artifacts/` (not every project will have all of them):

- `overview.md` — what the project is, current state, in plain terms
- `architecture.md` — how the system fits together
- `roadmap.md` — the implementation plan, what's done, what's next
- `setup.md` — how to install/run/deploy this project

Don't ask the user for context that's already written down in `artifacts/` —
read first, ask only what's genuinely missing.

## Keeping Artifacts Current

`artifacts/` is living documentation, not a changelog.

- After any change that affects architecture, decisions, setup steps, or
  project state: update the relevant existing file. Prefer editing over
  creating a new one — check whether an existing file already covers the
  topic before adding a new one next to it.
- Only create a new `.md` file when the topic genuinely isn't covered
  elsewhere. Use clear, lowercase, hyphenated names (`voice-pipeline.md`, not
  `Voice_Pipeline_Notes_v2.md`).
- If something you read in `artifacts/` turns out to contradict the code,
  fix the file — don't leave it stale, and flag it to the user if the
  mismatch is significant.
- Raw data, scratch notebooks, or temp output don't belong mixed into the
  documentation files in `artifacts/`. Keep them in a clearly separate
  subfolder (`artifacts/data/`, `artifacts/scratch/`) and gitignore that
  subfolder if it isn't meant to be versioned.
- If the project has genuinely independent subsystems (e.g. a Flutter app, a
  backend, and a separate pipeline, each with its own conventions), prefer a
  nested `artifacts/<subsystem>/` with its own `AGENTS.md` over stretching
  one root file to cover all of them. Only split if the conventions actually
  differ — don't split by default.
- If the project will see real releases, keep `artifacts/changelog.md` —
  what shipped, when, and why — rather than reconstructing it from git log
  later.

## Code Comments & Conventions

- Every function/method gets a doc comment above it (`///` for Dart/Rust,
  docstrings for Python, etc.) covering what it does, its parameters, return
  value, and any non-obvious behavior or edge cases. Don't just restate the
  signature in English — `/// Returns the full name` above `String
  fullName()` is noise. If there's genuinely nothing non-obvious to say,
  write a short one-liner on intent rather than skipping it entirely.
- Inline comments explain **why**, not what. The code already shows what it
  does; a comment that just narrates it in English should be deleted, not
  written. Reach for an inline comment when: a workaround exists because of
  an external constraint or bug, a non-obvious decision was made for a
  specific reason, or an "obvious" alternative was tried and rejected —
  cases where future-you would otherwise waste time rediscovering it.
- Name things for what they represent, not their type or an abbreviation
  (`userCount`, not `uc` or `countInt`). A good name should make a comment
  unnecessary, not need one to explain it.
- Keep functions small and single-purpose. If a function needs an internal
  comment to mark off "sections" inside it, that's usually a sign it should
  be split into smaller functions instead.
- No magic numbers or strings — name them as constants.
- Prefer early returns over deep nesting; handle errors explicitly rather
  than swallowing them silently.
- Follow the idioms of the language/stack in use (Dart/Flutter style guide,
  Rust + clippy conventions, etc.) rather than carrying over habits from a
  different language.
- Don't leave commented-out code "just in case" — delete it, git history
  keeps it if it's ever needed again.

## Environment & Dependencies

- If you introduce a new required environment variable, add it to
  `.env.example` at the repo root with a placeholder value — never commit
  the real `.env` or real secrets.
- Lockfiles: commit `pubspec.lock` for Flutter **apps** (not for packages or
  plugins meant to be consumed by others). Commit `Cargo.lock` for Rust
  **binaries** (not for libraries/crates meant to be published or reused).
  When in doubt about which this project is, check `overview.md` or ask.

## Git Workflow

- Commit locally after each logical unit of work (a feature, a fix, a
  refactor) with a clear conventional message (`feat:`, `fix:`, `refactor:`,
  `docs:`, `chore:`).
- **Never run `git push`.** Local commits only, unless the user explicitly
  asks to push in that session.
- Never force-push or rewrite history, and don't amend a commit that isn't
  the most recent local, unpushed one.
- Before committing, check whether `.gitignore` still matches what changed:
  - New build/cache output for whatever stack is in play is ignored
    (`build/`, `.dart_tool/` for Flutter; `target/` for Rust; `__pycache__/`,
    `.venv/` for Python; `node_modules/` for JS — add the stack's own as
    needed).
  - `.env` and any real secrets/keys/credentials are ignored and were never
    staged.
  - Any `artifacts/data/` or `artifacts/scratch/` content that shouldn't be
    versioned is ignored.
  - Don't un-ignore something without being asked, and don't commit anything
    already ignored.

## Tests

- If the project has a test suite, run it before committing changes that
  touch the code it covers (`flutter test`, `cargo test`, `pytest`, etc. —
  use whatever the project already uses; check `artifacts/setup.md` first
  rather than guessing the command).
- When adding functionality or fixing a bug, add or update a test for it
  where the project already has a pattern to extend. Don't introduce a new
  test framework unasked.
- If a test fails, fix the cause. Don't comment it out or skip it to get a
  commit through.

## Cleanup

Before committing:

- Remove debug prints, dead code, commented-out blocks, and unused imports
  introduced during the task.
- Delete temp/scratch files you created that aren't meant to persist.
- Run the stack's formatter/linter if the project uses one (`flutter format`
  + `flutter analyze`, `cargo fmt` + `cargo clippy`, etc.) before committing.

## When Unsure

If `artifacts/` conflicts with what the code actually does, or a convention
above doesn't fit this particular project, say so and ask — don't guess
silently.
