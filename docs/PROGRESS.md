# FitAssist — Progress

Legend: ☐ not started · ◐ in progress · ☑ done and tested

## Step 1 — Database and seed data
| Part | Status | Date | Tested |
|---|---|---|---|
| 1.1 Repo skeleton (Flutter project, docs, .gitignore) | ☑ | 2026-12-17 | Default app runs on emulator (API 37); git status shows no secret files |
| 1.2 Connect Supabase (CLI, SMTP, email code, password length 8) | ☑ | 2026-12-17 | CLI linked, empty migration pushed; 7-char password refused; sign-up email from FitAssist with 6-digit code arrived and verified; TEST user deleted |
| 1.3 Users and roles (profiles, body_weights, is_admin, avatars) | ☑ | 2026-12-17 | 17 of 17 checks pass (supabase/tests/1_3_users_and_roles.sql): under-18 rejected, no self-admin, users see only own data, admin sees all, delete removes everything |
| 1.4 Name split, BMI helper, pain areas and allergies | ☑ | 2026-12-17 | 22 of 22 checks pass (supabase/tests/1_4_names_bmi_pain_allergies.sql); 1.3 checks still 17 of 17 |
| 1.5 Foods (FCT import, 1,542 rows) + foods to avoid for typed allergies | ☑ | 2026-12-17 | 26 of 26 checks pass (supabase/tests/1_5_foods.sql): 1,542 foods, 17 groups, A001 matches its file, "-" saved empty, users read only, admin edits, foods to avoid only on typed allergies and own rows; loading foods twice still gives 1,542; 1.3 still 17 of 17, 1.4 still 22 of 22 |
| 1.6 Workouts library (12 routines) | ☑ | 2026-12-17 | 28 of 28 checks pass (supabase/tests/1_6_workouts.sql): 54 exercises (33 bodyweight, 21 dumbbell), 12 routines, lines per routine match the PDF (134), spot checks match, Plank/Superman in seconds, no dumbbell exercise in a bodyweight routine, users read only, admin edits, pain rules table empty; loading twice gives no copies; 1.3 17/17, 1.4 22/22, 1.5 26/26 still pass |
| 1.7 Dishes | ☐ | | Skipped for now: waiting for the dish list (tables come with the list) |
| 1.8 Logs and daily targets | ☑ | 2026-12-17 | 37 of 37 checks pass (incl. rice cups: A020 1 cup = 155.04 g = 200 kcal) (supabase/tests/1_8_logs_and_targets.sql): SPEC worked example gives 2,046 kcal / P 112 / F 57 / C 272; same-day changes update today only; no deficit under BMI 18.5; never below BMR; food log math and snapshots; one workout per day; 3-hour cap; routine position; own rows only, admin reads; account delete removes all. 1.3 17/17, 1.4 22/22, 1.5 26/26, 1.6 28/28 still pass |
| 1.9 Security check (SQL tests) | ☑ | 2026-12-17 | 19 of 19 checks pass (supabase/tests/1_9_security.sql): RLS and a rule on all 18 tables; public has no table, column or function access; only 5 functions for signed-in users; another user cannot read, change or delete anyone's data in any of the 9 personal tables; no self-admin; admin reads all; account delete removes everything; photo folder private. Secret scan of files and history: clean. Supabase advisor: only the 2 intended warnings. All 149 checks pass via tools/run_checks.ps1 |

## Step 2 — Android app
Next: **2.4**. Each part: build, test on the emulator, update this file, commit, ask before push.

| Part | Status | Date | Tested |
|---|---|---|---|
| 2.1 App setup (packages, theme from mockup colors, folders, Supabase connection via git-ignored config) | ☑ | 2026-12-17 | Emulator (API 37): app "FitAssist" opens in mockup colors with Inter font; server check says "connected, data protected" (signed-out request for a food is refused). Web admin builds and opens its own start screen. 5 of 5 app tests pass; analyzer: no issues; all 149 database checks, secret scan and advisor pass (tools/run_checks.ps1); env/dev.json not tracked by git. **Colors redone 2026-12-17** for the new mockup `fitassist_mobile_app_updated.html` (Aurora: black, violet, steel blue, mint; no yellow): emulator shows the mint→lavender title fade; shared GradientButton and GradientText added; 7 of 7 app tests pass; all checks still pass |
| 2.2 Sign up / sign in / 6-digit email code / log out | ☑ | 2026-12-17 | Emulator with a TEST account (real email): sign up saved first/last name and contact 09000000000 to the profile; real 6-digit code confirmed the email; still signed in after closing the app; Log Out → Welcome; wrong password refused; log in works; admin blocked on reopen and on log in; forgot password: wrong code refused (found and fixed a crash here), right code → new password → old password refused, new one works. TEST account deleted (0 left). 36 of 36 app tests pass (password must be Strong: all 5 rules, changed after 2.2 was first done; Good is refused on the emulator, Strong turns green; contact number, form checks, every screen flow, wrong-code crash); analyzer clean |
| 2.3 PIN (set, ask on open and after 5+ min away, forgot PIN by email code) | ☑ | 2026-12-17 | Emulator with a TEST account (real email): sign up asks no PIN, Home shows the "Set up your PIN" card; PIN typed twice and saved, card gone; closing and reopening asks the PIN (no Back, no Log out); wrong PIN says so, right PIN → Home; 5th wrong → grayed keypad with 0:30 countdown, still there after reopening the app; buttons no longer jump when the wait ends (found and fixed: a tap on Unlock landed on Forgot PIN); log out + log in with password → PIN asked; Forgot PIN (also during a wait) → real 6-digit email code → Set a New PIN → Home. 72 of 72 app tests pass (36 new: every wrong-PIN step, waits, lock, clock change, phone restart, 5-min away, other account, hash test value); analyzer clean. Loading screen plain black (checked on the emulator). TEST account deleted (0 left) |
| 2.4 Onboarding (all inputs, live BMI, saves profile, weight, pain areas, allergies, foods to avoid) + app's "today in the Philippines" helper with its test (moved from 2.1; first used by the 18+ birthdate check) | ☐ | | |
| 2.5 Home and Profile & Settings (photo upload, edits) | ☐ | | |
| 2.6 Workouts (today's routine, one set per screen, 30 s rest timer, complete, calendar) | ☐ | | |
| 2.7 Meals (food search, grams / rice cups, edit/delete, chart card, daily targets) | ☐ | | |
| 2.8 Reports and PDF | ☐ | | |
| 2.9 AI coach (Edge Function + Gemini; key in Supabase secrets only) | ☐ | | |
| 2.10 Delete account (Edge Function; also removes photos) | ☐ | | |

Open questions to ask when reaching the part: rest-day rule and pre-filled reps for a range (2.6).

## Step 3 — Web Admin
☐ Not started

## Notes
- Supabase CLI 3.6.0 installed at `C:\Users\Allen\tools\supabase` (on user PATH). Project ref: `xzocmdhdqztpzfttomyb` (Singapore). Push with `supabase db push --remote`.
- SMTP: FitAssist Gmail with an app password (dashboard only). Gmail error 535 means a wrong username or app password.
- Android build needs NDK 28.2.13676358 (installed via Android Studio SDK Manager).
- Run a check file: `supabase db query --remote --yes -o table -f supabase/tests/<file>.sql` (uses pretend users and deletes them).
- Supabase safety checker (advisor) gives 2 intended warnings: signed-in users can call `is_admin()` (only answers "am I an admin?" for the caller; the Web Admin login uses it) and `ensure_daily_target()` (only makes the caller's own target).
- Run every check at once: `powershell -ExecutionPolicy Bypass -File tools\run_checks.ps1` (database checks, secret scan, Supabase advisor). Run it before each push.
- New tables and functions start with no public access (default privileges, step 1.9); grant access on purpose in each migration.
- Account deletion must also delete the user's photos in the avatars folder (delete-account Edge Function, Step 2).
- "None" for pain areas = the user picks no pain areas (no "none" row is saved).
- Foods to avoid (for typed "Others" allergies) are in table `user_avoided_foods` (step 1.5).
- Run the app: `flutter run --dart-define-from-file=env/dev.json` (VS Code: pick "FitAssist (Android)" or "FitAssist Admin (Web)" in `.vscode/launch.json`; Android Studio: put `--dart-define-from-file=env/dev.json` in the run setting's "Additional run args"). `env/dev.json` holds the Supabase address and the **publishable (public)** key only; it is git-ignored. New computer: copy `env/example.json` to `env/dev.json` and fill it in (key: Supabase dashboard → Project Settings → API Keys → publishable key).
- App packages so far (2.1): supabase_flutter, flutter_riverpod, go_router, intl. Charts, PDF, sharing, PIN storage and photo picker are added in the part that uses them. Inter font is inside the app (`assets/fonts/inter`, 5 weights, OFL license). Dark theme only.
- Mockup file is now `C:\Users\Allen\Downloads\FitAssist UI\fitassist_mobile_app_updated.html` (the old `fitassist_mobile_app.html` was removed). Colors live in `lib/core/theme/app_colors.dart`. Main buttons: use `GradientButton`; big titles: `GradientText` (both in `lib/core/widgets/`). Mockup extras: white progress bars, black-and-white checkboxes, white pill for the chosen bottom-nav item (already in the theme).
- Sign-in (2.2): all screens use `AuthRepository` (`lib/features/auth/domain/auth_repository.dart`); the real one is `SupabaseAuthRepository`, tests use `test/fake_auth_repository.dart`. The screen map (`lib/core/router/app_router.dart`) moves between Welcome, sign-in screens, New Password and Home by itself when sign-in changes. After sign-in the app shows a temporary Home (`lib/core/widgets/temporary_home_screen.dart`) until 2.3–2.5.
- Supabase email templates (dashboard → Authentication → Emails): "Confirm signup" and "Reset password" both show the 6-digit code (`{{ .Token }}`). Supabase allows one email per minute per address; the app's "Resend code" waits 60 s.
- Password must be **Strong** (all 5 rules), in the app and on the server: Supabase dashboard password requirements = "Lowercase, uppercase letters, digits and symbols" (set 2026-12-17; checked: the server refuses abcdefG1 and abcdefgh with weak_password, no account made). "Special" means only Supabase's symbol list (`PasswordCheck.specialCharacters`), so a space, ñ or ₱ does not count.
- Admins are blocked on the phone app (checked with `is_admin()` after every sign-in and when the app opens).
- Android loading screen is plain black with no icon (2026-12-17; `android/app/src/main/res`, incl. `values-v31` for Android 12+). Add the icon there once FitAssist has its own icon.
- Re-import foods: `dart run tools/import_fct.dart "C:\Users\Allen\Downloads\foods"`, then `supabase db query --remote --yes -f supabase/seed/foods.sql` (updates by FCT id, no copies).
- Carbohydrate = total (decided 2026-12-17). Missing FNRI values ("-") are stored empty, not 0.
- Workouts: `supabase/seed/workouts.sql` holds the coach's 12 routines (copied by hand from `Workout-Alternatives-FitAssist.pdf`). Load with `supabase db query --remote --yes -f supabase/seed/workouts.sql`.
- `pain_rules` table exists but is empty until our team writes the rules. Exercise replacements, pictures and instructions are still pending.
- Daily targets: the app calls `ensure_daily_target()` when it opens. Dish logs (with step 1.7) are not in the food log yet. Rice cups: only A020 (1 cup = 200 kcal = 155.04 g, team number pending dietitian).
- PIN (2.3): `PinLock` (`lib/features/auth/domain/pin_lock.dart`) holds the rules and decides when the PIN is asked; the screen map sends the user to Enter PIN when `needsPin`. Saved in the phone's locked storage (flutter_secure_storage, `SecurePinStore`) as a PBKDF2 hash with a random salt, never the digits. Waits use Android's "time since turned on" counter and restart count (`MainActivity.kt`, channel `fitassist/device_clock`), never the clock. Tests use `test/fake_pin.dart`.
- Supabase "Magic Link" email template (dashboard → Authentication → Emails) shows the 6-digit code (`{{ .Token }}`) for Forgot PIN (set 2026-12-17). Same one-email-per-minute limit: "Too many emails" right after another email is normal.
- Packages added in 2.3: flutter_secure_storage, crypto.
