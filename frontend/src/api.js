const KEY = "tagseed_token";
export const getToken = () => localStorage.getItem(KEY);
export const setToken = (t) => (t ? localStorage.setItem(KEY, t) : localStorage.removeItem(KEY));

const authHeaders = () => {
  const token = getToken();
  return { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) };
};

// أخطاء الخادم المشتركة: انتهاء الجلسة، الحد اليومي، أو رسالة الخطأ نفسها
async function failure(r) {
  if (r.status === 401) { setToken(null); window.location.hash = "#/login"; return new Error("unauthorized"); }
  const data = await r.json().catch(() => ({}));
  if (r.status === 429 && data.detail === "daily_limit") { window.location.hash = "#/limit"; return new Error("daily_limit"); }
  return new Error(typeof data.detail === "string" ? data.detail : "حصلت مشكلة، جرّب تاني");
}

export async function api(path, opts = {}) {
  const r = await fetch("/api" + path, { ...opts, headers: authHeaders() });
  if (!r.ok) throw await failure(r);
  return r.json().catch(() => ({}));
}

// بث الرد من /api/chat/stream. onEvent بيتنادى مع كل حدث: start, delta, step, done, error
export async function streamChat(body, { signal, onEvent }) {
  const r = await fetch("/api/chat/stream", { method: "POST", headers: authHeaders(), body: JSON.stringify(body), signal });
  if (!r.ok) throw await failure(r);
  const reader = r.body.getReader();
  const decoder = new TextDecoder();
  let buf = "";
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    buf += decoder.decode(value, { stream: true });
    let i;
    while ((i = buf.indexOf("\n\n")) >= 0) {
      const line = buf.slice(0, i).trim();
      buf = buf.slice(i + 2);
      if (line.startsWith("data:")) {
        try { onEvent(JSON.parse(line.slice(5))); } catch { /* سطر ناقص: نتجاهله */ }
      }
    }
  }
}
