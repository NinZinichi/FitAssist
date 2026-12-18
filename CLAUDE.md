# FitAssist

Capstone project (STI College Muñoz-EDSA): an Android fitness app with a Flutter Web Admin.
Users pick a fitness level and follow coach-made routines, log food from the FNRI Philippine Food Composition Table, see reports, and ask an AI coach (Gemini + RAG).

**Full spec:** [docs/SPEC.md](docs/SPEC.md) · **Progress:** [docs/PROGRESS.md](docs/PROGRESS.md). Read SPEC.md before changing features. SPEC.md wins over the old proposal PDF.

## Stack
- Flutter 3.50.3 (stable) · Dart 3.14.3. One codebase: Android = user app, Web = Admin (`kIsWeb` + role check).
- Supabase: Auth, PostgreSQL, Storage, Edge Functions (Deno/TypeScript).
- Gemini API with RAG for the AI coach only, called **only** from Edge Functions.
- State: Riverpod · Routing: go_router · Charts: fl_chart · PDF: pdf + printing / share_plus · PIN: flutter_secure_storage.

## Folders
- `lib/core/` theme, Supabase client, router, shared widgets and utils
- `lib/features/<feature>/` user app (auth, onboarding, profile, workout, nutrition, reports, coach), each with `data/`, `domain/`, `presentation/`
- `lib/admin/<feature>/` web admin
- `supabase/migrations/` every DB change · `supabase/seed/` seed data · `supabase/functions/` Edge Functions · `supabase/tests/` SQL security tests
- `tools/` one-off scripts (e.g., FCT import)
- `docs/` SPEC.md, PROGRESS.md

## Hard rules
1. RLS on every table. Users see only their own rows and can never change their own role.
2. No secrets in the app or the repo (Gemini key, service role key, SMTP password). They live in Supabase secrets/dashboard or a git-ignored `.env`.
3. Logs and daily targets store values as of that day (snapshots); later edits never change history.
4. Dates for logs use the local Philippine date (Asia/Manila).
5. Every DB change is a migration file in `supabase/migrations/`. Push with `supabase db push --remote` (cloud project; no local Docker stack).
6. No invented data. Pending items stay empty or are clearly named TEST and removed after testing.
7. The HTML mockup is for colors and layout only; SPEC.md decides features.
8. Work in small steps; test each, update PROGRESS.md, then commit. **Ask before every `git push`.**
9. Gemini free tier: made-up test data only.
10. All health math (BMI, BMR, TDEE, targets, macros, food per-100 g scaling, MET calories) must follow the formulas table in SPEC.md section 6b exactly.
11. Explain things to Allen in plain words, without jargon.
12. Emulator / real-email testing: always use **zinchi2604@gmail.com** for the TEST account (Allen reads the codes). When a second address is needed (e.g. email change), use a plus address of it, e.g. zinchi2604+fa2@gmail.com (same inbox). **Keep this one TEST account for the whole project** (Allen, 2026-12-18): it stays signed in on the emulator, its name stays TEST, and its data may be cleared or changed with database commands between tests. Delete it (and its photos) only when the app is finished. Any extra account made for a test (a fresh sign-up, email change, account deletion) uses a plus address and is deleted right after that test.
