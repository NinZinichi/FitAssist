// The coach's chat history (step 2.9b): reading a saved chat, saving a question with its answer, and
// the chat's title. Everything runs as the signed-in user, so they only ever touch their own chats.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { Turn } from "./gemini.ts";
import { type CoachMeal, mealsForChat } from "./meals.ts";

/** Asked only for a new chat's first question, in the same request (no extra Gemini question). */
export const TITLE_RULE = `

NEW CHAT TITLE
This is the first message of a new chat. Write a title for the chat on the very first line, exactly like this:
TITLE: <3 to 6 words about the question, no quotes>
Then an empty line, then your answer. Do not mention the title.`;

/** Takes the "TITLE: ..." line off the answer. Without one, the start of the question is the title. */
export function splitTitle(answer: string, question: string): { title: string; text: string } {
  const m = answer.match(/^\s*[*#\s]*TITLE\s*:[ \t]*(.*?)[ \t]*(?:\r?\n|$)/i);
  const text = (m ? answer.slice(m[0].length) : answer).trim();
  let title = (m?.[1] ?? "").replace(/[*#"“”<>]/g, "").trim();
  if (!title) {
    const q = question.replace(/\s+/g, " ").trim();
    title = q.length > 40 ? `${q.slice(0, 39).trimEnd()}…` : q;
  }
  return { title: title.slice(0, 60), text };
}

/** The date in the Philippines (UTC+8) of a saved moment, as YYYY-MM-DD. */
function phDate(at: string): string {
  return new Date(new Date(at).getTime() + 8 * 3600_000).toISOString().slice(0, 10);
}

/**
 * The newest [limit] messages of a saved chat, oldest first, or null when the chat is gone (deleted, or
 * pushed out by newer ones). Questions from an earlier day carry their date, so old numbers can be told apart.
 */
export async function loadChat(db: SupabaseClient, chatId: number, today: string, limit: number): Promise<Turn[] | null> {
  const { data: chat, error } = await db.from("coach_chats").select("id").eq("id", chatId).maybeSingle();
  if (error) throw new Error(`reading the chat failed: ${error.message}`);
  if (!chat) return null;
  const { data, error: messagesError } = await db.from("coach_messages").select("role, body, created_at, meals")
    .eq("chat_id", chatId).order("id", { ascending: false }).limit(limit);
  if (messagesError) throw new Error(`reading the messages failed: ${messagesError.message}`);
  // deno-lint-ignore no-explicit-any
  return ((data ?? []) as any[]).reverse().map((m) => {
    const day = phDate(m.created_at);
    if (m.role !== "user") return { role: m.role, text: m.body + mealsForChat(m.meals) };
    return { role: m.role, text: day !== today ? `(sent on ${day}) ${m.body}` : m.body };
  });
}

/** Saves the question and answer. Returns the chat's id, or null when saving failed (the user still gets the answer). */
export async function saveExchange(
  db: SupabaseClient,
  chatId: number | null,
  title: string,
  question: string,
  answer: string,
  meals: CoachMeal[],
): Promise<number | null> {
  const { data, error } = await db.rpc("coach_save_exchange", {
    p_chat_id: chatId,
    p_title: title,
    p_question: question,
    p_reply: answer,
    p_meals: meals.length ? meals : null,
  });
  if (error) console.error("coach_save_exchange failed:", error.message);
  return typeof data === "number" ? data : null;
}
