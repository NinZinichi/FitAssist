# FitAssist — Progress

Legend: ☐ not started · ◐ in progress · ☑ done and tested

## Step 1 — Database and seed data
| Part | Status | Date | Tested |
|---|---|---|---|
| 1.1 Repo skeleton (Flutter project, docs, .gitignore) | ☑ | 2026-12-17 | Default app runs on emulator (API 37); git status shows no secret files |
| 1.2 Connect Supabase (CLI, SMTP, email code, password length 8) | ☑ | 2026-12-17 | CLI linked, empty migration pushed; 7-char password refused; sign-up email from FitAssist with 6-digit code arrived and verified; TEST user deleted |
| 1.3 Users and roles (profiles, body_weights, is_admin, avatars) | ☐ | | |
| 1.4 Pain areas and allergies | ☐ | | |
| 1.5 Foods (FCT import, 1,542 rows) | ☐ | | |
| 1.6 Workouts library (12 routines) | ☐ | | |
| 1.7 Dishes | ☐ | | |
| 1.8 Logs and daily targets | ☐ | | |
| 1.9 Security check (SQL tests) | ☐ | | |

## Step 2 — Android app
☐ Not started

## Step 3 — Web Admin
☐ Not started

## Notes
- Supabase CLI 3.6.0 installed at `C:\Users\Allen\tools\supabase` (on user PATH). Project ref: `xzocmdhdqztpzfttomyb` (Singapore). Push with `supabase db push --remote`.
- SMTP: FitAssist Gmail with an app password (dashboard only). Gmail error 535 means a wrong username or app password.
- Android build needs NDK 28.2.13676358 (installed via Android Studio SDK Manager).
