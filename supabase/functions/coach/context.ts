// Reads the user's own facts from the database (as the user, so the safety rules (RLS) apply)
// and writes them as short lines for Gemini. Numbers are rounded like the app (SPEC 6b):
// calories and grams to whole numbers. Never sent: email, contact number, birthdate, photo, last name.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { burnLines } from "./burn.ts";
import { namedFoodLines } from "./foods.ts";

type Macro = "protein" | "carbs" | "fat";

const GOALS: Record<string, string> = {
  fat_loss: "fat loss",
  muscle_gain: "muscle gain",
  general_fitness: "general fitness",
};
const MACROS: Macro[] = ["protein", "carbs", "fat"];
/** How many meals the biggest-gap rule keeps (same as the Recommended Meals card). */
const GAP_POOL = 5;

const r0 = (n: number) => Math.round(n);
const num = (n: number) => Math.round(n).toLocaleString("en-US");

function addDays(day: string, n: number): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

function dayLabel(day: string): string {
  return new Date(`${day}T00:00:00Z`).toLocaleDateString("en-US", {
    weekday: "long",
    month: "short",
    day: "numeric",
    timeZone: "UTC",
  });
}

/** Full years from the birthdate on the Philippine date (SPEC 6b note). */
function ageOn(birthdate: string, today: string): number {
  const [by, bm, bd] = birthdate.split("-").map(Number);
  const [ty, tm, td] = today.split("-").map(Number);
  return ty - by - (tm < bm || (tm === bm && td < bd) ? 1 : 0);
}

function minutes(a: string, b: string): number {
  return Math.max(0, Math.round((Date.parse(b) - Date.parse(a)) / 60000));
}

type Totals = { kcal: number; protein: number; carbs: number; fat: number };
const zero = (): Totals => ({ kcal: 0, protein: 0, carbs: 0, fat: 0 });

/**
 * SPEC 5 rule 3 (same as the app's NutritionRules.biggestGap): eaten ÷ target, both rounded;
 * the lowest % is the gap (ties: protein, carbs, fat). None when nothing is eaten yet or all
 * three are at 100% or more.
 */
export function biggestGap(target: Totals | null, eaten: Totals): Macro | null {
  if (!target) return null;
  const pct = new Map<Macro, number>();
  for (const m of MACROS) {
    const t = r0(target[m]);
    if (t > 0) pct.set(m, r0(eaten[m]) / t);
  }
  if (pct.size === 0 || [...pct.values()].every((p) => p === 0)) return null;
  let low: Macro | null = null;
  for (const m of MACROS) {
    const p = pct.get(m);
    if (p != null && (low == null || p < pct.get(low)!)) low = m;
  }
  return low != null && pct.get(low)! < 1 ? low : null;
}

export type CoachContext = { text: string; firstName: string | null };

// deno-lint-ignore no-explicit-any
type Row = any;

export async function buildContext(db: SupabaseClient, userId: string, question: string, today: string): Promise<CoachContext> {
  const weekAgo = addDays(today, -6);

  const [profileRes, statsRes, targetRes, foodRes, workoutRes, allergyRes, avoidRes, painRes, allergenNames, painNames, dishRes] =
    await Promise.all([
      db.from("profiles").select(
        "first_name, sex, birthdate, goal, fitness_level, equipment, days_per_week, dumbbell_kind, dumbbell_weights_kg, program_day, program_day_from, onboarding_completed",
      ).eq("id", userId).maybeSingle(),
      db.rpc("get_body_stats"),
      db.rpc("ensure_daily_target"),
      db.from("food_logs").select("logged_date, meal, eaten_time, food_name, food_alt_name, energy_kcal, protein_g, fat_g, carbs_g")
        .gte("logged_date", weekAgo).lte("logged_date", today)
        .order("logged_date", { ascending: true }).order("eaten_time", { ascending: true }),
      db.from("workout_logs").select("logged_date, workout_day, routine_title, started_at, completed_at, calories_burned")
        .gte("logged_date", weekAgo).lte("logged_date", today).order("logged_date", { ascending: true }),
      db.from("user_allergies").select("allergen, other_name"),
      db.from("user_avoided_foods").select("food_id, foods(name, alt_name)"),
      db.from("user_pain_areas").select("pain_area"),
      db.from("allergens").select("code, name"),
      db.from("pain_areas").select("code, name"),
      db.rpc("recommended_dishes"),
    ]);

  const p: Row = profileRes.data;
  const stats: Row = Array.isArray(statsRes.data) ? statsRes.data[0] : statsRes.data;
  const tRow: Row = Array.isArray(targetRes.data) ? targetRes.data[0] : targetRes.data;
  const allergyName: Record<string, string> = Object.fromEntries(
    (allergenNames.data ?? []).map((a: Row) => [a.code, a.name]),
  );
  const painName: Record<string, string> = Object.fromEntries((painNames.data ?? []).map((a: Row) => [a.code, a.name]));

  const lines: string[] = [];

  // ---------- about the user ----------
  const about: string[] = [];
  if (p?.first_name) about.push(`first name ${p.first_name}`);
  if (p?.birthdate) about.push(`${ageOn(p.birthdate, today)} years old`);
  if (p?.sex) about.push(p.sex);
  if (stats?.weight_kg != null) about.push(`${Number(stats.weight_kg)} kg`);
  if (stats?.height_cm != null) about.push(`${Number(stats.height_cm)} cm`);
  if (stats?.bmi != null) about.push(`BMI ${Number(stats.bmi)} (${stats.bmi_category})`);
  if (p?.goal) about.push(`goal: ${GOALS[p.goal] ?? p.goal}`);
  if (p?.fitness_level) about.push(`level: ${p.fitness_level}`);
  if (p?.equipment) {
    about.push(
      p.equipment === "dumbbells"
        ? `equipment: bodyweight + dumbbells (${
          p.dumbbell_kind === "adjustable"
            ? "adjustable plates"
            : (p.dumbbell_weights_kg ?? []).map((w: number) => `${w} kg`).join(", ")
        })`
        : "equipment: bodyweight only",
    );
  }
  if (p?.days_per_week) about.push(`${p.days_per_week} workout days per week`);
  lines.push(`ABOUT THE USER: ${about.join(", ") || "no profile details"}.`);
  if (p && !p.onboarding_completed) lines.push("The user has not finished their fitness profile yet (Home: Finish your fitness profile).");

  const allergyCodes: string[] = (allergyRes.data ?? []).map((a: Row) => a.allergen).filter(Boolean);
  const otherAllergies: string[] = (allergyRes.data ?? []).map((a: Row) => a.other_name).filter(Boolean);
  const avoided: Row[] = avoidRes.data ?? [];
  const avoidedIds: number[] = avoided.map((a) => a.food_id);
  const allergyText = [...allergyCodes.map((c) => allergyName[c] ?? c), ...otherAllergies];
  lines.push(`ALLERGIES: ${allergyText.length ? allergyText.join(", ") : "none"}.`);
  if (avoided.length) {
    lines.push(
      `FOODS TO AVOID (picked by the user): ${
        avoided.map((a) => a.foods ? (a.foods.alt_name ? `${a.foods.name} (${a.foods.alt_name})` : a.foods.name) : "a food")
          .join("; ")
      }.`,
    );
  }
  const pains = (painRes.data ?? []).map((x: Row) => painName[x.pain_area] ?? x.pain_area);
  lines.push(`PAIN AREAS: ${pains.length ? pains.join(", ") : "none"}.`);

  // ---------- food today and this week ----------
  const logs: Row[] = foodRes.data ?? [];
  const byDay = new Map<string, Totals>();
  for (const l of logs) {
    const t = byDay.get(l.logged_date) ?? zero();
    t.kcal += Number(l.energy_kcal);
    t.protein += Number(l.protein_g);
    t.carbs += Number(l.carbs_g);
    t.fat += Number(l.fat_g);
    byDay.set(l.logged_date, t);
  }
  const eaten = byDay.get(today) ?? zero();
  const target: Totals | null = tRow
    ? { kcal: Number(tRow.calories), protein: Number(tRow.protein_g), carbs: Number(tRow.carbs_g), fat: Number(tRow.fat_g) }
    : null;
  const kcalLeft = target ? Math.max(0, r0(target.kcal) - r0(eaten.kcal)) : null;

  if (target) {
    const pct = (m: Macro) => r0(target[m]) > 0 ? ` (${Math.round((r0(eaten[m]) / r0(target[m])) * 100)}%)` : "";
    lines.push(
      `TODAY (${dayLabel(today)}): target ${num(target.kcal)} kcal, eaten ${num(eaten.kcal)} kcal, ${num(kcalLeft!)} kcal left. ` +
        `Protein ${r0(eaten.protein)} / ${r0(target.protein)} g${pct("protein")}, ` +
        `carbs ${r0(eaten.carbs)} / ${r0(target.carbs)} g${pct("carbs")}, ` +
        `fat ${r0(eaten.fat)} / ${r0(target.fat)} g${pct("fat")}.`,
    );
  } else {
    lines.push(
      `TODAY (${dayLabel(today)}): no daily target worked out (profile not finished). Eaten ${num(eaten.kcal)} kcal, ` +
        `protein ${r0(eaten.protein)} g, carbs ${r0(eaten.carbs)} g, fat ${r0(eaten.fat)} g.`,
    );
  }
  const todayFoods = logs.filter((l) => l.logged_date === today).slice(-15);
  lines.push(
    todayFoods.length
      ? `FOOD LOGGED TODAY: ${
        todayFoods.map((l) => `${l.meal ?? "no meal"}: ${l.food_alt_name ?? l.food_name} ${r0(Number(l.energy_kcal))} kcal`).join("; ")
      }.`
      : "FOOD LOGGED TODAY: nothing yet.",
  );
  const pastDays = [...byDay.entries()].filter(([d]) => d !== today);
  if (pastDays.length) {
    const avg = pastDays.reduce((s, [, t]) => s + t.kcal, 0) / pastDays.length;
    lines.push(
      `LAST 6 DAYS: food logged on ${pastDays.length} of 6 days, average ${num(avg)} kcal on those days (` +
        pastDays.map(([d, t]) => `${d}: ${num(t.kcal)} kcal, P ${r0(t.protein)} g, C ${r0(t.carbs)} g, F ${r0(t.fat)} g`).join("; ") +
        ").",
    );
  } else {
    lines.push("LAST 6 DAYS: no food logged.");
  }

  // ---------- workouts ----------
  const workouts: Row[] = workoutRes.data ?? [];
  if (workouts.length) {
    lines.push(
      `WORKOUTS IN THE LAST 7 DAYS: ${workouts.length} (` +
        workouts.map((w) =>
          `${w.logged_date}: Day ${w.workout_day ?? "?"}${w.routine_title ? `, ${w.routine_title}` : ""}, ` +
          `${minutes(w.started_at, w.completed_at)} min, ${r0(Number(w.calories_burned))} kcal burned`
        ).join("; ") + ").",
    );
  } else {
    lines.push("WORKOUTS IN THE LAST 7 DAYS: none.");
  }
  lines.push(await todayPlanLine(db, p, workouts, today));

  // burn rate and "how long to burn X kcal" (formulas 7 and 9, worked out here)
  lines.push(...burnLines(question, stats?.weight_kg != null ? Number(stats.weight_kg) : null));

  // ---------- meals and foods that fit ----------
  const gap = biggestGap(target, eaten);
  if (gap) lines.push(`FURTHEST BEHIND TODAY: ${gap} (lowest % of its target).`);

  // deno-lint-ignore no-explicit-any
  const dishes = ((dishRes.data ?? []) as any[]).map((d) => {
    const k = Number(d.serving_grams) / 100;
    return {
      id: Number(d.id),
      label: d.alt_name ? `${d.alt_name} (${d.name})` : d.name,
      kcal: Number(d.kcal_per_100) * k,
      protein: Number(d.protein_per_100) * k,
      carbs: Number(d.carbs_per_100) * k,
      fat: Number(d.fat_per_100) * k,
      grams: Number(d.serving_grams),
    };
  });
  let meals = dishes.filter((d) => kcalLeft == null || d.kcal <= kcalLeft);
  if (gap) meals = [...meals].sort((a, b) => (b[gap] - a[gap]) || (a.id - b.id)).slice(0, GAP_POOL);
  else meals = meals.slice(0, GAP_POOL);
  lines.push(
    meals.length
      ? `RECOMMENDED MEALS THAT FIT${gap ? ` (most ${gap} first)` : ""} (no allergies or avoided foods; 1 serving each):\n` +
        meals.map((m) =>
          `- ${m.label}: 1 serving = ${r0(m.grams)} g, ${r0(m.kcal)} kcal, protein ${r0(m.protein)} g, carbs ${r0(m.carbs)} g, fat ${r0(m.fat)} g`
        ).join("\n")
      : dishes.length === 0
      ? "RECOMMENDED MEALS THAT FIT: there are no meals in the app yet for this user. Say \"no meals yet\" plainly, not that the calories or allergies are the reason; do not suggest other dishes or single foods."
      : "RECOMMENDED MEALS THAT FIT: none fit the calories left today. Say so plainly; do not suggest other dishes or single foods.",
  );
  // Food ideas come from the recommended meals only (Allen, 2026-12-21): no single-food suggestions.

  const named = await namedFoodLines(db, question, allergyCodes, allergyName, avoidedIds);
  if (named.length) lines.push(`FOODS NAMED IN THE CHAT (FNRI table):\n${named.join("\n")}`);

  return { text: lines.join("\n"), firstName: p?.first_name ?? null };
}

/** Today's workout from the program (SPEC 4): done, a workout day, or a rest day and when the next one is. */
async function todayPlanLine(db: SupabaseClient, p: Row, workouts: Row[], today: string): Promise<string> {
  if (!p?.fitness_level || !p?.days_per_week || !p?.equipment) return "TODAY'S WORKOUT: unknown (profile not finished).";
  const done = workouts.find((w) => w.logged_date === today);
  if (done) {
    return `TODAY'S WORKOUT: done (Day ${done.workout_day ?? "?"}, ${minutes(done.started_at, done.completed_at)} min, ` +
      `${r0(Number(done.calories_burned))} kcal burned). Only one workout counts per day.`;
  }
  // The same program the phone shows: the admin's days and the safety filter for pain areas (3.5).
  const { data: program } = await db.rpc("my_program");
  if (!program) return "TODAY'S WORKOUT: could not be read right now.";
  const steps: Row[] = program.schedule ?? [];
  const step = Number(program.program_day ?? 1);
  const routineDay = steps.find((s) => s.weekday === step)?.day_number ?? null;
  const dayNo = steps.filter((s) => s.weekday <= step && s.day_number != null).length;
  if (routineDay == null) {
    return steps.length && steps.every((s) => s.day_number == null)
      ? "TODAY'S WORKOUT: none. Every exercise in the program was left out for the user's pain areas."
      : "TODAY'S WORKOUT: rest day.";
  }

  const routine: Row = (program.routines ?? []).find((r: Row) => r.day_number === routineDay);
  const title = routine?.title ? ` (${routine.title})` : "";
  const from: string | null = program.program_day_from;
  if (from && from > today) {
    return `TODAY'S WORKOUT: rest day (no training today). Next workout: Day ${dayNo}${title} on ${dayLabel(from)}.`;
  }
  const pain = (areas: string[]) => `${(areas ?? []).join(" and ").toLowerCase()} pain`;
  const list = (routine?.lines ?? []).map((l: Row) => {
    const range = l.target_min === l.target_max ? `${l.target_min}` : `${l.target_min}-${l.target_max}`;
    const unit = l.unit === "seconds" ? "seconds" : "reps";
    return `${l.name} ${l.sets} x ${range} ${unit}${l.per_side ? ` each ${l.per_side}` : ""}` +
      (l.replaces ? ` (instead of ${l.replaces}, for ${pain(l.pain_areas)})` : "");
  }).join("; ");
  const out = (routine?.left_out ?? []).map((x: Row) => `${x.name} (${pain(x.pain_areas)})`).join("; ");
  return `TODAY'S WORKOUT: Day ${dayNo}${title}, not done yet${list ? `: ${list}` : ""}.` +
    (routine?.rest_seconds ? ` Rest between sets: ${routine.rest_seconds} seconds.` : "") +
    (out ? ` Left out for the user's pain areas: ${out}. Never suggest these.` : "");
}
