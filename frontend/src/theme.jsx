import { useEffect, useState } from "react";

// المظهر: "light" أو "dark" أو "system" (حسب الجهاز). بيتطبق على <html data-theme> والتوكنز بتقرأه.
// index.html بيطبّقه قبل أول رسم علشان الصفحة ما تومضش.
const KEY = "tagseed_theme";
const media = () => window.matchMedia("(prefers-color-scheme: dark)");

export const getThemePref = () => { try { return localStorage.getItem(KEY) || "system"; } catch { return "system"; } };

function apply(pref) {
  const root = document.documentElement;
  if (pref === "system") root.removeAttribute("data-theme"); else root.setAttribute("data-theme", pref);
}

const listeners = new Set();
export function setThemePref(pref) {
  try { pref === "system" ? localStorage.removeItem(KEY) : localStorage.setItem(KEY, pref); } catch { /* وضع خاص */ }
  apply(pref);
  listeners.forEach((fn) => fn(pref));
}

const effective = (pref) => (pref === "system" ? (media().matches ? "dark" : "light") : pref);

export function useTheme() {
  const [pref, setPref] = useState(getThemePref);
  const [, bump] = useState(0);
  useEffect(() => {
    listeners.add(setPref);
    const m = media();
    const onSystem = () => bump((n) => n + 1); // الجهاز غيّر وضعه وإحنا على "تلقائي"
    m.addEventListener("change", onSystem);
    return () => { listeners.delete(setPref); m.removeEventListener("change", onSystem); };
  }, []);
  return { pref, mode: effective(pref), set: setThemePref };
}

const Sun = () => (
  <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round">
    <circle cx="12" cy="12" r="4" />
    <path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4" />
  </svg>
);
const Moon = () => (
  <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinejoin="round">
    <path d="M20 14.5A8 8 0 019.5 4a8 8 0 1010.5 10.5z" />
  </svg>
);

// زرار واحد بيقلب بين الفاتح والداكن. الأيقونة بتوري الوضع اللي هيتحوّل له.
export function ThemeToggle({ className = "" }) {
  const { mode, set } = useTheme();
  const next = mode === "dark" ? "light" : "dark";
  const label = next === "dark" ? "الوضع الداكن" : "الوضع الفاتح";
  return (
    <button type="button" className={`theme-toggle ${className}`} onClick={() => set(next)} aria-label={label} title={label}>
      {next === "dark" ? <Moon /> : <Sun />}
    </button>
  );
}
