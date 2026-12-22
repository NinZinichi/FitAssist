// RAG: find the notes in rag_documents that fit the question (keyword search in the database,
// search_rag_documents: the 3 active notes sharing the most words with the question).
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

export async function findKnowledge(db: SupabaseClient, question: string): Promise<string[]> {
  const { data, error } = await db.rpc("search_rag_documents", { p_question: question });
  if (error || !Array.isArray(data)) {
    // The search failed: the coach still answers, just without notes.
    if (error) console.error("search_rag_documents failed:", error.message);
    return [];
  }
  // The note's source stays in the table for the team; the coach does not name it to users.
  return data.map((n: { title: string; body: string }) => `<note title="${plain(n.title)}">\n${plain(n.body)}\n</note>`);
}

/** A note cannot end itself early or open another part: it has no "<" or ">" of its own. */
function plain(text: string): string {
  return text.replaceAll("<", "less than ").replaceAll(">", "more than ").replaceAll('"', "'");
}
