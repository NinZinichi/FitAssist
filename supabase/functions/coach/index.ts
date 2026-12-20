// The AI coach (step 2.9, SPEC section 8). The app sends a question (and the last few messages on
// screen); this function checks who is asking, collects their data, the matching RAG notes and the
// FNRI foods, asks Gemini, and sends the reply back. Nothing is saved except the question count.
//
// Secrets (Supabase dashboard / `supabase secrets set`, never in the repo):
//   GEMINI_API_KEY     required
//   GEMINI_MODEL       optional, default in gemini.ts
//   COACH_DAILY_LIMIT  optional, questions per user per day (default 20)
import { createClient } from "npm:@supabase/supabase-js@2";
import { buildContext } from "./context.ts";
import { askGemini, GeminiError, type Turn } from "./gemini.ts";
import { findKnowledge } from "./knowledge.ts";
import { COACH_RULES } from "./rules.ts";

const DAILY_LIMIT = Number(Deno.env.get("COACH_DAILY_LIMIT") ?? "20") || 20;
const MAX_QUESTION = 500;
const MAX_HISTORY = 6;
const MAX_HISTORY_TEXT = 1500;

const HEADERS = {
  "Content-Type": "application/json",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
}

/** A friendly problem message the app shows as it is. */
function problem(status: number, code: string, message: string, extra: Record<string, unknown> = {}): Response {
  return reply(status, { error: code, message, ...extra });
}

/** The app's publishable (public) key: new-style keys first, then the older anon key. */
function publicKey(): string {
  const raw = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  if (raw) {
    try {
      const keys = JSON.parse(raw);
      const k = keys.default ?? Object.values(keys)[0];
      if (typeof k === "string" && k) return k;
    } catch { /* fall through */ }
  }
  return Deno.env.get("SUPABASE_ANON_KEY") ?? "";
}

/** The last few messages on screen, cleaned: user/coach only, short, starting with the user. */
// deno-lint-ignore no-explicit-any
function cleanHistory(raw: any): Turn[] {
  if (!Array.isArray(raw)) return [];
  const turns: Turn[] = raw
    .filter((t) => t && (t.role === "user" || t.role === "coach") && typeof t.text === "string" && t.text.trim())
    .map((t) => ({ role: t.role, text: String(t.text).trim().slice(0, MAX_HISTORY_TEXT) }))
    .slice(-MAX_HISTORY);
  while (turns.length && turns[0].role !== "user") turns.shift();
  return turns;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: HEADERS });
  if (req.method !== "POST") return problem(405, "bad_request", "Something went wrong. Please try again.");

  // ---- who is asking (the app sends the signed-in user's token) ----
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) return problem(401, "signed_out", "Please sign in again.");
  const db = createClient(Deno.env.get("SUPABASE_URL") ?? "", publicKey(), {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await db.auth.getUser(authHeader.slice(7));
  const userId = userData?.user?.id;
  if (userError || !userId) return problem(401, "signed_out", "Please sign in again.");

  // ---- the question ----
  // deno-lint-ignore no-explicit-any
  let body: any;
  try {
    body = await req.json();
  } catch {
    return problem(400, "bad_request", "Something went wrong. Please try again.");
  }
  const question = String(body?.question ?? "").trim();
  if (!question) return problem(400, "empty", "Type a question first.");
  if (question.length > MAX_QUESTION) {
    return problem(400, "too_long", `Questions can be up to ${MAX_QUESTION} characters.`);
  }
  const history = cleanHistory(body?.history);

  // ---- admins use the Web Admin ----
  const { data: isAdmin } = await db.rpc("is_admin");
  if (isAdmin === true) return problem(403, "admin", "Admin accounts use the Web Admin, not the coach.");

  // ---- questions per day ----
  const { data: today, error: todayError } = await db.rpc("ph_today");
  if (todayError || typeof today !== "string") {
    console.error("ph_today failed:", todayError?.message);
    return problem(503, "busy", "The coach is busy right now. Try again in a minute.");
  }
  const { data: usage } = await db.from("coach_usage").select("questions").eq("usage_date", today).maybeSingle();
  const used = Number(usage?.questions ?? 0);
  if (used >= DAILY_LIMIT) {
    return problem(429, "daily_limit", `You've used your ${DAILY_LIMIT} questions today. Try again tomorrow.`, {
      questions_left: 0,
    });
  }

  // ---- the user's data, the RAG notes and the foods ----
  let context: string;
  let notes: string[];
  try {
    const [ctx, found] = await Promise.all([buildContext(db, userId, question, today), findKnowledge(db, question)]);
    context = ctx.text;
    notes = found;
  } catch (e) {
    console.error("building the context failed:", e);
    return problem(503, "busy", "The coach is busy right now. Try again in a minute.");
  }

  const message = `${context}\n\nFITASSIST NOTES:\n${
    notes.length ? notes.join("\n") : "(no note matches this question; general knowledge is allowed, within the rules)"
  }\n\nQUESTION: ${question}`;

  // ---- ask Gemini ----
  let answer: string;
  try {
    answer = await askGemini(COACH_RULES, history, message);
  } catch (e) {
    if (e instanceof GeminiError) {
      console.error(`Gemini problem (${e.problem}):`, e.message);
      if (e.problem === "free_limit") {
        return problem(429, "free_limit", "The coach has reached today's limit. Try again tomorrow.");
      }
      if (e.problem === "blocked") {
        return problem(422, "blocked", "The coach can't answer that one. Try asking another way.");
      }
    } else {
      console.error("Gemini failed:", e);
    }
    return problem(503, "busy", "The coach is busy right now. Try again in a minute.");
  }

  // ---- count the question (only answered questions count) ----
  const { data: count, error: countError } = await db.rpc("coach_count_question");
  if (countError) console.error("coach_count_question failed:", countError.message);
  const newCount = typeof count === "number" ? count : used + 1;

  return reply(200, { reply: answer, questions_left: Math.max(0, DAILY_LIMIT - newCount) });
});
