# FitAssist — System Specification

Source of truth for features. Last updated: 2026-12-20 (step 2.8: Reports tab and PDF).
Status tags: **[PENDING]** waiting on someone else · **[LATER]** decided later · **[OPEN]** question not yet answered.

---

## 1. Scope
- **Android user app** (Flutter) and **Web Admin** (Flutter Web, same codebase; split by `kIsWeb` + role check).
- **Supabase**: Auth, PostgreSQL, Storage, Edge Functions.
- **Gemini with RAG** only for the AI coach, called through Edge Functions.
- Users are **18+ only**. Age brackets for reports/dashboard: **18–25** and **26+** (computed from birthdate).
- Build order: **1) database + seed data → 2) Android app → 3) Web Admin.** Commit after each tested step. Private GitHub repo; ask before pushing.
- Removed from the proposal: camera/photo meal analysis, fitness assessment, weekday scheduling, chat history.

## 2. Accounts
- Sign up/in with **email + password** (no username). Email verified with a **6-digit email code**.
- Password (changed 2026-12-17): only a **Strong** password is allowed. Strong = all 5 rules: **8+ characters**, a **lowercase** letter, an **uppercase** letter, a **number** and a **special** character. The strength bars turn green and say "Strong" only then; anything weaker is refused on sign-up, new password and change password with "Password must be Strong: meet every rule below". (Was: 8+ and 3 of 4 types.)
  - Supabase also enforces it on the server (Dashboard → Authentication → Sign In / Providers → Email: minimum length 8, password requirements = "Lowercase, uppercase letters, digits and symbols"), so a direct API call can't set a weaker password.
- **PIN**: 6 digits, asked on app open and after **5+ minutes in the background**. Stored encrypted on the phone (flutter_secure_storage, stored as a hash). The PIN is per device; after reinstall or a new phone the user logs in with email + password and sets a new PIN.
  - Forgot PIN: 6-digit email code → set new PIN. The code comes in Supabase's "Magic Link" email, whose template shows the code (`{{ .Token }}`).
  - The **admin also has a PIN**.
  - **When the PIN is set up** (decided 2026-12-17): not during sign up. The PIN is **required, but set later** in Profile & Settings → Security & PIN, or from the "Set up your PIN" card on Home. Until a PIN is set, Home shows that reminder card, and the app does not ask for a PIN. Set PIN = type 6 digits, then type them again to confirm.
  - **When the PIN is asked** (once this phone has the account's PIN): when the app opens, after 5+ minutes in the background, and also right after logging in with email + password.
  - The PIN belongs to one account on this phone. Logging out keeps it. If a **different** account logs in on this phone, the old PIN (and its wrong-PIN count) is removed and the new account sets its own.
  - The Enter PIN screen has **no Log out** link (decided 2026-12-17): only the keypad and "Forgot PIN?".
  - **Change PIN** (decided 2026-12-18): Security & PIN → type the current PIN (same wrong-PIN rule: waits and lock), then the new PIN twice.
- **Change password** (decided 2026-12-18): Account & Personal Info → current password + new password (Strong rule) + confirm. A wrong current password is refused ("Your current password is wrong.").
- **Change email** (decided 2026-12-18): Account & Personal Info → new email → 6-digit code. The email stays the old one until the code is typed. An email already used by another account is refused first (`email_is_taken()`). Supabase **"Secure email change" is on** (Allen, 2026-12-18): a code goes to **both** the new and the current address, and both are needed; either code may be typed first. The Supabase "Change email address" email template shows the code (`{{ .Token }}`), set in the dashboard. The profile's copy of the email follows by itself (database trigger).
- **Account deletion**: by the user or the admin, after confirmation. All of the user's data is removed (rows + profile photo). Done by an Edge Function (needs the service role, which never goes in the app).
- **Custom SMTP**: a separate FitAssist Gmail with an app password, set in the Supabase dashboard before testing sign-up.
- **Forgot password** (decided 2026-12-17): 6-digit email code → set a new password (same Strong rule). The Supabase "Reset password" email template shows the code (`{{ .Token }}`), set in the dashboard.
- **Wrong PIN** (decided 2026-12-17): tries 1–4 → "Wrong PIN", try again. 5th wrong → wait **30 seconds**; 6th → **1 minute**; 7th → **5 minutes**; then 1 last try, and the **8th** wrong PIN **locks** the PIN → 6-digit email code → set a new PIN (same as Forgot PIN). During a wait the keypad is grayed out with a countdown; "Forgot PIN?" still works during a wait (it needs the email code, so it is not guessing). The right PIN resets the count to 0. The count and wait are saved on the phone (closing the app does not reset them) and the wait does not use the phone's clock (changing the clock cannot skip it): it uses the phone's "time since it was turned on" counter. If the phone is **restarted during a wait, the wait starts over** (decided 2026-12-17). Logging in with email + password does **not** clear a lock or a wait (decided 2026-12-17): a locked PIN is unlocked only by the email code. Same for the admin.
- **Admin accounts on Android** (decided 2026-12-17): blocked. The phone app signs an admin out with "Admin accounts use the Web Admin, not the phone app." (also when a saved sign-in turns out to be an admin).
- [LATER] How the admin account is created (SQL vs. sign-up page).
- **Sign up** (decided 2026-12-17): first name, middle name (optional), last name, contact number, email, password + confirm. Contact number is **required**: Philippine mobile, 11 digits starting with 09, shown as 09XX-XXX-XXXX, saved as the 11 digits. Users stay signed in after closing the app until they log out.
- **Sign-up order** (decided 2026-12-18): Create Account (Step 1) â onboarding questions (Steps 2â6) â summary "Your Fitness Profile" (Step 7) â **Finish** â 6-digit email code â answers saved â Home. The account is made only when Finish is tapped (the code email is sent then); after the right code, every answer is saved in one go (`save_onboarding()`). Back works on every step (Step 2 â Create Account, still filled in; the code screen â the summary). The answers wait in the phone's locked storage (flutter_secure_storage) until saved, so closing the app halfway continues where the user stopped (or at the code screen after Finish); they are removed once saved, or when the user leaves sign-up (Back on Create Account asks first, or Log In instead). No other fallback (Allen's decision 2026-12-18): if the code is entered on a different phone than the answers, that account has no onboarding answers and the user fills them in later in Profile & Settings.
- **Email already used** (decided 2026-12-18): checked on Create Account when Continue is tapped ("An account with this email already exists. Log in instead." + Log In button), using `email_is_taken()`, a yes/no question anyone may ask before signing in. Only confirmed accounts count. **Privacy note (accepted by Allen):** anyone can learn whether an email has a FitAssist account, but nothing else about it. Checked again at Finish in case the email was taken meanwhile ("Change email" goes back to Step 1, answers kept).

## 3. Onboarding and profile
**Onboarding inputs**: sex, birthdate (18+), height, weight, activity level, fitness level, equipment (with dumbbell weights), days per week (3–7), pain areas, allergies, goal. Profile also has **first name, middle name (optional), last name** (decided 2026-12-17, matches the mockup) and contact number. Full name = first + middle + last, used e.g. for "Generated for [Full Name]". `onboarding_completed` marks a finished onboarding.

**BMI** = weight (kg) ÷ height (m)². Not saved as its own number; worked out from height and the latest weight, by one shared database helper. Categories use the **WHO Asia-Pacific cutoffs** (decided 2026-12-17; replaces the mockup's WHO global labels): under 18.5 Underweight · 18.5–22.9 Normal Weight · 23.0–24.9 Overweight · 25.0+ Obese. Shown live on the Physical Characteristics step and on the summary/home cards.

**Where the mockup (`fitassist_mobile_app_updated.html`, replaces `fitassist_mobile_app.html` since 2026-12-17) differs, this spec wins:**
- Mockup asks **Age** (allows 14+) → app asks **birthdate**, 18+ only.
- Mockup has a **Username** → no username.
- Mockup lets users type an **"Other" physical condition** → removed; fixed pain-area list only.
- Mockup BMI labels use WHO global cutoffs (25/30) → app uses WHO Asia-Pacific (23/25).
- Mockup has no **dumbbell weights** input → added when "Bodyweight + Dumbbells" is chosen.
- Height can be entered in cm or ft/in (as in the mockup); always saved in cm.
- Mockup's BMI advice texts (e.g., "slight calorie surplus" for underweight) are not the target rules; target rules are in section 6 and wait for dietitian approval.
- Mockup food log has **meal types** (Breakfast / Lunch / Dinner / Snack) → kept since step 2.7e (Allen, 2026-12-19; was "no meal types"): each log has a meal and a time eaten (section 5).
- Mockup logs food by **typing a meal name** and shows "Estimated Nutrition" → user searches an FCT food and enters grams (cups for rice); nutrients come from the database (section 5).
- Mockup's forgot password sends a **reset link** to an email **or username** → no username; method still [OPEN] in section 2 (proposed: 6-digit email code).
- Colors: the mockup's **Aurora** theme (deep violet #2F2464, steel blue #5B92B8, mint #B4E7DA) is the app's only theme, but the **screen background is pure black** like the mockup (Allen, 2026-12-19, after trying #171613 and #0F1113; also the Android loading screen); **cards, panels, unselected choices, secondary buttons, the Back pill and PIN keys are solid dark violet-gray #1C1A26** (`cardGradient`, Allen, 2026-12-19); **main buttons are solid indigo #2D2FA4** with white text (`buttonGradient`, Allen, 2026-12-19, instead of the violet → steel blue → mint fade); **badges (level, Up Next, BMI group), the initials avatar and selected choice pills are a white outline with white text and no fill** (Allen, 2026-12-19, instead of the violet → steel blue fill; the one place besides text boxes that keeps an outline); the brighter `featureCardGradient` (Today's plan, selected choices) and the dark round / chip buttons stay as they were; the old yellow theme is gone, except **allergen pills: a yellow (#FACC15) outline with yellow text** (Allen, 2026-12-19; the only yellow and the one chip with an outline; a pill for the user's own allergy is red with a ⚠). Exact values: `lib/core/theme/app_colors.dart`.

- **Activity level** factors: 1.2 / 1.375 / 1.55 / 1.725.
- **Fitness level**: Beginner / Intermediate / Advanced (chosen by the user; no assessment).
- **Equipment**: bodyweight, or bodyweight + dumbbells. With dumbbells the user lists the weights they own (e.g., 2, 5, 10 kg), each the weight of **one** dumbbell ("Weight of one dumbbell. Tap every weight you own."), or, with adjustable dumbbells, the plates they own (see Workouts). Used for:
  1. a weight picker on dumbbell sets, limited to their dumbbells, last-used weight pre-selected;
  2. saving the weight used per set (for progress/reports).
  Not used for suggested weights or calories.
- **Goal** (changed 2026-12-18, Endurance removed): general fitness, muscle gain, fat loss (shown in that order). Goal changes nutrition targets only, not the routine.
- **Pain areas**: knee, lower back, shoulder, wrist/elbow, neck/upper back, ankle/foot, hip, or none. Picking **None** grays out the others so they can't be tapped; tapping None again turns them back on (decided 2026-12-18).
- **Allergies**: seafood, eggs, dairy, peanuts, soy/gluten, none, or **Others** — the user types the allergy name, then can search the food list and select foods to avoid (no warning; selecting foods is not required). Picking **None** grays out every other allergy choice, Others included (decided 2026-12-18). Because the account doesn't exist yet on Step 5, the food search works before signing in through `search_foods_public()` (food id, English and Filipino name only, max 30 results; Allen's decision 2026-12-18).
- **Summary (Step 7)** shows name, sex, age, height, weight, fitness level, BMI, activity, schedule, equipment (and dumbbells), goal, pain areas and allergies. **No daily calories** there (decided 2026-12-18): only the database works them out, after the account exists; they appear on Home (2.5).
- **Onboarding limits** (same as the database): height 100â250 cm (ft/in: 3 ft 4 in to 8 ft 2 in), weight 25â300 kg, one decimal; dumbbell weights 0.5â100 kg each, no repeats, at most 20, at least 1 with "Bodyweight + Dumbbells" (quick picks 1, 2, 3, 5, 8, 10, 12, 15, 20 kg, or type another). Nothing is pre-chosen; Next works only when the step is answered.
- **Weight history** is kept (each weight change saved with a date); the profile shows the latest.

**Profile & Settings** (top-right avatar):
- Header card: profile photo on the left (user can upload; Supabase Storage), full name (first + middle + last), email.
  - Photo (decided 2026-12-18): **Take a photo** or **Choose from gallery**, shrunk to at most 600 × 600 (JPG, PNG or WEBP, up to 2 MB); **Remove photo** goes back to the initials. A new photo replaces the old file. The photo path must be inside the user's own folder (database rule).
- Rows: Account & Personal Info · Physical Characteristics · Activity Level · Fitness Level & Schedule · Physical Conditions & Allergies · Fitness Goals · Security & PIN · Log Out. Each row shows a short summary (e.g. "Male • 25 yrs old • 170 cm • 70 kg", "Fat Loss • 2,046 kcal/day").
- Sections 2–6 use the **same question screens and rules as sign-up** ("None" grays out the others, same limits), with a **Save Changes** button and no step bars. Each section saves only itself; pain areas, allergies and foods to avoid are saved together (`save_conditions()`, all or nothing). Leaving with unsaved changes asks "Discard changes?". A new weight is saved as today's weight (one per day; history kept).
- Changing **fitness level** or **days per week** starts the program again at **Day 1** (section 4) and asks first ("Change fitness level?" / "Change days per week?"). Past workouts never change.
- Today's target updates at once after a change (database), past days never change.
- An account **without sign-up answers** (SPEC section 2) sees "Finish your fitness profile" on Home; it and sections 2–6 open the same 5 question steps, then every answer is saved at once (`save_onboarding()`).
- Log Out asks first.

**Home** (step 2.5; mockup 08): "Hey, [first name]!" with the profile photo (or initials) top-right, which opens Profile & Settings; the "Set up your PIN" card; the **Fitness Profile** card (height, latest weight, BMI + group, days/week, equipment, age, level badge; tap = Physical Characteristics) (no Log Weight button: removed 2026-12-19 by Allen; weight is changed in Physical Characteristics); **Calories Today**: eaten today (food log) out of today's target from the database (formulas 2–5), plus protein, carbs and fat targets. Since 2.6, below the Fitness Profile card (placed like mockup 08): **Today's plan** (today's workout day, "Day 2" with "11 exercises • 33 sets", Start workout; "Workout in progress" with Continue workout; "Workout done today ✓" with real minutes and kcal; "Rest day • Next: [day], Day N"; accounts without answers see "Finish your fitness profile") and **Workout Overview** (this week, Sunday to Saturday: workouts, kcal burned, minutes; 0 when empty). **No estimated minutes or calories before a workout** (Allen, 2026-12-18): the mockup's "16 mins • 165 Calories Burned" would be guesses; calories appear only after Workout Complete, from the database. Since 2.7, below Workout Overview (placed like mockup 08): a row with the **Calories Consumed Today** ring on the left (eaten from the food log out of today's target; tap = Meals tab) and four pills on the right where the mockup has Breakfast / Lunch / Dinner / Snack (FitAssist has no meal types): **Protein, Carbs, Fat** ("41 / 112 g", eaten out of target) and **+ Log food** (opens the food search); then **Weekly Calories** (this week Sunday to Saturday from the food log, today's bar white, "Avg N kcal" over the days with food). This replaces the 2.5 "Calories Today" card. Over the target the ring stays full and shows the real number (no warning color).

**Bottom tab bar** (since 2.6, like the mockup): Home, Workout, Meals, Coach, Reports; the chosen tab is a white pill; no line on top (no thin outlines). Tabs whose part is not built yet show a plain "Coming in step 2.x" page (only Coach since 2.8). Back on another tab goes to Home.

## 4. Workouts
- Coach's programs: **Beginner (1 routine), Intermediate (2), Advanced (3)**, each in a bodyweight and a dumbbell version → **12 routines**. Source: `Workout-Alternatives-FitAssist.pdf`.
  - Exercise list settled when seeding (2026-12-17): **54 exercises, 33 bodyweight and 21 dumbbell** (the old decision list said 50: 28 + 22). "Pike Push-up (modified)" and "Diamond Push-up (modified if needed)" are saved as plain **Pike Push-up** and **Diamond Push-up** — no modified versions for now (Allen's decision). "Weighted Crunch" and "Concentration Curl" count as dumbbell exercises (they appear only in dumbbell routines). Replacements (about 20–30) are still pending.
  - Each routine line keeps the muscle group as the coach wrote it there (e.g., Advanced Dumbbell Day 1 lists Dumbbell Reverse Fly under Shoulders; elsewhere it is Back). Routine titles are the coach's day titles; Beginner routines have none.
  - Load: `supabase/seed/workouts.sql` (copied by hand from the PDF; loading again updates, no copies).
  - [PENDING] The replacements (alternatives) list — not found in the PDF yet. Exercise images/instructions: none yet.
  - Targets come as ranges ("8–10"), per side ("12 each leg/side/arm") or holds ("30–45 seconds"). Stored as min, max, unit (reps or seconds) and a per-side flag.
  - **Superman Hold** values (12/15/20) are **seconds**.
  - Beginner dumbbell Bicycle Crunch: the PDF says "12" while bodyweight says "12 each side"; decided **12 each side** (Allen, 2026-12-17), matching every other level.
  - **Pre-filled value for a range = the top of the range** (decided 2026-12-18, Allen): "8–10" shows 10; a hold "30–45 s" counts down from 45.
- **No assessment**; the user picks the level. Goal does not change the routine.
- **Program (Allen's table)** (table decided 2026-12-18; read as **Day 1 to Day 7 in order** since 2026-12-19, replacing fixed weekdays): for each level and "days per week" the row is 7 program days, each a routine or a rest day, repeated. **A workout day waits until it is done**: skip Day 3 and tomorrow is still Day 3 (Allen, 2026-12-19). **A rest day passes by itself** (one calendar day each, no training on it); two rest days in a row are two days. The program **starts again at Day 1** after a change of **fitness level** or **days per week**, and at sign-up; Day 1 waits too. Changing **equipment** keeps the place. So "days per week" means workout days in each 7-day round; skipping makes a round longer than a week. The database keeps where the user is (`profiles.program_day` 1–7 and `program_day_from`, the first date that day can happen; users cannot change them) and saves the program day of each workout (`workout_logs.program_day`). Accounts that already had a workout continue after it (their old workouts count as the weekday's day, Monday = Day 1). **In the app, weeks run Sunday to Saturday** (Allen, 2026-12-19) for the This Week strip, the month calendar and "this week" counts: the strip reads **S M T W TH F S** and shows only the date and a check mark on days with a workout (no R1 / Rest labels); tapping anywhere on the This Week card opens the month calendar, and a checked day opens that workout. **My Program** (Allen's mockup, 2026-12-19) keeps the "My Program" heading and lists the round in order: a card per workout day numbered **DAY 1 … DAY n** (n = days per week; rest days not counted) with the routine's title and "N Exercises • N sets", and a **plain gray "Rest Day" strip** per rest day (no outlines). The next day has an **Up Next** badge, its white number box and, when it is not today, "Tomorrow" / the weekday; it alone has **Start**, and only when it is today. Every other day has **View** (the exercises without Start). Days already done in this round show **Done ✓** with real minutes and kcal. No estimated minutes or calories. Home shows "Day N of [days per week]" on a workout day. The same table is used for bodyweight and dumbbells (only the exercises differ). Stored in `workout_schedule` (105 rows; the `weekday` column holds the program day; `supabase/seed/workout_schedule.sql`); users can read it, only the admin can change it.

  | Level | Days | Day 1 | Day 2 | Day 3 | Day 4 | Day 5 | Day 6 | Day 7 |
  |---|---|---|---|---|---|---|---|---|
  | Advanced | 3 | R1 | Rest | R2 | Rest | R3 | Rest | Rest |
  | Advanced | 4 | R1 | R2 | Rest | R3 | R1 | Rest | Rest |
  | Advanced | 5 | R1 | R2 | R3 | Rest | R1 | R2 | Rest |
  | Advanced | 6 | R1 | R2 | R3 | R1 | R2 | R3 | Rest |
  | Advanced | 7 | R1 | R2 | R3 | R1 | R2 | R3 | R1 |
  | Intermediate | 3 | R1 | Rest | R2 | Rest | R1 | Rest | Rest |
  | Intermediate | 4 | R1 | R2 | Rest | R1 | R2 | Rest | Rest |
  | Intermediate | 5 | R1 | R2 | Rest | R1 | R2 | R1 | Rest |
  | Intermediate | 6 | R1 | R2 | R1 | R2 | R1 | R2 | Rest |
  | Intermediate | 7 | R1 | R2 | R1 | R2 | R1 | R2 | R1 |
  | Beginner | 3 | R1 | Rest | R1 | Rest | R1 | Rest | Rest |
  | Beginner | 4 | R1 | R1 | Rest | R1 | R1 | Rest | Rest |
  | Beginner | 5 | R1 | R1 | R1 | R1 | R1 | Rest | Rest |
  | Beginner | 6 | R1 | R1 | R1 | R1 | R1 | R1 | Rest |
  | Beginner | 7 | R1 | R1 | R1 | R1 | R1 | R1 | R1 |

  - Advanced: R1 Legs/Shoulders/Abs, R2 Chest/Back/Biceps/Abs, R3 Back/Triceps/Abs. Intermediate: R1 Legs/Shoulders/Biceps/Abs, R2 Chest/Back/Triceps/Abs. Beginner: full body. Some rows repeat a routine more often (e.g. Intermediate 3 days: R1 twice, R2 once); the table is followed as written.
  - Only **today's** routine can be started; other routines can be looked at. **No training on rest days** ("Rest day • Next: [day], Day N" on Home, Start blocked). **Home's Today's plan, "Workout in progress" and the Workout tab's My Program card name the workout day ("Day 1", "Day 2" … up to days per week), not the routine** (Allen, 2026-12-19); the routine's title (e.g. "Legs, Shoulders, Biceps, and Abs") stays under it. Past workouts (calendar list and details, Workout Complete) say the same "Day N": each log keeps it as a snapshot (`workout_logs.workout_day`, counted from that day's level and days per week).
  - A new level or days per week asks first ("Change fitness level?" / "Change days per week?": "Your program starts again at Day 1 (Routine 1) on your next workout."); past workouts stay as they were.
  - Checked by the app and by the database (the workout log check refuses a rest day, a day before the next workout day can happen, or another day's routine; a second workout the same day gets "already finished today").
- **Pain rules**: per exercise and pain area → **allow / replace / remove**. Written by our team (not the coach) and managed by the admin. If a replacement is itself blocked by another of the user's pain areas → **remove** it. [PENDING] the rules themselves.
  - **Not in 2.6** (Allen, 2026-12-18): every exercise is allowed until the rules and the replacements list arrive (the same as what users get while the rules table is empty). To do then: one step between "load the routine" and "show the exercises", likely with the Web Admin pain-rules page. Still open: how many reps a rep exercise gets when it replaces a hold.
- **Workout screen**: one set per screen → Next → **30 s rest timer** (+10 s, Skip) → … → Workout Complete. Reps pre-filled with the target and adjustable; holds get a countdown. A drag handle reorders exercises **for that session only**; no swap button.
  - Decided for 2.6 (Allen, 2026-12-18):
    - **Only the next routine can be started**; the others can be looked at (Workout tab → My Program).
    - **Holds**: tap Start; the countdown starts at the top of the range. At 0 the phone **rings** (its own notification sound; quiet when the phone is on silent; **no vibration**) and the full time is saved. "Stop" early saves the seconds really held (at least 1 s). The rest timer rings the same way when it ends; there is no rest after the last set.
    - **No skips**: reps go down to 1, not 0; there is no skip-exercise button.
    - **"‹ Previous set"** goes back to change a number.
    - **Dumbbells**: only the user's own dumbbells (from onboarding) can be picked; the weight used last time for that exercise is chosen first, else the lightest. The weight can be changed on any set (it carries to the next sets of that exercise). **Each dumbbell exercise uses 1 or 2 dumbbells** (Allen approved the list, 2026-12-19; the coach's PDF does not say): 1 = Goblet Squat, Sumo Squat, Overhead Triceps Extension, Pullover, Weighted Crunch, Single-Leg Calf Raise, Single-Arm Row, Concentration Curl; 2 = the other 13. Shown as "**2 dumbbells · 5 kg**" on the set screen (the weight is always **per dumbbell**; no "each", Allen 2026-12-19), "• 2 dumbbells" in the routine list, and "12 reps · 2 × 5 kg" in a finished workout. Stored in `exercises.dumbbell_count`; each saved set keeps a copy (`workout_sets.dumbbell_count`). The app assumes the user owns a pair of each weight. **Adjustable dumbbells** (Allen, 2026-12-19): at sign-up and in Profile the user picks **Fixed weights** or **Adjustable (plates)**. Adjustable = the plates they own, each size with how many pieces (quick picks 0.5, 1, 1.25, 1.5, 2, 2.5, 5 kg or another size 0.25–50 kg; a new size starts at 4 pieces; up to 10 sizes, 1–40 pieces). **Only plates count, not the handle: dumbbell weight = 2 × (plates on one end)**, e.g. 2 × (2 + 1.25) = 6.5 kg for one dumbbell. The user has 2 handles, so a 2-dumbbell exercise can use each size pieces ÷ 4 times per end, a 1-dumbbell exercise pieces ÷ 2. At least 4 pieces of one size are needed (both dumbbells loaded). The set screen shows "2 dumbbells · 6.5 kg", "Each end: 2 kg + 1.25 kg" and − / + that step through every weight the plates can make for that exercise (lightest first; fewest plates per end, heavier plates on a tie); the last-used weight is chosen first when it can still be made. Each saved set keeps the plates on one end (`workout_sets.plates_per_end`); the database checks the plates add up and fit what the user owns.
    - **✕ / Back** asks "End workout? Nothing will be saved." Until then the workout is kept on the phone (closing the app and opening it again continues it, "Continue workout"); timers use real time.
    - The screen stays on during a workout.
    - **Workout Complete** shows kcal burned (worked out by the database), minutes, body weight and MET.
- **One completed workout per day.** Calendar with check marks (this week's strip on the Workout tab, and a month calendar; tapping a checked day shows that workout's sets).
  - **Workout Overview** (Home and Workout tab) counts **this week** (Sunday to Saturday): workouts, kcal, minutes (real minutes, not capped). The Workout tab has no "N of N this week" pill at the top (removed, Allen 2026-12-19).
- **Calories burned** = MET × body weight (kg) × hours. MET 3.0 bodyweight, 3.5 dumbbell. Weight and MET saved on the log.
  - Hours = real time from the first set to Workout Complete (decided 2026-12-17). For calories, at most **3 hours** are counted (decided 2026-12-17), so an app left open doesn't give huge numbers; the real start and end times are still saved.
  - The workout's date is the Philippine date the workout was **started** (Allen, 2026-12-18: 23:50 Wednesday to 00:10 Thursday counts for Wednesday). Weight = latest weight on or before that day. A workout log **cannot be deleted or edited** (Allen, 2026-12-18: no delete feature; the database does not allow it either, so "one per day" and the schedule cannot be got around). Deleting the account still removes all workouts.

## 5. Meals
- Food data: **FNRI Philippine Food Composition Table**, 1,542 JSON files (+ `index.json`), values per 100 g, imported by a script.
  - Imported fields: FCT id (e.g., A001), name, alternative (Filipino) name, food group, edible portion %, energy (kcal), protein, total fat, carbohydrate, fiber, sugars, sodium.
  - 17 food groups. The files spell one group "Combination Foods/Mixed Dishe"; it is stored as "Combination Foods/Mixed Dishes".
  - Carbohydrate = **total** (decided 2026-12-17). "Available" carbohydrate is in only 1 of the 1,542 files, so total is the only complete choice. The dietitian may still review this.
  - Missing values: a "-" in the files (fiber 122 foods, sugars 186, sodium 93) is stored **empty, never 0**. Filipino name "N/A" or "-" is stored empty. Edible portion % is empty for 60 foods.
  - Some English names repeat (e.g., two "Sardine, Indian, dried": *daing* and *tuyo*); both are kept, told apart by the Filipino name.
  - Import: `tools/import_fct.dart` makes `supabase/seed/foods.sql`; loading it again updates foods by FCT id (no copies). Admin-added foods have no FCT id.
  - FNRI image URLs are not used.
- Logging: search a food and enter **grams** (**cups for rice only**). **Meal and time eaten** (step 2.7e, Allen, 2026-12-19, replacing "no meal types"): after tapping **+** the search screen shows **Breakfast · Lunch · Dinner · Snack** pills, one picked for you by the clock (4:00-10:59 am Breakfast, 11:00 am-3:59 pm Lunch, 4:00-5:59 pm Snack, 6:00 pm-3:59 am Dinner); the meal carries to the Log Food screen, where it can still be changed, next to a **Time** row (starts at now; on today's date never later than now; any time on an earlier day). Both can be edited later. Logs made before this step keep **no meal** (never guessed) and show the time they were logged. No per-meal totals yet (maybe with Reports). Logs can be edited and deleted.
  - Rice cups (decided by Allen 2026-12-17; team number, to be confirmed by the dietitian): **1 cup of normal white rice (A020, Rice, well-milled, boiled) = 200 kcal = 155.04 g** (formula 8). Only A020 has a cup weight; other rice types are logged in grams with their own FCT values. A log entered in cups stores the cups and the grams; editing the grams turns it into a grams log.
- **Chart card**: Week | Month (Day removed 2026-12-20). **View Log** has its own Day | Week | Month toggle. Nothing logged (Allen, 2026-12-20): only a gray line, no card: Day "No food logged in this day.", Week "No food logged this week.", Month "No food logged." (with a meal filter, "food" becomes the meal, e.g. "No lunch logged this week.").
- Index on `(user_id, logged_date)`. `logged_date` = local Philippine date.
- **Decided for 2.7** (Allen, 2026-12-19):
  - **Meals tab** (mockup 10): **Calories Consumed** card (eaten today out of today's target, white bar, protein / carbs / fat eaten out of their targets, each with its own progress bar: **protein red, carbs green, fat yellow** (Allen, 2026-12-20); a bar stops at full past the target and is empty when there is no target), then today's **Food Log** with a **+** button (rows: "**Breakfast · 9:23 pm**" on top, then the food's **Filipino name** (English when it has none; Allen, 2026-12-19), and kcal; **no amount on the row** (it shows when the row is opened); tap = edit; ordered by time eaten; **only the 3 newest foods**, then "N more foods today. Tap View Log to see all." — Allen, 2026-12-19), with the **View Log** button inside the card at its bottom (Allen, 2026-12-20; not a separate button), then the **Recommended Meals** card (title only, no line under it; Allen, 2026-12-20): **only 3 meals that fit, from today's mix (after rule 3, the biggest gap, below)** (Filipino name, kcal for 1 serving, and **+** to log it; the mix is the same all day, new each Philippine day and different for each user: the fitting meals are put in meal-number order, then shuffled with a number made from the date (2026-12-20 → 20261220) plus the account ID's character codes added up; Allen, 2026-12-20; the Browse Recommendations page stays in name order), then "N more meals. Tap Browse Recommendations to see all.", with the **Browse Recommendations** button inside the card (Allen, 2026-12-20), then the **chart card** (order Allen, 2026-12-20: Calories Consumed, Food Log, Recommended Meals, chart).
  - **Search**: at least 2 letters; matches the English or Filipino name; with several words every word must match ("rice boiled"); order: names whose first part is exactly the text ("Rice, well-milled, boiled" for "rice"), then names starting with it, then a word starting with it, then the rest, A–Z in each group; **at most 30 results** (`search_foods()`). Each result shows the name, the Filipino name and "**129 kcal / 100 g**" (rice A020 also "200 kcal / cup"); 100 g is the FNRI table's measuring amount, not a serving. An **empty search box shows the user's last 10 different foods logged** (`recent_foods()`; deleted foods left out).
  - **Amounts**: grams **1 to 5,000**, at most one decimal; a new log starts at **100 g** (the amount the FNRI values are given for, so the preview first shows the table's own numbers); the log screen says "**Weigh only the part you eat (no bones, shells or peel).**" Rice A020: a **Cups | Grams** switch starting on Cups; **¼ to 20 cups in ¼ steps** (quick picks ½, 1, 1½, 2); shown as "1 cup (155 g)". The screen shows a preview ("You ate": kcal, protein, carbs, fat, fiber, sugars, sodium) worked out with formula 6; the saved numbers are worked out by the database.
  - **Date**: today (Philippine date) unless the user picks an earlier day, **back to the sign-up day** (the Philippine date the account was made); never a future day. Checked by the database too.
  - **Edits change only the amount and the date**; to use another food the user deletes the log and logs again (the database refuses a new food on an edit). An edit keeps the values copied on the first day. Editing a cup log opens it in cups; switching to grams and saving makes it a grams log (grams → cups works again for A020). **Delete** asks first ("Delete this food?").
  - **Missing FNRI values** (fiber, sugars, sodium) show "**no data**", never 0. Day, week and month totals show only kcal, protein, carbs and fat, which every food has.
  - **Food deleted later**: the log stays as saved (copied name and numbers), shows "No longer in the food list", and can still be edited (amount, date) or deleted.
  - **Chart card**: **Week | Month** only (Allen, 2026-12-20: Day removed; today's eaten vs target is already in the Calories Consumed card above it), opens on **Week**. **Week** = 7 bars Sunday to Saturday (today's bar white, others gray, none after today). **Month** = one bar per day. Week and Month show "**Avg N kcal**" over the **days with food logged** (empty days don't pull it down). **‹ ›** arrows go to earlier periods, back to the sign-up day, never past today. No target line (the target can differ per day, and some days have none).
  - **View Log**: a **"Filter Meals: All ▾"** pill next to the title (Allen, 2026-12-19) opens a menu of pills (All · Breakfast · Lunch · Dinner · Snack); Day, Week and Month then show only that meal's foods and count only them in the totals. Logs saved before meals existed have no meal, so they show only under All. The filter starts at All each time View Log opens and is not saved. **Day** = each food (meal · time, Filipino name, kcal) plus the day's total and macros; **latest first** (Allen, 2026-12-19) (tap a food to edit or delete it). **Week** = each day from the sign-up day up to today with kcal and protein / carbs / fat; **Month** = the days that have food. Tap a day to open it in Day. ‹ › date arrows, same limits.
  - **Limitations** (for the paper and the defense): the result is only as right as the grams entered (most people guess without a kitchen scale; rice cups help); FNRI values are per 100 g of the part you eat, so weighing bones or shells gives too many calories (the hint says so); raw and cooked foods are separate entries and the user must pick the one eaten; the rice cup value (200 kcal) waits for the dietitian.
  - **Allergen tags** (Allen, 2026-12-19; step 2.7c): the FNRI table has **no allergen data**, so the team made the list: `tools/allergen_draft.dart` suggested tags from the food group (G fish and shellfish, H eggs, J milk) and words in the name, and Allen accepted it with 2 tags left out (breast milk as dairy, ant eggs as eggs; `tools/allergen_review.csv`, keep = N). 701 tags for 544 foods in table `food_allergens` (food, allergen, certainty). **contains** = the group or the name says it, shown as "**Contains**" + pills; **may_contain** = usually has it but recipes differ (cakes, breads, sausages...), shown as "**May contain**" + pills. Pills show in the food search, recent foods and the Log / Edit Food screen (not on logged-food rows); a pill that matches the user's own allergy is red with ⚠. A food with no tag shows **no pill and no "safe" label** (none known is not "checked safe"). Tags are **not copied into food logs** (they are not health numbers; a fixed tag simply shows the new list). Users can only read tags; the admin can add, change or remove them (web admin, later). Limitation for the paper: the tags are the team's reading of the names, not a lab test or a label; "Others" allergies are not tagged.
- **Recommended dishes**: our own dishes built by the admin from FCT ingredients (`dishes` + `dish_ingredients`), with servings and allergen tags. A missing ingredient is first added as a food. Rule-based, no AI:
  1. exclude dishes with the user's allergens or avoided foods;
  2. keep dishes whose one serving fits today's remaining calories;
  3. **biggest gap** (Meals card only; Allen, 2026-12-20): for protein, carbs and fat, % = eaten today ÷ today's target (both rounded); the lowest % is the gap (ties: protein, carbs, fat). Of the dishes left after rules 1 and 2, keep the **5 with the most grams of that nutrient per serving** (ties by meal number); today's mix then picks 3 of them. No gap (no target, nothing eaten yet, or all three at 100% or more) → today's mix of all of them. No note is shown on the card. Example: protein 6 / 84 g = 7%, carbs 30%, fat 65% → protein → the 5 highest-protein meals.
  A **Log** button asks for servings and adds the dish to the food log (dish name, servings, nutrients saved).
  - **Built in 2.7l** (Allen, 2026-12-20). **Recommended Meals** page (from Browse Recommendations): each meal shows its Filipino name (English below), kcal and protein / carbs / fat for **one serving**, its allergen pills, and a **+**. Rule 1 runs in the database (`recommended_dishes()`: no dish with any of the user's allergies, "Contains" or "May contain", and no dish with a food to avoid); rule 2 runs in the app (one serving ≤ today's target − eaten today; with no target worked out, calories are not checked and the page says so). Nothing fits: "No meal fits the calories you have left today."
  - **+** opens **Log Meal** (the Log Food screen in servings): meal pills (picked by the clock), **servings** with − / + and quick picks ½, 1, 1½, 2 (**0.5 to 10, in halves**), date and time (same rules as food), the "You ate" preview, Save. The dish log shows in the Food Log like a food (meal · time / Filipino name / kcal), counts in every total, chart and View Log, and can be edited (servings, meal, date, time) or deleted (asks first).
  - **Database**: `dishes` (name, Filipino name) and `dish_ingredients` (dish, FNRI food, grams; one row per ingredient). **The recipe is one serving**: a serving's grams = the ingredients' grams added up (no separate serving-size column). Per 100 g of dish = Σ(food value per 100 g × grams) ÷ Σ grams (formula 6); fiber, sugars and sodium stay empty when any ingredient's value is empty. Dish allergens = its ingredients' tags ("Contains" if any ingredient contains it, else "May contain").
  - A food log row points to **a food or a dish, never both** (`food_id` or `dish_id`). A dish log saves `servings` and `serving_grams_used`; the database sets grams = servings × serving grams and copies the dish's name and per-100 g values when it is logged (snapshot: later recipe changes or deleting the dish do not change it; its dish link becomes empty).
  - **The 8 starting meals** (real, not samples; Allen, 2026-12-20), each one FNRI food at **1 serving = 100 g** (the FNRI table's reference amount) until the dietitian gives real serving sizes: Arroz caldo (R011), Apritadang baboy, de lata (R052), Ginisang munggo na may hipon (R077, seafood), Adobong baboy na may itlog, de lata (R051, eggs), Champorado, may gatas (R012, dairy), Kare-kareng baka, de lata (R031, may contain peanuts), Siopao, baboy (R005, soy / gluten), Dulong omelet (R097, seafood + eggs). More dishes, including ones with several ingredients (e.g. Tapsilog), are added later by the admin.
- **Snapshots**: food logs, workout logs and daily targets (`daily_targets`) save values as of that day, so later edits don't change history.
  - A food log copies the food's name and per-100 g values when logged; editing grams uses the copy. Users can't type nutrient values; the database works them out (formula 6). Food can't be logged for a future date.
- **Deleting a food**: food logs keep their snapshot (their food link becomes empty). Deleting a food used in a dish is blocked until it is removed from the dish.

## 6. Daily targets  [PENDING nutritionist-dietitian approval]
- Calories = **Mifflin-St Jeor BMR × activity factor**, then by goal: fat loss **−500**, muscle gain **+250**, general fitness **0**.
  - No deficit if **BMI < 18.5**. Never below **BMR**.
  - When saved (decided 2026-12-17): the first time the user opens the app that day (`ensure_daily_target`). If weight or profile changes that same day, today's target is worked out again. Past days never change. A day the app wasn't opened has no saved target. The database does the math; users can't type targets.
  - Mifflin-St Jeor: men 10·kg + 6.25·cm − 5·age + 5; women 10·kg + 6.25·cm − 5·age − 161.
- Protein (g per kg body weight):

  | Goal | g/kg |
  |---|---|
  | Fat loss | 1.6 |
  | Muscle gain | 1.6 |
  | General fitness | 1.2 |

  Basis for the dietitian: adult RDA 0.8 g/kg for inactive people; ACSM / Academy of Nutrition and Dietetics / Dietitians of Canada joint position (Thomas et al., 2016): 1.2–2.0 g/kg for people who exercise regularly; ISSN position stand (Jäger et al., 2017): 1.4–2.0 g/kg, higher end for strength training and calorie deficits.
- Fat = **25%** of calories. Carbs = the remainder.
- [OPEN] A minimum for carbs.
- Worked example (male, 25 y, 170 cm, 70 kg, activity 1.55, fat loss): BMR 1,642.5 → ×1.55 = 2,546 → −500 = 2,046 kcal; protein 112 g; fat 57 g; carbs 272 g.

## 6b. Formulas to keep track of
All app math must use exactly these. Change them only by updating this section.

| # | Formula | What it computes | Basis |
|---|---|---|---|
| 1 | **BMI** = kg ÷ m² | Body Mass Index; categories <18.5 / 18.5–22.9 / 23–24.9 / 25+ | WHO Asia-Pacific cutoffs |
| 2 | **BMR (Mifflin-St Jeor)**: men 10·kg + 6.25·cm − 5·age + 5; women … − 161 | Calories the body uses at rest | Mifflin-St Jeor equation |
| 3 | **TDEE** = BMR × activity factor (1.2 / 1.375 / 1.55 / 1.725) | Calories used per day | Activity multipliers |
| 4 | **Target calories** = TDEE − 500 (fat loss) / + 250 (muscle gain) / + 0 (general fitness) | Daily calorie target | Team decision; no deficit if BMI < 18.5; never below BMR. (The source list also says "disabled for teens 13–17"; FitAssist is 18+ only, so this never applies.) |
| 5 | **Protein** = g/kg × weight (fat loss 1.6 / muscle gain 1.6 / general fitness 1.2); **Fat** = 25% of calories ÷ 9; **Carbs** = (calories − protein·4 − fat·9) ÷ 4 | Daily macro targets in grams | AMDR / DOST-FNRI PDRI (plus sources in section 6) |
| 6 | **Food nutrients** = value per 100 g × grams eaten ÷ 100 | Nutrients of a logged food | DOST-FNRI PhilFCT (values per 100 g edible portion) |
| 7 | **Calories burned** = MET × kg × hours (MET 3.0 bodyweight, 3.5 dumbbell) | Workout calorie burn | 2024 Adult Compendium of Physical Activities |
| 8 | **Rice cup grams** = 200 kcal × 100 ÷ kcal per 100 g (A020: 20000 ÷ 129 = 155.04 g); **grams logged** = cups × cup grams | Grams of white rice in a cup | Team decision (Allen, 2026-12-17): 1 cup = 200 kcal; to be confirmed by the dietitian |

Notes: age = full years from birthdate on the Philippine date. Weight = latest weight as of that day. Rounding: BMI 1 decimal; calories and grams to whole numbers when shown.

## 7. Reports and PDF
Built in step 2.8 (decisions by Allen, 2026-12-20). Mockup 12 is used for colors and layout only.
- **Reports tab**: "Reports" with "Full Name • Goal" under it; **Day | Week | Month** (opens on **Week**) with ‹ › date arrows (never past today, never before the sign-up day). Weeks run Sunday to Saturday.
- **Cards**: **Workouts** ("2 workouts", "24 kcal burned · 6 min"; real minutes, like Home's Workout Overview) and **Food Intake** (total kcal and "Avg N kcal / day"; Day has no average line). Nothing to count shows **"–"**, never 0.
- **Workout Breakdown**: one row per workout (date · Day N, routine name, kcal · minutes), **newest first**, last row **Total** (all kcal burned and minutes). Tapping a row opens that workout's details. No sets. **Only the 3 newest show on the tab** (Allen, 2026-12-20); with more, the card says "N more workouts. Tap View All Workouts to see all." and has a **View All Workouts** button inside it (like the Food Log's View Log) that opens a page with every workout of that period (newest first, Total, tap for details). Total on the tab still counts every workout. Week and Month (Day has at most 1).
- **Average Daily Macros**: protein (red), carbs (green), fat (yellow), "N g / day" (Day: "Macros", "N g").
- **Averages count only days with food logged** (empty days don't pull them down), like the Meals chart; a line under the macros says so. Whole numbers (6b rounding). No charts on this tab.
- Food logs count foods and dishes alike, with their saved snapshots. Workouts use their saved kcal (formula 7). No new database parts.
- **Empty**: each section is a plain gray line, no card ("No workouts this week.", "No food logged in this day." / "this week." / "this month.").
- **Export PDF Report**: asks **Last 7 days** or **Last 30 days** (both end today, cut to the sign-up day), then opens a **preview** page with **Share** (Android's share menu: Files, Drive, Gmail, Messenger...) and **Print** (also "Save as PDF"). Nothing leaves the phone until Share or Print. File name `FitAssist_Report_7days_2026-12-20.pdf`. Packages: pdf + printing (printing also shares, so share_plus is not used).
- **PDF** (A4, font **Helvetica**, the PDF's built-in font, which looks like Arial; Allen chose it because Arial itself may not be put inside the app; it has no "–" or "•", so the PDF uses "-" and "·"):
  - header on every page: "FitAssist" + date and time made (Philippine time);
  - title "Report: last 7 days" and the dates;
  - **Name, Age, BMI (with group), Allergies** (listed and "Others" names; "None"). Goal and pain areas are left out (Allen);
  - **Summary**: workouts, kcal burned, minutes, food total, average per day (over N logged days), average protein / carbs / fat ("-" when nothing);
  - **Workouts** table (Date | Workout | Minutes | kcal burned), newest first, then a **Total** row;
  - **Daily nutrition** table (Date | kcal | Protein | Carbs | Fat | **Target kcal**), every day of the period newest first; a day without food says "No food logged" in gray; Target = that day's saved target, "-" when none was saved; no single foods or dish names;
  - footer on every page: "Generated for [Full Name]" and "Page N of N".
  - The PDF reloads the profile first, so the newest weight and allergies are used.

## 8. AI coach
- English and Tagalog.
- Context: profile, pain areas, allergies, workout plan, food log. Short context, concise replies.
- RAG plus general knowledge; fitness and nutrition only; no medical diagnosis; cannot change plans.
- **Chat history postponed**: no `chat_sessions` / `chat_messages` tables yet.
- Free Gemini tier with made-up data only while testing (free-tier inputs may be used by Google). A paid key is needed before real users.
- [LATER] Which knowledge documents feed RAG, and how they are loaded.

## 9. Web Admin
- Login checked against the admin role.
- **Dashboard**: total users (male/female, 18–25, 26+), meals logged, exercises in the library (count of library exercises only), foods.
- **Users**: view, search, filter, manage, delete (no suspended status).
- **CRUD**: foods, dishes (ingredient picker with live totals), exercises, routines, pain rules.
- **Dishes page** (Allen, 2026-12-20): group members with the admin role add, edit and delete dishes: name, Filipino name, and ingredients (search an FNRI food, type its grams); the kcal, macros and allergens per serving update while typing (worked out by the database, never typed). Until the page exists, dishes are changed with database commands.
- **Food allergen tags**: on a food's page, each allergen (Seafood / Fish, Eggs, Dairy, Peanuts, Soy / Gluten) set to **Contains**, **May contain** or off (table `food_allergens`; the database already allows only the admin to change them, step 2.7c).
- Admin profile and password. Table page size 10 / 25 / 50.

## 10. Security
- RLS on every table.
- Users see only their own data and can't change their own role.
- Everyone signed in can read foods, dishes and workouts; only the admin can change them.
- No secret keys in the app or the repo.

## 11. UI
- HTML mockup: `C:\Users\Allen\Downloads\FitAssist UI\` — `fitassist_mobile_app_updated.html` (Android app; Aurora colors) and `fitassist_web_admin_preview.html` (Web Admin). Used for **colors and layout only**; this spec decides features (see the differences listed in section 3).

## 12. Pending from others
- Pain rules (our team)
- Dietitian confirmation of the rice cup value (1 cup white rice = 200 kcal)
- Dish list (8 starting meals in 2.7l; more dishes and real serving sizes from the dietitian)
- Nutritionist-dietitian approval of targets
- Allergen list for typed ("Others") allergies
- Exercise replacements list (not found in the current PDF)

## 13. Decided later
- Supabase project creation (guided during setup step 1.2)
- ~~Rest-day rule~~ decided 2026-12-18: the program table (section 4; skipped workout days wait, 2026-12-19)
- Admin creation / sign-up page
- RAG knowledge documents and loading
