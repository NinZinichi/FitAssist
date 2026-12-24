// Checks of the coach's meals (coach/meals.ts) with made-up TEST foods. No internet, database or Gemini.
// Run (Node 24 or newer; the one inside VS Code works too):
//   node supabase/functions/tests/meals_test.ts
import { bestMeals, checkMeal, mealFoodLines, type MealFood, type MealPlan, mealsAsText, mealsForChat, mealTitle, splitMeals } from "../coach/meals.ts";

let failed = 0;
function check(name: string, ok: boolean, note: unknown = "") {
  if (!ok) failed++;
  console.log(`${ok ? "PASS" : "FAIL"} ${name}${ok ? "" : ` -> ${JSON.stringify(note)}`}`);
}
const food = (id: number, alt: string, kcal: number, p: number, c: number, f: number, g: number, portion: string, cups = false): MealFood => ({
  id, name: `TEST ${alt}`, alt_name: alt, energy_kcal: kcal, protein_g: p, carbs_g: c, fat_g: f,
  portion_grams: g, portion_name: portion, in_cups: cups,
});
const foods = [
  food(1, "Kanin", 129, 2, 30, 0.2, 160, "1 cup", true),
  food(2, "Bangus", 190, 25, 0, 10, 90, "1 serving"),
  food(3, "Liempo", 300, 15, 0, 27, 90, "1 serving"),
  food(4, "Pandesal", 330, 10, 60, 5, 13.3, "1 piece"),
];
const t = (kcal: number, protein: number, carbs: number, fat: number) => ({ kcal, protein, carbs, fat });
const plan: MealPlan = { foods, target: t(2000, 100, 250, 55), eaten: t(1150, 20, 150, 30), kcalLeft: 850, gap: "protein" };
const one = (line: string, p = plan) => bestMeals(splitMeals(`MEAL: ${line}`).offered, p);

// ---- reading the lines ----
const s = splitMeals("Ito ang ideas ko:\n\nMEAL: Bangus at kanin | 1 x 1; 2 x 1\n- **MEAL 2:** Liempo | 3 × 1, 1 x 0.5\n\nKain na!");
check("MEAL lines leave the text", s.text === "Ito ang ideas ko:\n\nKain na!", s.text);
check("Both lines are read, also with bold, dash, comma and ×", s.offered.length === 2 && s.offered[1].name === "Liempo" && s.offered[1].picks?.length === 2, s);
check("A normal answer has no meals", splitMeals("A meal: eat well.").offered.length === 0 && splitMeals("Your meal plan is fine").offered.length === 0);
check("A normal line that starts with Meal: stays", splitMeals("Meal: eat slowly.").text === "Meal: eat slowly.");
check("Our own chat line is taken out", splitMeals("Ok!\n(meal cards shown: x)").text === "Ok!");
check("At most 5 are read", splitMeals(Array(7).fill("MEAL: a | 1 x 1").join("\n")).offered.length === 5);

// Seen on 2026-12-24: "MEIL:" stayed in the answer and its meal had no card.
for (const line of ["MEIL: Rice with fish | 1 x 1; 2 x 1", "**MEALS 1:** Rice | 1 x 1; 2 x 1", "- Rice with fish | 1 x 1; 2 x 1"]) {
  const r = splitMeals(`${line}\n\nHere are a few options.`);
  check(`Misspelled, still a meal: ${line}`, r.text === "Here are a few options." && r.offered.length === 1 && r.offered[0].picks?.length === 2, r);
}
const broken = splitMeals("MEIL: Rice | kanin x 1\nOk!");
check("Misspelled and unreadable: hidden, no meal", broken.text === "Ok!" && broken.offered[0].picks === null, broken);
for (const line of ["Protein | Carbs | Fat", "Do 3 x 10 squats", "Note: rest | sleep well", "Mon | Legs, 3 x 10 squats"]) {
  check(`Normal text stays: ${line}`, splitMeals(line).text === line && splitMeals(line).offered.length === 0, splitMeals(line));
}

// ---- numbers, worked out by hand: rice 160 g = 206.4 kcal, bangus 90 g = 171 kcal ----
const m = one("Bangus | 1 x 1; 2 x 1").meals[0];
check("Totals follow formula 6", Math.abs(m.kcal - 377.4) < 1e-9 && Math.abs(m.protein_g - 25.7) < 1e-9 && Math.abs(m.carbs_g - 48) < 1e-9 && Math.abs(m.fat_g - 9.32) < 1e-9, m);
check("The title comes from the foods, not from Gemini", one("Pansit at itlog | 1 x 1; 2 x 1").meals[0].name === "Kanin + Bangus" && mealTitle([{ name: "Fried chicken", alt_name: "Manok, puting laman, prito" }, { name: "Milk", alt_name: null }]) === "Manok + Milk");
check("Rice is in cups, other foods are not", m.items[0].cups === 1 && m.items[1].cups === null && m.items[1].grams === 90, m.items);
check("Grams to one decimal, like the app", one("Tinapay | 4 x 1.5").meals[0].items[0].grams === 20, one("Tinapay | 4 x 1.5"));
check("The same food twice becomes one line", one("Kanin | 1 x 1; 1 x 0.5").meals[0].items[0].count === 1.5);

for (const line of ["x | 1 x 1 (1 cup Kanin); 2 x 1 (1 serving Bangus)", "x | [food 1] x 1; food 2 x 1", "x | 1 x 1 cup Kanin [food 1], 1 x 1 serving Bangus [food 2]"]) {
  check(`Also read: ${line}`, one(line).meals[0]?.name === "Kanin + Bangus" && one(line).meals[0].kcal === m.kcal, one(line));
}

// ---- refused ----
for (const [why, line] of [
  ["a food not on the list (e.g. an allergy)", "x | 99 x 1; 1 x 1"], ["a quarter portion", "x | 1 x 0.25"],
  ["7 portions", "x | 4 x 7"], ["0 portions", "x | 4 x 0"], ["a line without foods", "Sinigang"], ["a broken line", "x | kanin x 1"],
  ["more calories than left", "x | 3 x 3; 1 x 1"],
]) check(`Refused: ${why}`, one(line).meals.length === 0 && one(line).problems.length === 1, one(line));
check("Exactly the calories left is fine", one("x | 2 x 1", { ...plan, kcalLeft: 171 }).meals.length === 1);
check("No target: calories are not checked", one("x | 3 x 6", { ...plan, target: null, kcalLeft: null, gap: null }).meals.length === 1);
check("Six different foods are refused", "problem" in checkMeal({ name: "x", picks: [1, 2, 3, 4, 5, 6].map((id) => ({ id, count: 1 })) }, plan));

// ---- closest to the targets first ----
const names = (lines: string[], p = plan) => bestMeals(splitMeals(lines.map((l) => `MEAL: ${l}`).join("\n")).offered, p).meals.map((x) => x.items.map((i) => `${i.food_id}x${i.count}`).join("+")).join();
check("Most of the macro furthest behind comes first", names(["rice | 1 x 1", "fish | 2 x 1", "fish2 | 2 x 2"]) === "2x2,2x1,1x1", names(["rice | 1 x 1", "fish | 2 x 1", "fish2 | 2 x 2"]));
check("A meal that passes a target goes after the others", names(["fat | 3 x 2", "rice | 1 x 1"]) === "1x1,3x2", names(["fat | 3 x 2", "rice | 1 x 1"]));
check("No gap: Gemini's order", names(["rice | 1 x 1", "fish | 2 x 1"], { ...plan, gap: null }) === "1x1,2x1");
check("Only 3 are shown, a repeat once", names(["a | 1 x 1", "b | 1 x 1", "c | 2 x 1", "d | 2 x 1.5", "e | 2 x 0.5"]) === "2x1.5,2x1,2x0.5", names(["a | 1 x 1", "b | 1 x 1", "c | 2 x 1", "d | 2 x 1.5", "e | 2 x 0.5"]));

// ---- what Gemini and older apps get ----
const list = mealFoodLines(plan);
check("The list says 1 portion, the limit and the gap", list.includes("1 | Kanin (TEST Kanin) | 1 cup = 160 g | 206 kcal") && list.includes("under 850 kcal") && list.includes("behind on protein"), list);
check("No calories left: no list", !mealFoodLines({ ...plan, kcalLeft: 0 }).includes("Kanin"));
check("Earlier meals are in the chat with their food numbers", mealsForChat([m]).includes("Kanin + Bangus | 1 x 1 (1 cup Kanin); 2 x 1 (1 serving Bangus)") && mealsForChat(null) === "", mealsForChat([m]));
check("Older apps get text", mealsAsText([m]).includes("Total: 377 kcal, protein 26 g, carbs 48 g, fat 9 g"), mealsAsText([m]));

console.log(failed ? `${failed} FAILED` : "All passed");
if (failed) throw new Error("meals checks failed");
