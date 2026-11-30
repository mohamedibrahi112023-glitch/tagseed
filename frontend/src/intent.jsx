// تخمين سريع لنوع الطلب وهو بيتكتب، علشان نوري المستخدم الإيجنت هيعمل إيه قبل ما يبعت.
// نفس فكرة IMAGE_ASK_RE في backend/main.py. ده تلميح بس، النموذج هو اللي بيقرر فعلًا.
const IMAGE = /(اعمل|اعملي|ولّد|ولد|ارسم|ارسمي|ارسملي|صمم|صمّم|صممي|صمملي|طلع|هات|وريني|ورّيني|عايز اشوف|عايزة اشوف)[^.؟?!\n]{0,40}(صورة|صوره|صور|رسمة|رسمه|تصميم|لوجو|شعار|فستان|عباية|أوضة|اوضة|ريسبشن)|\b(generate|create|draw|make|show)\b[^.?!\n]{0,40}\b(image|picture|photo|logo)\b|^(صورة|صوره) /i;
const SEARCH = /(دوّر|دور على|ابحث|إبحث|آخر|اخر|أحدث|احدث|أخبار|اخبار|النهارده|انهارده|الأسبوع ده|الشهر ده|السنة دي|سعر|أسعار|اسعار|كام سعر|مين كسب|نتيجة|إصدار|اصدار|20[2-3]\d|٢٠[٢-٣][٠-٩])|\b(latest|news|today|price|search|release)\b/i;

export function guessIntent(text) {
  const t = text.trim();
  if (t.length < 6) return null;
  if (IMAGE.test(t)) return "image";
  if (SEARCH.test(t)) return "search";
  return null;
}

export const INTENT_TEXT = { image: "هيرسم صورة", search: "هيدوّر على النت" };

export function IntentIcon({ kind, size = 16 }) {
  const p = { viewBox: "0 0 24 24", width: size, height: size, "aria-hidden": true, fill: "none", stroke: "currentColor", strokeWidth: 1.9, strokeLinecap: "round", strokeLinejoin: "round" };
  if (kind === "image") return <svg {...p}><rect x="3.5" y="4.5" width="17" height="15" rx="3" /><circle cx="9" cy="10" r="1.8" /><path d="M20 16l-4.5-4.5L7 19.5" /></svg>;
  if (kind === "search") return <svg {...p}><circle cx="11" cy="11" r="6.5" /><path d="M20 20l-4.2-4.2" /></svg>;
  return <svg {...p}><path d="M5 19.5l1-4L16.5 5a2.1 2.1 0 013 3L9 18.5z" /><path d="M14.5 7l3 3" /></svg>;
}

// تحية حسب الوقت، بالاسم لو موجود
export function greeting(name) {
  const h = new Date().getHours();
  const part = h < 5 ? "مساء الخير" : h < 12 ? "صباح الخير" : h < 17 ? "أهلًا" : "مساء الخير";
  const first = (name || "").trim().split(/\s+/)[0];
  return first ? `${part} يا ${first}` : part;
}
