// FNRI foods named in the question ("tuyo", "rice"), with their real values per 100 g from the foods
// table and a warning when one has the user's allergy or is a food they avoid. The coach's own food
// ideas come from the recommended meals only (Allen, 2026-12-21), not from this table.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

type FoodRow = {
  id: number;
  fct_id: string | null;
  name: string;
  alt_name: string | null;
  energy_kcal: number;
  protein_g: number;
  fat_g: number;
  carbs_g: number;
  fiber_g?: number | null;
  sugars_g?: number | null;
  sodium_mg?: number | null;
  cup_grams?: number | null;
  portion_grams?: number | null;
  portion_name?: string | null;
  contains_allergens?: string[];
  may_contain_allergens?: string[];
};

const g = (n: number | null | undefined, unit = "g") =>
  n == null ? "no data" : `${Math.round(Number(n) * 10) / 10} ${unit}`;

function foodName(f: FoodRow): string {
  return f.alt_name ? `${f.name} (${f.alt_name})` : f.name;
}

/** Foods named in the question, with every value and a warning for the user's allergies. */
export async function namedFoodLines(
  db: SupabaseClient,
  question: string,
  allergyCodes: string[],
  allergyNames: Record<string, string>,
  avoidedIds: number[],
): Promise<string[]> {
  const { data, error } = await db.rpc("coach_foods_in_question", { p_question: question });
  if (error) {
    console.error("coach_foods_in_question failed:", error.message);
    return [];
  }
  return ((data ?? []) as FoodRow[]).map((f) => {
    const contains = f.contains_allergens ?? [];
    const may = f.may_contain_allergens ?? [];
    const hits = [...contains, ...may].filter((a) => allergyCodes.includes(a));
    const warn = avoidedIds.includes(f.id)
      ? " WARNING: the user chose to avoid this food."
      : hits.length > 0
      ? ` WARNING: ${contains.some((a) => hits.includes(a)) ? "contains" : "may contain"} the user's allergy (${
        hits.map((a) => allergyNames[a] ?? a).join(", ")
      }).`
      : "";
    const tags = [
      contains.length ? `Contains: ${contains.map((a) => allergyNames[a] ?? a).join(", ")}` : "",
      may.length ? `May contain: ${may.map((a) => allergyNames[a] ?? a).join(", ")}` : "",
    ].filter(Boolean).join("; ");
    // The usual portion, worked out here (formula 6), so the coach never does the math.
    const grams = f.cup_grams ?? f.portion_grams;
    const of = (n: number) => g(n * Number(grams) / 100);
    const portion = grams
      ? ` ${f.cup_grams ? "1 cup" : f.portion_name ?? "1 portion"} (${g(grams)}): ${Math.round(f.energy_kcal * grams / 100)} kcal, ` +
        `protein ${of(f.protein_g)}, carbs ${of(f.carbs_g)}, fat ${of(f.fat_g)}.`
      : "";
    return `- ${foodName(f)} [FNRI ${f.fct_id ?? "-"}], per 100 g: ${Math.round(f.energy_kcal)} kcal, protein ${g(f.protein_g)}, ` +
      `carbs ${g(f.carbs_g)}, fat ${g(f.fat_g)}, fiber ${g(f.fiber_g)}, sugars ${g(f.sugars_g)}, sodium ${g(f.sodium_mg, "mg")}.` +
      `${portion}${tags ? ` Allergen tags: ${tags}.` : ""}${warn}`;
  });
}
