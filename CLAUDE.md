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
12. Emulator / real-email testing: always use **zinchi2604@gmail.com** for the TEST account (Allen reads the codes). When a second address is needed (e.g. email change), use a plus address of it, e.g. zinchi2604+fa2@gmail.com (same inbox). **Keep this one TEST account for the whole project** (Allen, 2026-12-18): it stays signed in on the emulator, its name stays TEST, and its data may be cleared or changed with database commands between tests. Delete it (and its photos) only when the app is finished. Any extra account made for a test (a fresh sign-up, email change, account deletion) uses a plus address and is deleted right after that test. **One exception, the permanent test admin** (Allen, 2026-12-21): zinchi2604+admin@gmail.com, for the Web Admin; keep it until the app is finished.

## Remember: activity scores (MET) for the coach
Planned, **not built yet** (Allen, 2026-12-21). Asked about jumping rope, the coach wrongly gave the times of our own workouts, because it only has MET 3.0 (bodyweight) and 3.5 (dumbbell).
- MET = how hard an activity is compared with sitting still (1). Cardio and weightlifting use the same formula: kcal = MET × kg × hours (SPEC 6b, formulas 7 and 9); only the MET changes.
- Source of every MET: 2024 Adult Compendium of Physical Activities (https://pacompendium.com). Look each one up there, never guess, and save its code beside it.
- **Jumping rope = MET 11.0, code 02068** ("Rope skipping exercise, general"). Not 02069 (9.0): that is the Digi-Jump machine, not a normal rope. Check: 350 kcal at 70 kg = 350 ÷ (11 × 70) = 0.45 h ≈ 27 min.
- **Not only jumping rope** (Allen, 2026-12-21): that was just the example that showed the problem. More activities will be considered (ideas: walking, jogging, running, cycling, swimming, basketball, badminton, dancing, stairs); Allen decides the final list, and their METs still have to be looked up.
- Plan: a small table of these activities; the Edge Function does the math, never Gemini; an activity not in the table = the coach says it has no number for it; the coach names its source only when asked. For the coach's answers only, not for workout logs or reports.
