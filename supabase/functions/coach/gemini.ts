// Sends the message to Gemini and reads the reply. The key is read from Supabase secrets
// (GEMINI_API_KEY); it is never written in any file. The model can be changed with the
// GEMINI_MODEL secret without changing code.

export type GeminiProblem = "busy" | "free_limit" | "blocked" | "not_set_up";

export class GeminiError extends Error {
  constructor(public problem: GeminiProblem, detail: string) {
    super(detail);
  }
}

export type Turn = { role: "user" | "coach"; text: string };

const DEFAULT_MODEL = "gemini-3.5-flash-lite";

export async function askGemini(system: string, history: Turn[], message: string, waitMs = 25_000): Promise<string> {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) throw new GeminiError("not_set_up", "GEMINI_API_KEY is not set in Supabase secrets");
  const model = Deno.env.get("GEMINI_MODEL") || DEFAULT_MODEL;

  const contents = [
    ...history.map((t) => ({ role: t.role === "user" ? "user" : "model", parts: [{ text: t.text }] })),
    { role: "user", parts: [{ text: message }] },
  ];

  let res: Response;
  try {
    res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: system }] },
          contents,
          generationConfig: { temperature: 0.4, maxOutputTokens: 1000 },
        }),
        signal: AbortSignal.timeout(waitMs),
      },
    );
  } catch (e) {
    throw new GeminiError("busy", `Gemini could not be reached: ${e}`);
  }

  if (res.status === 429) {
    const detail = await res.text();
    // A daily quota says so in its id (e.g. "...PerDay..."); otherwise it is a per-minute limit.
    throw new GeminiError(/per\s*day/i.test(detail) ? "free_limit" : "busy", `Gemini 429: ${detail.slice(0, 500)}`);
  }
  if (!res.ok) {
    throw new GeminiError("busy", `Gemini ${res.status}: ${(await res.text()).slice(0, 500)}`);
  }

  // deno-lint-ignore no-explicit-any
  const data: any = await res.json();
  const candidate = data?.candidates?.[0];
  const text = (candidate?.content?.parts ?? [])
    // deno-lint-ignore no-explicit-any
    .filter((p: any) => typeof p?.text === "string" && !p.thought)
    // deno-lint-ignore no-explicit-any
    .map((p: any) => p.text)
    .join("")
    .trim();
  if (!text) {
    if (data?.promptFeedback?.blockReason || candidate?.finishReason === "SAFETY") {
      throw new GeminiError("blocked", `Gemini blocked: ${JSON.stringify(data?.promptFeedback ?? candidate?.finishReason)}`);
    }
    throw new GeminiError("busy", `Gemini gave no text: ${JSON.stringify(data).slice(0, 500)}`);
  }
  return text;
}
