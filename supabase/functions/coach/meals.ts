// Meals from the coach (Allen, 2026-12-23). Gemini only picks foods and how many portions, on hidden
// "MEAL:" lines. This file checks every pick against the user's safe list (coach_meal_foods: no allergies,
// no foods to avoid), works out the numbers (formula 6), drops meals above the calories left and puts the
// ones that bring the user closest to today's targets first. No database or Gemini code here, so
// supabase/functions/tests/meals_test.ts can check it.

export type Macro = "protein" | "carbs" | "fat";
export type Totals = { kcal: number; protein: number; carbs: number; fat: number };

/** One food of the safe list, as the database gives it. */
export type MealFood = {
  id: number;
  name: string;
  alt_name: string | null;
  energy_kcal: number;
  protein_g: number;
  fat_g: number;
  carbs_g: number;
  portion_grams: number;
  portion_name: string;
  in_cups: boolean;
};

export type MealItem = {
  food_id: number;
  name: string;
  alt_name: string | null;
  count: number;
  portion_name: string;
  grams: number;
  /** Only for rice, which is logged in cups; else null. */
  cups: number | null;
  kcal: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
};

export type CoachMeal = {
  name: string;
  items: MealItem[];
  kcal: number;
  protein_g: number;
  carbs_g: number;
  fat_g: number;
};

/** What the meals are checked against. [kcalLeft] is null when there is no target. */
export type MealPlan = {
  foods: MealFood[];
  target: Totals | null;
  eaten: Totals;
  kcalLeft: number | null;
  gap: Macro | null;
};

/** Meals shown with one answer (Gemini may offer up to 5). */
export const MAX_SHOWN = 3;
const MAX_OFFERED = 5;
const MAX_ITEMS = 5;
const MIN_COUNT = 0.5;
const MAX_COUNT = 6;

const r1 = (n: number) => Math.round(n * 10) / 10;
const r0 = (n: number) => Math.round(n);

const label = (f: { name: string; alt_name: string | null }) => f.alt_name ? `${f.alt_name} (${f.name})` : f.name;

/** Numbers as numbers (the database can send them as text). */
// deno-lint-ignore no-explicit-any
export function toMealFood(r: any): MealFood {
  return {
    id: Number(r.id),
    name: String(r.name),
    alt_name: r.alt_name ?? null,
    energy_kcal: Number(r.energy_kcal),
    protein_g: Number(r.protein_g),
    fat_g: Number(r.fat_g),
    carbs_g: Number(r.carbs_g),
    portion_grams: Number(r.portion_grams),
    portion_name: String(r.portion_name),
    in_cups: r.in_cups === true,
  };
}

/** The safe list for Gemini: one portion of each food with its numbers. */
export function mealFoodLines(plan: MealPlan): string {
  if (plan.foods.length === 0) {
    return "MEAL FOODS: the list is empty right now. Say you cannot make meal ideas right now; write no MEAL line.";
  }
  if (plan.kcalLeft === 0) {
    return "MEAL FOODS: not given, because no calories are left today. When asked for a meal, say so kindly; write no MEAL line.";
  }
  const lines = plan.foods.map((f) => {
    const k = f.portion_grams / 100;
    return `${f.id} | ${label(f)} | ${f.portion_name} = ${r1(f.portion_grams)} g | ${r0(f.energy_kcal * k)} kcal, ` +
      `P ${r1(f.protein_g * k)}, C ${r1(f.carbs_g * k)}, F ${r1(f.fat_g * k)}`;
  });
  return "MEAL FOODS (the only foods you may use in a meal; already without the user's allergies and foods to avoid).\n" +
    `Food number | name | one portion | its calories, protein, carbs and fat in grams:\n${lines.join("\n")}\n` +
    (plan.kcalLeft == null
      ? "There is no daily target, so the calories of a meal are not checked. Say so when you suggest a meal."
      : `A whole meal must stay at or under ${r0(plan.kcalLeft)} kcal.`) +
    (plan.gap ? ` The user is furthest behind on ${plan.gap}: pick foods with much ${plan.gap}.` : "");
}

export type Offered = { name: string; picks: { id: number; count: number }[] | null };

/** Takes the "MEAL: name | id x count; ..." lines off the answer. picks = null when a line can't be read. */
export function splitMeals(answer: string): { text: string; offered: Offered[] } {
  const offered: Offered[] = [];
  const kept: string[] = [];
  for (const line of answer.replaceAll("\r", "").split("\n")) {
    if (/^\s*\(meal cards shown:/i.test(line)) continue; // ours, copied from the chat (mealsForChat)
    const m = line.match(/^[\s*#>`-]*MEAL(?:\s*\d+)?\s*[*]*\s*:[\s*]*(.*)$/i);
    // "Meal: ..." in normal text is not a meal line: that one is in capitals or has a "|".
    if (!m || (!m[1].includes("|") && !/\bMEAL\b/.test(line))) {
      const slip = misspelled(line);
      if (slip) offered.push(slip);
      else kept.push(line);
      continue;
    }
    const cut = m[1].lastIndexOf("|");
    const name = (cut < 0 ? m[1] : m[1].slice(0, cut)).replace(/[*#"“”<>`|]/g, "").trim().slice(0, 60);
    offered.push({ name, picks: cut < 0 ? null : readPicks(m[1].slice(cut + 1)) });
  }
  return { text: kept.join("\n").replace(/\n{3,}/g, "\n\n").trim(), offered: offered.slice(0, MAX_OFFERED) };
}

/**
 * A meal line whose first word went wrong: Gemini once wrote "MEIL: Rice with shrimp | 19 x 1.5; 1096 x 1", and the
 * user saw it (2026-12-24). Known by its form: "| id x count" at the end, or a word like MEAL in capitals and a "|".
 */
function misspelled(line: string): Offered | null {
  const cut = line.lastIndexOf("|");
  if (cut < 0) return null;
  const picks = readPicks(line.slice(cut + 1));
  if (!picks && !/^[\s*#>`-]*M[A-Z]{2,5}(?:\s*\d+)?\s*[*]*\s*:/.test(line)) return null;
  const name = line.slice(0, cut).replace(/^[^:]{0,15}:/, "").replace(/[*#"“”<>`|]/g, "").trim().slice(0, 60);
  return { name, picks };
}

function readPicks(text: string): { id: number; count: number }[] | null {
  // "19 x 1 (1 cup Kanin)", "[food 19] x 1" and "1 x 1 cup Kanin [food 19]" are read too, not refused.
  const parts = text.replace(/\([^)]*\)/g, "").replace(/[*`]+\s*$/, "").split(/[;,]/).map((p) => p.trim()).filter(Boolean);
  const byId = new Map<number, number>();
  for (const p of parts) {
    const m = p.match(/^#?\[?(?:food\s*)?(\d+)\]?\s*[x×*]\s*(\d+(?:\.\d+)?|\.\d+)$/i);
    const turned = m ? null : p.match(/^(\d+(?:\.\d+)?|\.\d+)\s*[x×*]\s.*\[food\s*(\d+)\]$/i);
    if (!m && !turned) return null;
    const id = Number(m ? m[1] : turned![2]);
    byId.set(id, (byId.get(id) ?? 0) + Number(m ? m[2] : turned![1])); // the same food twice = one line
  }
  return byId.size ? [...byId].map(([id, count]) => ({ id, count })) : null;
}

/**
 * The card's title, made from the foods themselves ("Kanin + Itlog"). Gemini's own name is not shown: it once
 * called a pancake and an egg "Pansit at itlog" (tested 2026-12-23).
 */
export function mealTitle(items: { name: string; alt_name: string | null }[]): string {
  const short = items.map((i) => (i.alt_name || i.name).split(",")[0].trim());
  return [...new Set(short)].join(" + ");
}

/** One meal with its numbers, or why it cannot be shown. */
export function checkMeal(o: Offered, plan: MealPlan): { meal: CoachMeal } | { problem: string } {
  const name = o.name || "Meal";
  if (!o.picks) return { problem: `"${name}": the line could not be read` };
  if (o.picks.length > MAX_ITEMS) return { problem: `"${name}": more than ${MAX_ITEMS} foods` };
  const items: MealItem[] = [];
  for (const p of o.picks) {
    const f = plan.foods.find((x) => x.id === p.id);
    if (!f) return { problem: `"${name}": food ${p.id} is not in MEAL FOODS` };
    if (p.count < MIN_COUNT || p.count > MAX_COUNT || p.count * 2 !== Math.floor(p.count * 2)) {
      return { problem: `"${name}": ${p.count} portions; use ${MIN_COUNT} to ${MAX_COUNT} in halves` };
    }
    // Grams to one decimal, like the app's quantity row, so the log has the same numbers as the card.
    const grams = f.in_cups ? p.count * f.portion_grams : r1(p.count * f.portion_grams);
    items.push({
      food_id: f.id,
      name: f.name,
      alt_name: f.alt_name,
      count: p.count,
      portion_name: f.portion_name,
      grams,
      cups: f.in_cups ? p.count : null,
      kcal: f.energy_kcal * grams / 100,
      protein_g: f.protein_g * grams / 100,
      carbs_g: f.carbs_g * grams / 100,
      fat_g: f.fat_g * grams / 100,
    });
  }
  const sum = (k: "kcal" | "protein_g" | "carbs_g" | "fat_g") => items.reduce((s, i) => s + i[k], 0);
  const meal: CoachMeal = {
    name: mealTitle(items),
    items,
    kcal: sum("kcal"),
    protein_g: sum("protein_g"),
    carbs_g: sum("carbs_g"),
    fat_g: sum("fat_g"),
  };
  if (plan.kcalLeft != null && r0(meal.kcal) > plan.kcalLeft) {
    return { problem: `"${name}": ${r0(meal.kcal)} kcal is more than the ${r0(plan.kcalLeft)} kcal left` };
  }
  return { meal };
}

/** True when protein, carbs and fat all stay at or under today's target after this meal. */
function staysUnder(m: CoachMeal, plan: MealPlan): boolean {
  const t = plan.target;
  if (!t) return true;
  return r0(plan.eaten.protein + m.protein_g) <= r0(t.protein) && r0(plan.eaten.carbs + m.carbs_g) <= r0(t.carbs) &&
    r0(plan.eaten.fat + m.fat_g) <= r0(t.fat);
}

const gapGrams = (m: CoachMeal, gap: Macro) => gap === "protein" ? m.protein_g : gap === "carbs" ? m.carbs_g : m.fat_g;

/**
 * The best 3 (SPEC section 8): first the meals that keep protein, carbs and fat at or under target, then the
 * most grams of the macro the user is furthest behind on. Ties and no gap: Gemini's own order.
 */
export function bestMeals(offered: Offered[], plan: MealPlan): { meals: CoachMeal[]; problems: string[] } {
  const good: CoachMeal[] = [];
  const problems: string[] = [];
  const seen = new Set<string>();
  for (const o of offered) {
    const r = checkMeal(o, plan);
    if ("problem" in r) {
      problems.push(r.problem);
      continue;
    }
    const key = r.meal.items.map((i) => `${i.food_id}x${i.count}`).sort().join();
    if (seen.has(key)) continue;
    seen.add(key);
    good.push(r.meal);
  }
  const ranked = good.map((m, at) => ({ m, at, under: staysUnder(m, plan), g: plan.gap ? gapGrams(m, plan.gap) : 0 }));
  ranked.sort((a, b) => Number(b.under) - Number(a.under) || b.g - a.g || a.at - b.at);
  return { meals: ranked.slice(0, MAX_SHOWN).map((x) => x.m), problems };
}

const amount = (i: MealItem) => `${i.count} x ${i.portion_name} ${i.alt_name ?? i.name}`;

/** Earlier meals as Gemini sees them in the chat, so "palitan mo yung kanin" makes sense. Same form as a MEAL line. */
export function mealsForChat(meals: unknown): string {
  if (!Array.isArray(meals) || meals.length === 0) return "";
  const lines = (meals as CoachMeal[]).map((m) =>
    `${m.name} | ${(m.items ?? []).map((i) => `${i.food_id} x ${i.count} (${i.portion_name} ${i.alt_name ?? i.name})`).join("; ")}`
  );
  return `\n(meal cards shown: ${lines.join(" // ")})`;
}

/** For an app version that cannot show meal cards. */
export function mealsAsText(meals: CoachMeal[]): string {
  return meals.map((m) =>
    `\n\n**${m.name}**\n` + m.items.map((i) => `- ${amount(i)} (${r1(i.grams)} g): ${r0(i.kcal)} kcal`).join("\n") +
    `\nTotal: ${r0(m.kcal)} kcal, protein ${r0(m.protein_g)} g, carbs ${r0(m.carbs_g)} g, fat ${r0(m.fat_g)} g`
  ).join("");
}
