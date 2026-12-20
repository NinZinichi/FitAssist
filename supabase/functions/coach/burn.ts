// Calories burned and the time needed to burn calories (SPEC 6b formulas 7 and 9).
// Our code does this math, never Gemini (CLAUDE.md rule 10).

/** MET per equipment (SPEC 6b formula 7): 3.0 bodyweight, 3.5 dumbbells. */
export const MET: Record<string, number> = { bodyweight: 3.0, dumbbells: 3.5 };

/** Formula 7 per hour: kcal burned in one hour = MET x body weight (kg). */
export function kcalPerHour(met: number, kg: number): number {
  return met * kg;
}

/** Formula 9: hours needed to burn [kcal] = kcal / (MET x body weight). */
export function burnHours(kcal: number, met: number, kg: number): number {
  return kcal / (met * kg);
}

/** "1 hour 26 minutes", "45 minutes", "2 hours". */
export function hoursText(hours: number): string {
  const total = Math.round(hours * 60);
  const h = Math.floor(total / 60);
  const m = total % 60;
  const parts: string[] = [];
  if (h > 0) parts.push(`${h} ${h === 1 ? "hour" : "hours"}`);
  if (m > 0 || h === 0) parts.push(`${m} ${m === 1 ? "minute" : "minutes"}`);
  return parts.join(" ");
}

/** Amounts of calories named in a question: "300 kcal", "500 calories", "1,000 cal". At most 3. */
export function kcalAmounts(question: string): number[] {
  const found: number[] = [];
  const re = /(\d[\d,]*(?:\.\d+)?)\s*(kcal|kilocalories?|calories|calorie|cals?|kalori|kaloriya)\b/gi;
  for (const m of question.matchAll(re)) {
    const n = Number(m[1].replace(/,/g, ""));
    if (Number.isFinite(n) && n >= 1 && n <= 10000 && !found.includes(n)) found.push(n);
    if (found.length === 3) break;
  }
  return found;
}

const round1 = (n: number) => Math.round(n * 100) / 100;

/**
 * Lines for the message to Gemini: the user's burn rate, and the time for any calorie amount in
 * the question, worked out with formula 9 for bodyweight and dumbbell workouts.
 */
export function burnLines(question: string, kg: number | null): string[] {
  if (kg == null || kg <= 0) return [];
  const lines = [
    `Calories burned per hour of workout for this user (formula 7, MET x ${kg} kg): ` +
      `bodyweight ${Math.round(kcalPerHour(MET.bodyweight, kg))} kcal/hour, ` +
      `dumbbells ${Math.round(kcalPerHour(MET.dumbbells, kg))} kcal/hour.`,
  ];
  for (const kcal of kcalAmounts(question)) {
    const bw = burnHours(kcal, MET.bodyweight, kg);
    const db = burnHours(kcal, MET.dumbbells, kg);
    lines.push(
      `Time to burn ${kcal.toLocaleString("en-US")} kcal (formula 9, kcal / (MET x kg)): ` +
        `bodyweight ${round1(bw)} hours = ${hoursText(bw)}; dumbbells ${round1(db)} hours = ${hoursText(db)}. ` +
        `(A workout counts at most 3 hours of calories.)`,
    );
  }
  return lines;
}
