-- The AI coach's notes (RAG documents), step 2.9. Every note is taken from docs/SPEC.md (no invented
-- facts); the "source" says which section. Everyday words (Tagalog too) are added so the keyword
-- search finds a note when a user asks in their own words.
-- Load:  supabase db query --remote --yes -f supabase/seed/rag_documents.sql
-- Loading again updates each note by its name (no copies). To stop using a note, set active = false.
-- Later the admin edits these on the Web Admin "RAG Documents" page.

insert into public.rag_documents (name, title, body, source) values

('calorie-target', 'Daily calorie target',
 'FitAssist works out a daily calorie target (calories, kcal, kain): resting calories (Mifflin-St Jeor: men 10 x kg + 6.25 x cm - 5 x age + 5; women the same - 161) times the activity level (1.2, 1.375, 1.55 or 1.725), then -500 for fat loss, +250 for muscle gain, +0 for general fitness. There is no -500 when BMI is under 18.5, and the target is never below resting calories. Example: man, 25 years, 170 cm, 70 kg, activity 1.55, fat loss: 1,642.5 x 1.55 = 2,546 - 500 = 2,046 kcal.',
 'FitAssist SPEC 6 and 6b (formulas 2-4)'),

('target-when-saved', 'When the daily target is saved',
 'Today''s target is saved the first time the app is opened that day. If the weight or profile changes the same day, today''s target is worked out again. Past days never change. A day the app was not opened has no saved target. Users cannot type their own target; the database does the math.',
 'FitAssist SPEC 6'),

('targets-pending', 'Targets still waiting for the dietitian',
 'The calorie and macro targets (protein, carbs, fat) follow the team''s formulas and are still waiting for approval by a licensed nutritionist-dietitian. The 1 cup of rice = 200 kcal value is also waiting for the dietitian.',
 'FitAssist SPEC 6 and 12'),

('protein-per-goal', 'Protein per goal',
 'Daily protein (meat, fish, chicken, eggs, beans, tokwa, karne, isda, manok, itlog) = body weight in kg x 1.6 g for fat loss or muscle gain, x 1.2 g for general fitness. Example: 70 kg, fat loss: 70 x 1.6 = 112 g protein a day. Basis: ACSM and dietitian groups say 1.2-2.0 g per kg for people who exercise regularly; ISSN says 1.4-2.0 g per kg.',
 'FitAssist SPEC 6 and 6b (formula 5)'),

('fat-and-carbs', 'Fat and carbs targets',
 'Fat (taba, oil, mantika) = 25% of the day''s calories, divided by 9 (1 g fat = 9 kcal). Carbs (carbohydrates, rice, kanin, bread, tinapay) = what is left: (calories - protein x 4 - fat x 9) divided by 4. Example: 2,046 kcal, protein 112 g: fat 57 g, carbs 272 g.',
 'FitAssist SPEC 6 and 6b (formula 5)'),

('bmi-groups', 'BMI and its groups',
 'BMI = weight in kg divided by height in meters squared. FitAssist uses the WHO Asia-Pacific groups: under 18.5 Underweight, 18.5 to 22.9 Normal Weight, 23.0 to 24.9 Overweight, 25.0 and up Obese. BMI uses the latest weight saved.',
 'FitAssist SPEC 3 and 6b (formula 1)'),

('weight-updates', 'Changing your weight',
 'A new weight (timbang) is changed in Profile & Settings, Physical Characteristics, and saved as today''s weight (one per day; older weights are kept as history). Today''s calorie and protein targets update at once; past days do not change.',
 'FitAssist SPEC 3'),

('calories-burned', 'Calories burned in a workout',
 'Calories burned (kcal burned, sunog) = MET x body weight in kg x hours. MET is 3.0 for bodyweight workouts and 3.5 for dumbbell workouts. The hours are the real time from the first set to Workout Complete, counting at most 3 hours. Example: 70 kg, bodyweight, 30 minutes: 3.0 x 70 x 0.5 = 105 kcal.',
 'FitAssist SPEC 4 and 6b (formula 7); 2024 Adult Compendium of Physical Activities'),

('burn-time', 'How long to burn calories',
 'Time needed to burn an amount of calories (gaano katagal, how long, hours, minutes) = kcal divided by (MET x body weight in kg). Example: 300 kcal, 70 kg, bodyweight (MET 3.0): 300 / 210 = 1.43 hours, about 1 hour 26 minutes; with dumbbells (MET 3.5): about 1 hour 13 minutes. This uses the same MET values as the workout calories.',
 'FitAssist SPEC 6b (formula 9)'),

('levels-and-routines', 'Fitness levels and routines',
 'The routines are made by the team''s coach. Beginner has 1 routine (full body), Intermediate 2 (Legs, Shoulders, Biceps and Abs; Chest, Back, Triceps and Abs), Advanced 3 (Legs, Shoulders and Abs; Chest, Back, Biceps and Abs; Back, Triceps and Abs). Each comes in a bodyweight and a dumbbell version. The user picks the level; there is no fitness test. The goal changes the food targets only, not the routine.',
 'FitAssist SPEC 4'),

('program-days', 'Program days and skipped days',
 'The program is 7 days in order (Day 1 to Day 7), each a workout or a rest day, then it repeats. A workout day waits until it is done: skip Day 3 and tomorrow is still Day 3. A rest day passes by itself. "Days per week" means workout days in each 7-day round, so skipping makes a round longer than a week. Only today''s next workout can be started; other days can only be looked at.',
 'FitAssist SPEC 4'),

('rest-days', 'Rest days',
 'Rest days (pahinga) are part of the program. There is no training on a rest day; the app shows "Rest day" and the next workout day. Only one completed workout counts per day.',
 'FitAssist SPEC 4'),

('change-level-or-days', 'Changing level, days per week or equipment',
 'Changing the fitness level or the days per week starts the program again at Day 1; the app asks first. Changing equipment (bodyweight or dumbbells) keeps your place. Past workouts never change. These are changed in Profile & Settings; the coach cannot change them for you.',
 'FitAssist SPEC 3 and 4'),

('workout-screen', 'How a workout works',
 'A workout shows one set per screen. Reps start at the top of the target range (8-10 shows 10) and can be changed; holds (like Plank or Superman Hold) count down. After each set there is a rest timer, usually 30 seconds; each routine has its own rest time (+10 s or Skip). There is no skip-exercise button. The order of exercises can be changed for that day only. Workout Complete shows calories burned, minutes, body weight and MET.',
 'FitAssist SPEC 4'),

('dumbbells', 'Dumbbells',
 'The weight shown is always the weight of one dumbbell. Each dumbbell exercise uses 1 dumbbell (for example Goblet Squat, Single-Arm Row, Concentration Curl) or 2. Only the user''s own dumbbells can be picked; last time''s weight is chosen first. With adjustable dumbbells only the plates count, not the handle: one dumbbell = 2 x the plates on one end.',
 'FitAssist SPEC 4'),

('pain-areas', 'Pain areas and exercise changes',
 'Users can list pain areas (knee, lower back, shoulder, wrist or elbow, neck or upper back, ankle or foot, hip; sakit, masakit). The safety filter can replace or leave out an exercise for a pain area; the workout then says "Changed for your knee pain" or "Left out for your knee pain". The FitAssist team sets this for each exercise. An exercise without a setting stays in the workout; that does not mean it is safe. The AI coach does not choose replacement (alternate) exercises itself.',
 'FitAssist SPEC 4 and 12'),

('food-logging', 'Logging food',
 'Food (pagkain, ulam) is logged by searching the FNRI Philippine Food Composition Table and entering grams (1 to 5,000), or cups for white rice. Weigh only the part you eat (no bones, shells or peel). Raw and cooked foods are separate entries, so pick the one you ate. Each log has a meal (breakfast, lunch, dinner, snack) and a time. Logs can be edited (amount, date, meal, time) or deleted.',
 'FitAssist SPEC 5'),

('fnri-values', 'FNRI food values',
 'Food values come from the DOST-FNRI Philippine Food Composition Table and are per 100 g of the part you eat. Nutrients eaten = value per 100 g x grams eaten / 100. Carbohydrate is total carbohydrate. Fiber, sugars or sodium are missing for some foods; then the app shows "no data", never 0.',
 'FitAssist SPEC 5 and 6b (formula 6)'),

('rice-cups', 'Rice in cups',
 'Only normal white rice (kanin; FNRI A020, Rice, well-milled, boiled) can be logged in cups: 1 cup = 200 kcal = 155.04 g, from 1/4 to 20 cups in 1/4 steps. Other rice types are logged in grams.',
 'FitAssist SPEC 5 and 6b (formula 8)'),

('allergen-tags', 'Allergen tags',
 'The FNRI table has no allergen data, so the team tagged foods from their food group and name: "Contains" (the name or group says it) or "May contain" (usually has it, recipes differ). Allergies listed: seafood or fish, eggs, dairy (milk), peanuts, soy or gluten. A food with no tag is not proven safe. Tags are the team''s reading of names, not a lab test or a label. "Others" allergies are not tagged; only the foods the user picked to avoid are known.',
 'FitAssist SPEC 5'),

('recommended-meals', 'Recommended meals',
 'Recommended meals (ulam, meal ideas) are dishes made by the admin from FNRI foods. A meal is left out if it has any of your allergies (Contains or May contain) or a food you avoid, or if one serving is more than your calories left today. On the Meals card the nutrient you are furthest behind on today (protein, carbs or fat, eaten divided by target) picks the meals with the most of it. For now there are 8 meals, each 1 serving = 100 g until the dietitian gives real serving sizes.',
 'FitAssist SPEC 5'),

('reports', 'Reports and averages',
 'The Reports tab shows a week (Sunday to Saturday) or a month: workouts, calories burned, minutes, food eaten and average protein, carbs and fat per day. Averages count only days with food logged, so empty days do not pull them down. Export PDF Report makes a PDF of the last 7 or 30 days.',
 'FitAssist SPEC 7')

on conflict (name) do update
  set title = excluded.title, body = excluded.body, source = excluded.source;
