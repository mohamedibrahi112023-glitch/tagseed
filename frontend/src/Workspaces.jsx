import { useEffect, useState } from "react";
import { api } from "./api.js";
import { ThemeToggle } from "./theme.jsx";

export default function Workspaces({ me, onLogout }) {
  const [list, setList] = useState([]);
  const [live, setLive] = useState(true);
  useEffect(() => {
    api("/workspaces").then(setList).catch(() => {});
    api("/health").then((h) => setLive(h.configured)).catch(() => {});
  }, []);

  return (
    <div className="page">
      <header className="page-top">
        <div className="brand"><img src="/logo.png" alt="" /><span>Tagseed</span></div>
        <div className="top-right">
          {me.plan === "pro"
            ? <span className="pro-badge">Pro</span>
            : <a className="upgrade-link" href="#/plans">جرّب Pro</a>}
          <ThemeToggle className="on-page" />
          <a className="acc-link" href="#/account" aria-label="حسابي والإعدادات">
            <span className="avatar sm" aria-hidden="true">{(me.display_name || me.email).trim().charAt(0).toUpperCase()}</span>
            <span>{me.display_name || me.email}</span>
          </a>
          <button className="btn ghost" onClick={onLogout}>خروج</button>
        </div>
      </header>
      <main className="page-main">
        <h1>{me.display_name ? `أهلًا ${me.display_name}، اختار مساحة العمل` : "اختار مساحة العمل"}</h1>
        {!live && (
          <div className="banner warn" role="alert">
            <div><strong>الخدمة غير مهيّأة بعد</strong>
              <p>ضيف مفتاح API واسم النموذج في ملف backend/.env ثم أعد تشغيل السيرفر. طلباتك مش بتتخصم من الحد اليومي لحد ما الخدمة تشتغل.</p></div>
          </div>
        )}
        <div className="ws-grid">
          {list.map((w) => (
            <div className="ws-card" key={w.id}>
              <h3>{w.title}</h3>
              <p>{w.desc}</p>
              <div className="ws-actions">
                <a className="btn primary" href={`#/chat/${w.id}`}>محادثة</a>
                {w.editor && <a className="btn ghost" href="#/studio">المحرر</a>}
              </div>
            </div>
          ))}
        </div>
      </main>
    </div>
  );
}
