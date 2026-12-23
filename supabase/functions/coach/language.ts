// Which language to answer in. The function looks for Tagalog words itself and tells Gemini last of all:
// left to a rule in the middle, it sometimes answered Tagalog in English and gave an English chat a
// Tagalog title (Allen, 2026-12-22).

/** Everyday Tagalog words that are not English words, food names or units. One is enough (Taglish). */
const TAGALOG = new Set(
  ("ako akin aking akong ikaw ka ko kong mo mong siya niya kami namin tayo natin nating kayo ninyo sila nila " +
    "ang mga sa kay si ni nang ay ba po opo naman lang din rin nga pala kasi pero kung kapag kahit dahil para " +
    "ito ito itong iyan iyon yan yun yung dito diyan doon ngayon kanina kahapon bukas mamaya ulit muna " +
    "ano anong bakit paano papaano kailan saan sino alin ilan ilang magkano pwede puwede pwedeng puwedeng " +
    "hindi huwag wag wala walang meron mayroon dapat gusto kailangan masakit sakit sumasakit " +
    "kain kumain kakainin salamat kumusta kamusta mabuti maganda sige paikliin maikli mahaba " +
    "gawin gagawin ginagawa pumayat tumaba pagod gutom busog").split(" "),
);

export function hasTagalog(text: string): boolean {
  return text.toLowerCase().split(/[^a-zñ]+/).some((w) => TAGALOG.has(w));
}

/** Words that make a very short message clearly English ("In English", "What about rice"). */
const ENGLISH = /\b(in|english|the|a|is|are|my|i|you|it|what|why|how|when|which|can|do|and|or|more|thanks|thank|yes|no)\b/i;

/** A message like "Adobo?" says nothing about the language: then the message before it decides. */
export function inTagalog(question: string, before?: string): boolean {
  if (hasTagalog(question)) return true;
  const unclear = question.split(/\s+/).length <= 3 && !ENGLISH.test(question);
  return unclear && before != null && hasTagalog(before);
}

/**
 * The last rule before the chat. [before] = the user's message before this one.
 * [newChat] = a title is asked for too.
 */
export function languageRule(question: string, before: string | undefined, newChat: boolean): string {
  const what = newChat ? "the TITLE and the whole answer" : "the whole answer";
  const language = inTagalog(question, before)
    ? "Tagalog (keep English fitness words and exercise names as they are)"
    : "English";
  return `

LANGUAGE OF THIS ANSWER
Write ${what} in ${language}, also when earlier messages, the notes or a safety warning are in another language.
Only when the newest message itself asks for another language, use that one.`;
}
