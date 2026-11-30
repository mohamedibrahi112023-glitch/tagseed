// بيظهر بس لو حد عدّى حد الاستخدام العادل المخفي (backend: DAILY_REQUESTS)
export default function Limit() {
  return (
    <div className="auth-wrap">
      <div className="auth-card wide">
        <div className="auth-brand"><img src="/logo.png" alt="" /><span>Tagseed</span></div>
        <h1>استخدمت Tagseed كتير النهارده</h1>
        <p className="hint">Tagseed مجاني، وعلشان يفضل سريع للكل فيه حد استخدام عادل بيتجدد كل يوم. ارجع بكرة، أو اطلب Pro لو محتاج تشتغل أكتر.</p>
        <a className="btn primary" href="#/plans">شوف Pro</a>
        <a className="btn ghost" href="#/">رجوع لمساحات العمل</a>
      </div>
    </div>
  );
}
