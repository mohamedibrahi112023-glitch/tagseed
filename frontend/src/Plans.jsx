import { useEffect, useState } from "react";
import { api } from "./api.js";
import { ThemeToggle } from "./theme.jsx";

const Check = () => (
  <svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
    <path d="M5 12.5l4.5 4.5L19 7.5" />
  </svg>
);

// الخطط: مجاني (الحالي للكل) و Pro. الدفع لسه مش متربط، فـ"عايز Pro" بيسجّل الطلب ونبلّغه بعدين.
export default function Plans({ me, refreshMe }) {
  const [plans, setPlans] = useState([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => { api("/plans").then((d) => setPlans(d.plans)).catch(() => setError("مش قادرين نحمّل الخطط دلوقتي، جرّب تاني")); }, []);

  const wantPro = async () => {
    setBusy(true); setError("");
    try { await api("/me/upgrade", { method: "POST" }); await refreshMe(); } catch (e) { setError(e.message); }
    setBusy(false);
  };

  const cta = (p) => {
    if (p.id === "free") return me.plan === "free" ? <span className="plan-current">خطتك الحالية</span> : null;
    if (me.plan === "pro") return <span className="plan-current">خطتك الحالية</span>;
    if (me.pro_interest) return <p className="plan-wait" role="status">سجّلنا طلبك. هنبلّغك أول ما الاشتراك يتاح.</p>;
    return <button type="button" className="btn primary wide" onClick={wantPro} disabled={busy}>{busy ? "لحظة…" : "عايز Pro"}</button>;
  };

  return (
    <div className="page">
      <header className="page-top">
        <a className="brand" href="#/"><img src="/logo.png" alt="" /><span>Tagseed</span></a>
        <div className="top-right"><ThemeToggle className="on-page" /><a className="btn ghost" href="#/">رجوع لمساحات العمل</a></div>
      </header>
      <main className="page-main plans-page">
        <div className="plans-head">
          <h1>Tagseed مجاني، ولو محتاج أكتر فيه <bdi>Pro</bdi></h1>
          <p>كل حاجة في الموقع متاحة مجانًا من غير عداد. Pro للي بيشتغل عليه كل يوم ومحتاج أقوى نموذج وصور أكتر.</p>
        </div>
        {error && <p className="note err" role="alert">{error}</p>}
        <div className="plans">
          {plans.map((p) => (
            <section key={p.id} className={`plan ${p.id === "pro" ? "featured" : ""}`} aria-labelledby={`plan-${p.id}`}>
              <h2 id={`plan-${p.id}`}>{p.name}</h2>
              <p className="plan-price">
                {p.id === "free" ? <><strong>0</strong> جنيه، على طول</> : p.price ? <><strong>{p.price}</strong> {p.period}</> : "السعر هيتعلن قريب"}
              </p>
              <ul>{p.features.map((f) => <li key={f}><Check />{f}</li>)}</ul>
              <div className="plan-cta">{cta(p)}</div>
            </section>
          ))}
        </div>
      </main>
    </div>
  );
}
