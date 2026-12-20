// FNRI foods for the coach: foods named in the question, and (when the user is behind on a nutrient)
// the 5 foods with the most of it per 100 g that fit the calories left (Allen's choice B).
// Both lists come from the foods table (DOST-FNRI values per 100 g); allergies are marked or left out.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export type Macro = "protein" | "carbs" | "fat";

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
    const cup = f.cup_grams ? ` 1 cup = ${g(f.cup_grams)} = 200 kcal.` : "";
    return `- ${foodName(f)} [FNRI ${f.fct_id ?? "-"}], per 100 g: ${Math.round(f.energy_kcal)} kcal, protein ${g(f.protein_g)}, ` +
      `carbs ${g(f.carbs_g)}, fat ${g(f.fat_g)}, fiber ${g(f.fiber_g)}, sugars ${g(f.sugars_g)}, sodium ${g(f.sodium_mg, "mg")}.` +
      `${cup}${tags ? ` Allergen tags: ${tags}.` : ""}${warn}`;
  });
}

/** The 5 everyday foods with the most of [macro] per 100 g that fit [kcalLeft] (allergies left out). */
export async function topFoodLines(db: SupabaseClient, macro: Macro, kcalLeft: number | null): Promise<string[]> {
  const { data, error } = await db.rpc("coach_top_foods", { p_nutrient: macro, p_max_kcal: kcalLeft });
  if (error) {
    console.error("coach_top_foods failed:", error.message);
    return [];
  }
  return ((data ?? []) as FoodRow[]).map((f) =>
    `- ${foodName(f)} [FNRI ${f.fct_id ?? "-"}], per 100 g: ${Math.round(f.energy_kcal)} kcal, ` +
    `protein ${g(f.protein_g)}, carbs ${g(f.carbs_g)}, fat ${g(f.fat_g)}`
  );
}
