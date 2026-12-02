import asyncio, base64, json, os, re, sqlite3, time, uuid
from contextlib import contextmanager
from urllib.parse import quote
import bcrypt, httpx, jwt
from dotenv import load_dotenv

load_dotenv(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".env"))

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from router import pick_tier
from workspaces import WORKSPACES
# افتراضيًا في جذر المشروع مهما كان المكان اللي اتشغّل منه السيرفر (قبل كده كان بيعمل ملف جديد في كل فولدر)
DB_PATH = os.getenv("DB_PATH") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tagseed_v2.db")
os.makedirs(os.path.dirname(os.path.abspath(DB_PATH)), exist_ok=True)
OPENROUTER_KEY = os.getenv("OPENROUTER_API_KEY", "")
ANTHROPIC_KEY = os.getenv("ANTHROPIC_API_KEY", "")
MAX_TOKENS = int(os.getenv("MAX_TOKENS", "1500"))
LLM_BASE_URL = os.getenv("LLM_BASE_URL", "https://openrouter.ai/api/v1").rstrip("/")
LLM_KEY = os.getenv("LLM_API_KEY", "") or OPENROUTER_KEY
GEMINI_KEY = os.getenv("GEMINI_API_KEY", "")
TAVILY_KEY = os.getenv("TAVILY_API_KEY", "")  # اختياري: بحث الويب للإيجنت (tavily.com)
GEMINI_IMAGE_MODELS = os.getenv("GEMINI_IMAGE_MODELS", "")  # أسماء مفصولة بفاصلة، تُجرَّب بالترتيب
# الحدود دي "استخدام عادل" مخفية عن المستخدم: الموقع مجاني ومفيش عداد، بس بتحمي من الإساءة وتكلفة الـ API
DAILY_IMAGES = int(os.getenv("DAILY_IMAGES", "10"))  # 0 = بدون حد
PRO_DAILY_IMAGES = int(os.getenv("PRO_DAILY_IMAGES", "60"))
# مزوّدين توليد الصور بالترتيب: gemini (محتاج تفعيل الدفع) ثم pollinations (مجاني من غير مفتاح)
IMAGE_PROVIDERS = {p.strip() for p in os.getenv("IMAGE_PROVIDERS", "gemini,pollinations").split(",") if p.strip()}
POLLINATIONS_TOKEN = os.getenv("POLLINATIONS_TOKEN", "")  # اختياري: بيشيل العلامة المائية
# نماذج تحويل النص لكلام، مفصولة بفاصلة وتُجرَّب بالترتيب
TTS_MODELS = os.getenv("TTS_MODELS", "gemini-3.8-flash-lite-tts,gemini-3.1-flash-tts-preview")
TTS_VOICE = os.getenv("TTS_VOICE", "Kore")
DAILY_TTS = int(os.getenv("DAILY_TTS", "60"))  # 0 = بدون حد
PRO_DAILY_TTS = int(os.getenv("PRO_DAILY_TTS", "300"))
# لو في مفتاح Gemini ومفيش أسماء نماذج، نستخدم نماذج شغالة على الخطة المجانية
DEFAULT_MODELS = {"fast": "gemini-3.5-flash-lite", "balanced": "gemini-3-flash-preview", "strong": "gemini-3-flash-preview"}
MODELS = {t: os.getenv(f"MODEL_{t.upper()}", "") or (DEFAULT_MODELS[t] if GEMINI_KEY else "") for t in DEFAULT_MODELS}
ON_VERCEL = bool(os.getenv("VERCEL"))
# Vercel بيرفض أي طلب أو رد أكبر من 4.5 ميجا، فالحدود هناك أصغر
MAX_FILE_MB = float(os.getenv("MAX_FILE_MB", "3" if ON_VERCEL else "10"))
MAX_TOTAL_MB = float(os.getenv("MAX_TOTAL_MB", "3" if ON_VERCEL else "15"))
TTS_MAX_CHARS = int(os.getenv("TTS_MAX_CHARS", "900" if ON_VERCEL else "2500"))
JWT_SECRET = os.getenv("JWT_SECRET", "dev-secret-change-me")
DAILY_REQUESTS = int(os.getenv("DAILY_REQUESTS", "100"))  # 0 = بدون حد
PRO_DAILY_REQUESTS = int(os.getenv("PRO_DAILY_REQUESTS", "1000"))
SIGNUPS_PER_IP_DAY = int(os.getenv("SIGNUPS_PER_IP_DAY", "5"))
# حماية الدخول من تجربة كلمات مرور كتير: محاولات فاشلة في ربع الساعة لكل حساب ولكل جهاز
LOGIN_FAILS_PER_EMAIL = int(os.getenv("LOGIN_FAILS_PER_EMAIL", "8"))
LOGIN_FAILS_PER_IP = int(os.getenv("LOGIN_FAILS_PER_IP", "30"))
LOGIN_WINDOW_SEC = 15 * 60
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
# على السيرفر الحقيقي (ENV=production) ممنوع نشتغل بمفتاح الجلسات الافتراضي: أي حد كان هيقدر يزوّر جلسة
if (os.getenv("ENV") == "production" or ON_VERCEL) and JWT_SECRET == "dev-secret-change-me":
    raise RuntimeError("JWT_SECRET لازم يتغيّر قبل النشر")
CORS_ORIGINS = [o.strip() for o in os.getenv("CORS_ORIGINS", "http://localhost:5173").split(",") if o.strip()]

app = FastAPI(title="Tagseed API")
app.add_middleware(CORSMiddleware, allow_origins=CORS_ORIGINS,
                   allow_methods=["*"], allow_headers=["*"])
bearer = HTTPBearer(auto_error=False)

# عميل HTTP واحد لكل نسخة سيرفر: إعادة استخدام الاتصالات مع Gemini بدل ما كل طلب يفتح TLS جديد
_http: httpx.AsyncClient | None = None


def http() -> httpx.AsyncClient:
    global _http
    if _http is None:
        _http = httpx.AsyncClient(limits=httpx.Limits(max_connections=200, max_keepalive_connections=50))
    return _http


# ---------- قاعدة البيانات ----------
# محليًا: ملف SQLite. على الاستضافة (Vercel): Postgres من DATABASE_URL، لأن ملفات السيرفر هناك مش بتفضل.
# الاستعلامات مكتوبة مرة واحدة بعلامة ? وبتتحوّل لـ %s في Postgres.
DATABASE_URL = os.getenv("DATABASE_URL") or os.getenv("POSTGRES_URL") or ""
PG = DATABASE_URL.startswith(("postgres://", "postgresql://"))
if ON_VERCEL and not PG:
    raise RuntimeError("على Vercel لازم قاعدة بيانات Postgres: Storage ← Neon، وبعدها DATABASE_URL بيتضاف لوحده")


class Row(dict):
    """صف بيتقري بالاسم أو بالرقم، زي sqlite3.Row."""
    def __getitem__(self, k):
        return list(self.values())[k] if isinstance(k, int) else super().__getitem__(k)


if PG:
    from psycopg_pool import ConnectionPool

    def _configure_conn(conn):
        # Neon بيستخدم pgbouncer (رابط "-pooler"): الـ prepared statements بتتكسر فيه، فبنقفلها
        conn.prepare_threshold = None

    # كل نسخة سيرفر بتفتح عدد صغير من الاتصالات، والـ pooler بيجمعهم. ده بيحمي Neon من نفاد الاتصالات لما النسخ تتكاثر
    _pool = ConnectionPool(DATABASE_URL, min_size=0, max_size=int(os.getenv("DB_POOL_MAX", "5")), open=True,
                           configure=_configure_conn, max_idle=60)

    def _pg_rows(cursor):
        names = [d.name for d in cursor.description or []]
        return lambda values: Row(zip(names, values))

    class _PgConn:
        def __init__(self, conn):
            self.conn = conn

        def execute(self, sql: str, args=()):
            cur = self.conn.cursor(row_factory=_pg_rows)
            cur.execute(sql.replace("?", "%s"), tuple(args) if args else None)
            return cur

    @contextmanager
    def db():
        with _pool.connection() as conn:  # commit لو كله تمام، rollback لو حصل خطأ
            yield _PgConn(conn)
else:
    @contextmanager
    def db():
        conn = sqlite3.connect(DB_PATH)
        conn.row_factory = sqlite3.Row
        try:
            yield conn
            conn.commit()
        except BaseException:
            conn.rollback()
            raise
        finally:
            conn.close()


USER_COLUMNS = {  # أعمدة اتضافت بعد أول نسخة، علشان قواعد البيانات القديمة تتحدّث لوحدها
    "usage_day": "TEXT", "usage_count": "INTEGER NOT NULL DEFAULT 0", "img_day": "TEXT",
    "img_count": "INTEGER NOT NULL DEFAULT 0", "tts_day": "TEXT", "tts_count": "INTEGER NOT NULL DEFAULT 0",
    "display_name": "TEXT NOT NULL DEFAULT ''", "home_ws": "TEXT NOT NULL DEFAULT ''",
    "token_ver": "INTEGER NOT NULL DEFAULT 0",  # بيزيد مع تغيير كلمة المرور فيلغي الجلسات القديمة
    "role": "TEXT NOT NULL DEFAULT ''", "country": "TEXT NOT NULL DEFAULT ''", "terms_at": "DOUBLE PRECISION",
    "pro_interest": "DOUBLE PRECISION",  # وقت ما المستخدم طلب الترقية (قبل ما الدفع يشتغل)
}


def init_db():
    serial, num, blob = ("BIGSERIAL", "BIGINT", "BYTEA") if PG else ("INTEGER", "INTEGER", "BLOB")
    auto = "" if PG else " AUTOINCREMENT"
    with db() as c:
        existing_names: set[str] = set()
        existing_cols: set[tuple[str, str]] = set()
        if PG:  # قراءة واحدة للكتالوج: الجداول والإندكسات والأعمدة الموجودة
            existing_names = {r["relname"] for r in c.execute(
                "SELECT c.relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace "
                "WHERE n.nspname='public' AND c.relkind IN ('r','i')")}
            existing_cols = {(r["table_name"], r["column_name"]) for r in c.execute(
                "SELECT table_name, column_name FROM information_schema.columns WHERE table_schema='public'")}
        for stmt in [
            f"""CREATE TABLE IF NOT EXISTS users(id {serial} PRIMARY KEY{auto}, email TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL, trials_used INTEGER NOT NULL DEFAULT 0,
                subscribed INTEGER NOT NULL DEFAULT 0, created DOUBLE PRECISION)""",
            "CREATE TABLE IF NOT EXISTS signups(ip TEXT, created DOUBLE PRECISION)",
            "CREATE TABLE IF NOT EXISTS login_fails(email TEXT, ip TEXT, created DOUBLE PRECISION)",
            "CREATE INDEX IF NOT EXISTS login_fails_email ON login_fails(email, created)",
            "CREATE INDEX IF NOT EXISTS login_fails_ip ON login_fails(ip, created)",
            f"""CREATE TABLE IF NOT EXISTS conversations(id TEXT PRIMARY KEY, user_id {num} NOT NULL,
                workspace TEXT NOT NULL, title TEXT, created DOUBLE PRECISION)""",
            f"""CREATE TABLE IF NOT EXISTS messages(id {serial} PRIMARY KEY{auto}, conversation_id TEXT NOT NULL,
                role TEXT, content TEXT, model TEXT, created DOUBLE PRECISION)""",
            f"""CREATE TABLE IF NOT EXISTS attachments(id TEXT PRIMARY KEY, message_id {num} NOT NULL, name TEXT NOT NULL,
                mime TEXT NOT NULL, size INTEGER NOT NULL, data {blob} NOT NULL)""",
            "CREATE INDEX IF NOT EXISTS attachments_message ON attachments(message_id)",
            "CREATE INDEX IF NOT EXISTS messages_conversation ON messages(conversation_id)",
            "CREATE INDEX IF NOT EXISTS messages_conv_id ON messages(conversation_id, id)",
            "CREATE INDEX IF NOT EXISTS conversations_user ON conversations(user_id, workspace)",
            "CREATE INDEX IF NOT EXISTS conversations_user_created ON conversations(user_id, workspace, created)",
            "CREATE INDEX IF NOT EXISTS login_fails_created ON login_fails(created)",
            "CREATE INDEX IF NOT EXISTS signups_ip_created ON signups(ip, created)",
        ]:
            # على Postgres نسأل الأول: لو الجدول/الإندكس موجود مش بنبعت أي أمر، لأن أوامر الـ DDL بتاخد أقفال على الجدول
            # وده كان بيحصل مع كل نسخة سيرفر جديدة (cold start) ومع الطلبات المتوازية
            m = re.search(r"CREATE (TABLE|INDEX) IF NOT EXISTS (\w+)", stmt)
            if PG and m and m.group(2) in existing_names:
                continue
            c.execute(stmt)
        extra = {"users": USER_COLUMNS, "attachments": {"created": "DOUBLE PRECISION", "blob_url": "TEXT"}}
        for table, columns in extra.items():
            if PG:
                for col, typ in columns.items():
                    if (table, col) not in existing_cols:
                        c.execute(f"ALTER TABLE {table} ADD COLUMN {col} {typ}")
            else:
                have = {r[1] for r in c.execute(f"PRAGMA table_info({table})")}
                for col, typ in columns.items():
                    if col not in have:
                        c.execute(f"ALTER TABLE {table} ADD COLUMN {col} {typ}")


init_db()


def client_ip(request: Request) -> str:
    """IP المستخدم الحقيقي ورا بروكسي الاستضافة (Vercel)."""
    forwarded = request.headers.get("x-real-ip") or request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    return forwarded or (request.client.host if request.client else "unknown")


# ---------- auth ----------
class AuthIn(BaseModel):
    email: str = Field(max_length=200)
    password: str = Field(min_length=1, max_length=200)


# لازم تطابق ROLES في frontend/src/profile.js
ROLES = {"student", "designer", "developer", "creator", "researcher", "business", "other"}


class RegisterIn(AuthIn):
    display_name: str = Field(max_length=60)
    role: str = ""
    country: str = Field(default="", max_length=60)
    accept_terms: bool = False


def clean_profile(role: str | None, country: str | None):
    if role and role not in ROLES:
        raise HTTPException(400, "اختار نوع مستخدم من القائمة")
    return (role or "").strip(), (country or "").strip()


def pw_bytes(password: str) -> bytes:
    """bcrypt 5 بيرفض أكتر من 72 بايت (كلمة مرور عربي 37 حرف كانت بتوقع السيرفر بخطأ 500).
    القص لـ 72 هو نفس سلوك النسخ القديمة، فكلمات المرور المحفوظة قبل كده بتفضل شغالة."""
    return password.encode()[:72]


def make_token(uid: int, ver: int = 0) -> str:
    return jwt.encode({"sub": str(uid), "ver": ver, "exp": int(time.time()) + 30 * 86400}, JWT_SECRET, algorithm="HS256")


def current_user(cred: HTTPAuthorizationCredentials | None = Depends(bearer)):
    if not cred:
        raise HTTPException(401, "سجّل الدخول أولًا")
    try:
        claims = jwt.decode(cred.credentials, JWT_SECRET, algorithms=["HS256"])
        uid, ver = int(claims["sub"]), int(claims.get("ver", 0))
    except (jwt.PyJWTError, ValueError, KeyError):
        raise HTTPException(401, "انتهت الجلسة، سجّل الدخول مرة أخرى")
    with db() as c:
        u = c.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()
    if not u:
        raise HTTPException(401, "الحساب غير موجود")
    if ver != u["token_ver"]:
        raise HTTPException(401, "انتهت الجلسة، سجّل الدخول مرة أخرى")
    return u


def today() -> str:
    return time.strftime("%Y-%m-%d")


# (عمود اليوم، عمود العدد، حد المجاني، حد Pro، كود الخطأ). Pro = عمود subscribed في users
QUOTA = {"chat": ("usage_day", "usage_count", lambda: DAILY_REQUESTS, lambda: PRO_DAILY_REQUESTS, "daily_limit"),
         "img": ("img_day", "img_count", lambda: DAILY_IMAGES, lambda: PRO_DAILY_IMAGES, "daily_image_limit"),
         "tts": ("tts_day", "tts_count", lambda: DAILY_TTS, lambda: PRO_DAILY_TTS, "daily_voice_limit")}
UNLIMITED = 10 ** 9  # الحد 0 معناه بدون حد


def is_pro(u) -> bool:
    return bool(u["subscribed"])


def left(u, kind="chat"):
    day_col, cnt_col, free, pro, _ = QUOTA[kind]
    limit = pro() if is_pro(u) else free()
    if limit == 0:
        return None
    used = u[cnt_col] if u[day_col] == today() else 0
    return max(0, limit - used)


@app.post("/api/auth/register")
def register(body: RegisterIn, request: Request):
    email = body.email.strip().lower()
    name = body.display_name.strip()
    if len(name) < 2:
        raise HTTPException(400, "اكتب اسمك (حرفين على الأقل)")
    if not EMAIL_RE.match(email):
        raise HTTPException(400, "اكتب بريدًا إلكترونيًا صحيحًا")
    if len(body.password) < 8:
        raise HTTPException(400, "كلمة المرور لازم تكون 8 حروف على الأقل")
    if not body.accept_terms:
        raise HTTPException(400, "لازم توافق على شروط الاستخدام")
    role, country = clean_profile(body.role, body.country)
    ip = client_ip(request)
    now = time.time()
    with db() as c:
        n = c.execute("SELECT COUNT(*) FROM signups WHERE ip=? AND created>?", (ip, now - 86400)).fetchone()[0]
        if n >= SIGNUPS_PER_IP_DAY:
            raise HTTPException(429, "عدد كبير من التسجيلات من نفس الجهاز، جرّب لاحقًا")
        if c.execute("SELECT 1 FROM users WHERE email=?", (email,)).fetchone():
            raise HTTPException(409, "البريد ده مسجّل بالفعل")
        h = bcrypt.hashpw(pw_bytes(body.password), bcrypt.gensalt()).decode()
        uid = c.execute("INSERT INTO users(email,password_hash,created,display_name,role,country,terms_at) "
                        "VALUES(?,?,?,?,?,?,?) RETURNING id", (email, h, now, name, role, country, now)).fetchone()[0]
        c.execute("INSERT INTO signups(ip,created) VALUES(?,?)", (ip, now))
    return {"token": make_token(uid, 0)}


# بنقارن بيها لو الحساب مش موجود، علشان وقت الرد يبقى واحد وما حدش يعرف الإيميلات المسجّلة من سرعة الرد
_DUMMY_HASH = bcrypt.hashpw(b"tagseed-dummy-password", bcrypt.gensalt())


@app.post("/api/auth/login")
def login(body: AuthIn, request: Request):
    email, ip, now = body.email.strip().lower(), client_ip(request), time.time()
    since = now - LOGIN_WINDOW_SEC
    # العدّ في قاعدة البيانات مش في الذاكرة، علشان على Vercel كل طلب ممكن يروح لنسخة سيرفر مختلفة
    with db() as c:
        by_email = c.execute("SELECT COUNT(*) FROM login_fails WHERE email=? AND created>?", (email, since)).fetchone()[0]
        by_ip = c.execute("SELECT COUNT(*) FROM login_fails WHERE ip=? AND created>?", (ip, since)).fetchone()[0]
        if by_email >= LOGIN_FAILS_PER_EMAIL or by_ip >= LOGIN_FAILS_PER_IP:
            raise HTTPException(429, "محاولات دخول كتير غلط. استنى ربع ساعة وجرّب تاني")
        u = c.execute("SELECT * FROM users WHERE email=?", (email,)).fetchone()
    ok = bcrypt.checkpw(pw_bytes(body.password), u["password_hash"].encode() if u else _DUMMY_HASH)
    with db() as c:
        if not (u and ok):
            c.execute("INSERT INTO login_fails(email,ip,created) VALUES(?,?,?)", (email, ip, now))
            c.execute("DELETE FROM login_fails WHERE created<?", (now - 86400,))  # تنضيف القديم
            raise_after = True
        else:
            c.execute("DELETE FROM login_fails WHERE email=?", (email,))  # دخل صح: نصفّر العداد
            raise_after = False
    if raise_after:  # بره الـ with علشان المحاولة الفاشلة تتسجّل فعلًا (الخطأ جوّه كان هيعمل rollback)
        raise HTTPException(400, "البريد أو كلمة المرور غير صحيحة")
    return {"token": make_token(u["id"], u["token_ver"])}


@app.get("/api/me")
def me(u=Depends(current_user)):
    with db() as c:
        convs = c.execute("SELECT COUNT(*) FROM conversations WHERE user_id=?", (u["id"],)).fetchone()[0]
    return {"email": u["email"], "display_name": u["display_name"], "home_ws": u["home_ws"],
            "role": u["role"], "country": u["country"],
            "created": u["created"], "conversations": convs,
            "plan": "pro" if is_pro(u) else "free", "pro_interest": bool(u["pro_interest"]),
            # الحدود مخفية في الواجهة (استخدام عادل)، بس بنرجّعها للعملاء القديمة
            "requests_left": left(u), "daily_limit": PRO_DAILY_REQUESTS if is_pro(u) else DAILY_REQUESTS,
            "images_left": left(u, "img"), "daily_images": PRO_DAILY_IMAGES if is_pro(u) else DAILY_IMAGES}


# ---------- الخطط ----------
PLANS = [
    {"id": "free", "name": "مجاني", "price": "0", "period": "", "features": [
        "كل مساحات العمل السبعة", "بحث على النت وصور من الشات", "اختيار تلقائي للنموذج حسب الطلب",
        "استخدام يومي عادل من غير عداد"]},
    {"id": "pro", "name": "Pro", "price": "", "period": "شهريًا", "features": [
        "أقوى نموذج في كل رد", "صور أكتر كل يوم", "أولوية وقت الضغط", "استخدام أكبر بكتير قبل أي تهدئة"]},
]


@app.get("/api/plans")
def plans(response: Response):
    """الخطط للويب والتطبيق. السعر فاضي لحد ما الدفع يتربط."""
    response.headers["Cache-Control"] = PUBLIC_CACHE
    return {"plans": PLANS, "checkout": False}


@app.post("/api/me/upgrade")
def upgrade(u=Depends(current_user)):
    """الدفع لسه مش متربط: بنسجل إن المستخدم عايز Pro علشان نبلّغه أول ما يتاح."""
    if is_pro(u):
        return {"status": "pro"}
    with db() as c:
        c.execute("UPDATE users SET pro_interest=? WHERE id=?", (time.time(), u["id"]))
    return {"status": "waitlist"}


# ---------- الحساب والإعدادات ----------
class ProfileIn(BaseModel):
    display_name: str | None = Field(default=None, max_length=60)
    home_ws: str | None = None
    role: str | None = None
    country: str | None = Field(default=None, max_length=60)


class PasswordIn(BaseModel):
    current: str = Field(min_length=1, max_length=200)
    new: str = Field(min_length=1, max_length=200)


class ConfirmIn(BaseModel):
    password: str = Field(min_length=1, max_length=200)


def check_password(u, password: str):
    if not bcrypt.checkpw(pw_bytes(password), u["password_hash"].encode()):
        raise HTTPException(400, "كلمة المرور الحالية غير صحيحة")


@app.patch("/api/me")
def update_profile(body: ProfileIn, u=Depends(current_user)):
    fields = {}
    if body.display_name is not None:
        fields["display_name"] = body.display_name.strip()
    if body.home_ws is not None:
        if body.home_ws and body.home_ws not in WORKSPACES:
            raise HTTPException(400, "مساحة عمل غير معروفة")
        fields["home_ws"] = body.home_ws
    if body.role is not None:
        fields["role"] = clean_profile(body.role, None)[0]
    if body.country is not None:
        fields["country"] = body.country.strip()
    if fields:
        with db() as c:
            c.execute(f"UPDATE users SET {', '.join(f'{k}=?' for k in fields)} WHERE id=?", (*fields.values(), u["id"]))
    return {"ok": True}


@app.post("/api/me/password")
def change_password(body: PasswordIn, u=Depends(current_user)):
    check_password(u, body.current)
    if len(body.new) < 8:
        raise HTTPException(400, "كلمة المرور الجديدة لازم تكون 8 حروف على الأقل")
    h = bcrypt.hashpw(pw_bytes(body.new), bcrypt.gensalt()).decode()
    ver = u["token_ver"] + 1
    with db() as c:
        c.execute("UPDATE users SET password_hash=?, token_ver=? WHERE id=?", (h, ver, u["id"]))
    return {"token": make_token(u["id"], ver)}  # الجهاز الحالي يكمّل، والباقي يخرج


@app.delete("/api/me/conversations")
def clear_conversations(u=Depends(current_user)):
    with db() as c:
        urls = delete_attachments_of(c, "conversation_id IN (SELECT id FROM conversations WHERE user_id=?)", (u["id"],))
        c.execute("DELETE FROM messages WHERE conversation_id IN (SELECT id FROM conversations WHERE user_id=?)", (u["id"],))
        n = c.execute("DELETE FROM conversations WHERE user_id=?", (u["id"],)).rowcount
    blob_delete(urls)
    return {"deleted": n}


@app.post("/api/me/delete")
def delete_account(body: ConfirmIn, u=Depends(current_user)):
    check_password(u, body.password)
    with db() as c:
        urls = delete_attachments_of(c, "conversation_id IN (SELECT id FROM conversations WHERE user_id=?)", (u["id"],))
        c.execute("DELETE FROM messages WHERE conversation_id IN (SELECT id FROM conversations WHERE user_id=?)", (u["id"],))
        c.execute("DELETE FROM conversations WHERE user_id=?", (u["id"],))
        c.execute("DELETE FROM users WHERE id=?", (u["id"],))
    blob_delete(urls)
    return {"ok": True}


PUBLIC_CACHE = "public, max-age=60, s-maxage=600, stale-while-revalidate=3600"  # بيانات ثابتة: الـ CDN يخدمها بدل الدالة


@app.get("/api/workspaces")
def workspaces(response: Response):
    # معلومات ثابتة وغير حساسة، فمفيش داعي تتطلب تسجيل دخول ولا تتعمل من الدالة كل مرة
    response.headers["Cache-Control"] = PUBLIC_CACHE
    return [{"id": k, "title": v["title"], "desc": v["desc"], "editor": v["editor"]} for k, v in WORKSPACES.items()]


# ---------- حد الاستخدام اليومي ----------
def take_quota(uid: int, kind: str = "chat") -> bool:
    """يخصم وحدة من حد اليوم بشكل ذري. يرفع 429 لو خلص الحد."""
    day_col, cnt_col, free, pro, code = QUOTA[kind]
    if free() == 0 and pro() == 0:
        return False
    d = today()
    with db() as c:  # الحد حسب الخطة بيتقرا من نفس الصف، فالخصم ذرّي من غير قراءة قبله
        cur = c.execute(
            f"UPDATE users SET {cnt_col} = CASE WHEN {day_col}=? THEN {cnt_col}+1 ELSE 1 END, {day_col}=? "
            f"WHERE id=? AND (COALESCE({day_col},'')<>? OR {cnt_col} < CASE WHEN subscribed=1 THEN ? ELSE ? END)",
            (d, d, uid, d, pro() or UNLIMITED, free() or UNLIMITED))
        if cur.rowcount == 0:
            raise HTTPException(429, code)
        return True


def refund_quota(uid: int, kind: str = "chat"):
    day_col, cnt_col = QUOTA[kind][:2]
    with db() as c:
        c.execute(f"UPDATE users SET {cnt_col}={cnt_col}-1 WHERE id=? AND {day_col}=? AND {cnt_col}>0", (uid, today()))


# ---------- المرفقات ----------
MAX_FILES = 5  # MAX_FILE_MB و MAX_TOTAL_MB في أول الملف (أصغر على Vercel)
# كل رد بيعيد قراءة ملفات آخر الرسايل من قاعدة البيانات وبيبعتها للنموذج. بنحصرها في آخر كام رسالة علشان التكلفة والحجم
CONTEXT_FILE_MSGS = int(os.getenv("CONTEXT_FILE_MSGS", "4"))
CONV_LIST_LIMIT = int(os.getenv("CONV_LIST_LIMIT", "100"))  # أحدث المحادثات في القايمة الجانبية
TEXT_EXT = {".txt", ".md", ".csv", ".json", ".xml", ".html", ".css", ".js", ".jsx", ".ts", ".tsx", ".py", ".java",
            ".c", ".cpp", ".h", ".cs", ".go", ".rs", ".php", ".rb", ".sql", ".yaml", ".yml", ".log", ".ini", ".sh"}
IMAGE_MIMES = {"image/png", "image/jpeg", "image/webp", "image/gif", "image/heic", "image/heif"}
AUDIO_MIMES = {"audio/wav", "audio/x-wav", "audio/mpeg", "audio/mp3", "audio/ogg", "audio/flac", "audio/aac", "audio/aiff"}


class AttachmentIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    mime: str = Field(default="", max_length=100)
    data: str = Field(max_length=int(MAX_FILE_MB * 1024 * 1024 * 1.4))  # base64


def att_kind(mime: str, name: str) -> str | None:
    """نوع المرفق كما يفهمه النموذج: image / pdf / audio / text، أو None لو مش مدعوم."""
    ext = os.path.splitext(name.lower())[1]
    if mime in IMAGE_MIMES:
        return "image"
    if mime == "application/pdf" or ext == ".pdf":
        return "pdf"
    if mime in AUDIO_MIMES:
        return "audio"
    if mime.startswith("text/") or mime in {"application/json", "application/xml", "application/javascript"} or ext in TEXT_EXT:
        return "text"
    return None


def norm_mime(kind: str, mime: str) -> str:
    """الـ MIME اللي بيتخزّن ويتبعت للمتصفح لازم يطابق نوع الملف الفعلي، مش اللي بعته العميل.
    مثال: ملف اسمه x.pdf بـ MIME = text/html كان بيترجع كصفحة HTML على نفس الدومين."""
    if kind == "pdf":
        return "application/pdf"
    if kind == "text":
        return "text/plain"
    return mime  # image / audio: بيتفلتروا قبل كده على قايمة MIME مسموحة


def decode_attachments(items: list[AttachmentIn]) -> list[dict]:
    if len(items) > MAX_FILES:
        raise HTTPException(400, f"أقصى عدد مرفقات في الرسالة {MAX_FILES}")
    out, total = [], 0
    for a in items:
        kind = att_kind(a.mime, a.name)
        if not kind:
            raise HTTPException(400, f"نوع الملف «{a.name}» مش مدعوم. المدعوم: صور، PDF، صوت، وملفات نصية وأكواد")
        try:
            raw = base64.b64decode(a.data, validate=True)
        except ValueError:
            raise HTTPException(400, f"الملف «{a.name}» تالف")
        if len(raw) > MAX_FILE_MB * 1024 * 1024:
            raise HTTPException(400, f"الملف «{a.name}» أكبر من {MAX_FILE_MB:g} ميجا")
        total += len(raw)
        out.append({"name": a.name, "mime": norm_mime(kind, a.mime), "kind": kind, "data": raw})
    if total > MAX_TOTAL_MB * 1024 * 1024:
        raise HTTPException(400, f"مجموع المرفقات أكبر من {MAX_TOTAL_MB:g} ميجا")
    return out


def as_text(att: dict) -> str:
    return f"[ملف مرفق: {att['name']}]\n{att['data'].decode('utf-8', errors='replace')[:100_000]}"


ATT_INSERT = "INSERT INTO attachments(id,message_id,name,mime,size,data,created,blob_url) VALUES(?,?,?,?,?,?,?,?)"


# ---------- تخزين الملفات: Vercel Blob (خاص) ----------
# لو BLOB_READ_WRITE_TOKEN متضبط، الملف بيروح للـ Blob والـ DB بيحفظ الرابط بس (data فاضي).
# من غيره الملفات بتفضل في Postgres زي قبل كده. الـ API والـ headers زي ما بيستخدمها @vercel/blob (الإصدار 13).
BLOB_TOKEN = os.getenv("BLOB_READ_WRITE_TOKEN", "")
BLOB_API = os.getenv("VERCEL_BLOB_API_URL", "https://vercel.com/api/blob").rstrip("/")
BLOB_API_VERSION = "13"
# الـ store ID بيتاخد من التوكن: vercel_blob_rw_<storeId>_<secret>
BLOB_STORE_ID = BLOB_TOKEN.split("_")[3] if BLOB_TOKEN.count("_") >= 4 else ""


def blob_headers(extra: dict | None = None) -> dict:
    return {"authorization": f"Bearer {BLOB_TOKEN}", "x-api-version": BLOB_API_VERSION,
            "x-vercel-blob-store-id": BLOB_STORE_ID, **(extra or {})}


async def blob_put(raw: bytes, mime: str) -> str:
    """يرفع ملف خاص ويرجّع رابطه. لو فشل بنرفع 502 بدل ما نكمّل من غير ملف."""
    key = f"attachments/{uuid.uuid4().hex}"
    try:
        r = await http().put(f"{BLOB_API}/", params={"pathname": key}, content=raw, timeout=60,
                             headers=blob_headers({"x-content-type": mime or "application/octet-stream",
                                                   "x-vercel-blob-access": "private", "x-add-random-suffix": "0",
                                                   "x-content-length": str(len(raw))}))
    except httpx.HTTPError as e:
        print(f"[blob put error] {type(e).__name__}")
        raise HTTPException(502, "تعذّر حفظ الملف دلوقتي، جرّب تاني")
    if r.status_code != 200:
        print(f"[blob put error] {r.status_code}: {r.text[:300]}")
        raise HTTPException(502, "تعذّر حفظ الملف دلوقتي، جرّب تاني")
    return r.json()["url"]


async def blob_get(url: str) -> bytes:
    r = await http().get(url, headers={"authorization": f"Bearer {BLOB_TOKEN}"}, timeout=30)
    if r.status_code != 200:
        print(f"[blob get error] {r.status_code}")
        raise HTTPException(502, "تعذّر قراءة الملف دلوقتي")
    return r.content


def blob_delete(urls: list[str]):
    """بيمسح ملفات من الـ Blob. بيتنادى بعد ما الـ DB يتعمله commit. الفشل بيتسجّل بس، والـ DB هو المرجع."""
    urls = [u for u in urls if u]
    if not (BLOB_TOKEN and urls):
        return
    try:
        r = httpx.post(f"{BLOB_API}/delete", headers=blob_headers({"content-type": "application/json"}),
                       json={"urls": urls}, timeout=20)
        if r.status_code != 200:
            print(f"[blob delete error] {r.status_code}: {r.text[:300]}")
    except httpx.HTTPError as e:
        print(f"[blob delete error] {type(e).__name__}")


async def store_bytes(raw: bytes, mime: str, blob_urls: list[str]) -> tuple[bytes, str | None]:
    """يرجّع (اللي يتكتب في عمود data، رابط الـ Blob). blob_urls بيتسجّل فيه كل رفعة علشان الـ rollback يمسحها."""
    if not BLOB_TOKEN:
        return raw, None
    url = await blob_put(raw, mime)
    blob_urls.append(url)
    return b"", url


def delete_attachments_of(c, where: str, args: tuple) -> list[str]:
    """بيمسح المرفقات من الـ DB ويرجّع روابط الـ Blob بتاعتها عشان تتمسح بعد الـ commit."""
    urls = [r["blob_url"] for r in c.execute(
        f"SELECT blob_url FROM attachments WHERE blob_url IS NOT NULL AND message_id IN (SELECT id FROM messages WHERE {where})", args)]
    c.execute(f"DELETE FROM attachments WHERE message_id IN (SELECT id FROM messages WHERE {where})", args)
    return urls


# ---------- صور من الشات ----------
# النموذج بيكتب [[IMAGE: وصف إنجليزي]] لما المستخدم يطلب صورة (workspaces.py: IMAGE_TOOL)
IMAGE_TAG_RE = re.compile(r"\[\[\s*IMAGE\s*:\s*(.+?)\]\]", re.S | re.I)
# طلب صريح لصورة (شبكة أمان لو النموذج نسي العلامة)
IMAGE_ASK_RE = re.compile(
    r"(اعمل|اعملي|اعملى|ولّد|ولد|ولدي|ارسم|ارسمي|ارسملي|صمم|صمّم|صممي|صمملي|طلع|طلعلي|هات|هاتلي|وريني|ورّيني|عايز اشوف|عايزة اشوف)"
    r"[^.؟?!\n]{0,40}(صورة|صوره|صور|رسمة|رسمه|تصميم|لوجو|شعار)"
    r"|\b(generate|create|draw|make|show)\b[^.?!\n]{0,40}\b(image|picture|photo|drawing|logo)\b", re.I)


DETAIL_SUFFIX = (". Highly detailed, sharp focus, crisp fine details and textures, professional photography, "
                 "high resolution, no text, no watermark.")


def strip_image_tags(text: str) -> str:
    return re.sub(r"\n{3,}", "\n\n", IMAGE_TAG_RE.sub("", text)).strip()


async def make_image(prompt: str) -> tuple[str, bytes] | None:
    """يولّد صورة من وصف إنجليزي بنفس ترتيب المزوّدين في /api/images. يرجّع (mime, bytes) أو None."""
    full = f"{prompt[:1500]}{DETAIL_SUFFIX}"
    models = [m.strip() for m in GEMINI_IMAGE_MODELS.split(",") if m.strip()] if GEMINI_KEY else []
    url = await gemini_image(models, [{"text": full}]) if "gemini" in IMAGE_PROVIDERS and models else None
    if not url and "pollinations" in IMAGE_PROVIDERS:
        url = await pollinations_image(full)
    if not url:
        return None
    head, data = url.split(",", 1)
    return head[5:].split(";")[0], base64.b64decode(data)


# ---------- chat ----------
class ChatIn(BaseModel):
    message: str = Field(default="", max_length=8000)
    conversation_id: str | None = None
    workspace: str = "general"
    attachments: list[AttachmentIn] = []


def provider_for(model: str):
    """يحدد المزوّد حسب اسم النموذج والمفاتيح المتاحة. None يعني الخدمة غير مهيّأة."""
    if not model:
        return None
    if GEMINI_KEY and model.startswith("gemini"):
        return "gemini"
    if ANTHROPIC_KEY and model.startswith("claude-"):
        return "anthropic"
    if LLM_KEY:
        return "openai"
    return None


BUSY_MSG = "النموذج عليه ضغط دلوقتي (حد الطلبات في الدقيقة). استنى دقيقة وجرّب تاني"


async def gemini_generate(model: str, body: dict, raise_busy: bool = False, timeout: float = 180):
    """استدعاء Gemini generateContent. يرجّع JSON أو None لو فشل (مع طباعة السبب في السيرفر).
    raise_busy: لو المزوّد رجّع 429 (حد الدقيقة) نبلّغ المستخدم بدل رسالة خطأ عامة."""
    r = await http().post(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
        headers={"x-goog-api-key": GEMINI_KEY, "content-type": "application/json"}, json=body, timeout=timeout)
    if r.status_code != 200:
        print(f"[gemini error] {model} -> {r.status_code}: {r.text[:500]}")
        if raise_busy and r.status_code in (429, 503):
            raise HTTPException(503, BUSY_MSG)
        return None
    return r.json()


def b64(raw: bytes) -> str:
    return base64.b64encode(raw).decode()


def gemini_parts(m: dict) -> list[dict]:
    atts = m.get("atts") or []
    parts = [{"text": m["content"]}] if m["content"] else []
    if not parts and any(a["kind"] == "audio" for a in atts):
        parts.append({"text": "(رسالة صوتية من المستخدم: استمع لها ورد عليها)"})
    for a in atts:
        parts.append({"text": as_text(a)} if a["kind"] == "text" else {"inlineData": {"mimeType": a["mime"], "data": b64(a["data"])}})
    return parts or [{"text": "."}]


def anthropic_content(m: dict):
    atts = m.get("atts") or []
    if not atts:
        return m["content"]
    blocks = []
    for a in atts:
        if a["kind"] == "image" and a["mime"] in {"image/png", "image/jpeg", "image/webp", "image/gif"}:
            blocks.append({"type": "image", "source": {"type": "base64", "media_type": a["mime"], "data": b64(a["data"])}})
        elif a["kind"] == "pdf":
            blocks.append({"type": "document", "source": {"type": "base64", "media_type": "application/pdf", "data": b64(a["data"])}})
        elif a["kind"] == "text":
            blocks.append({"type": "text", "text": as_text(a)})
        else:
            raise HTTPException(400, f"النموذج الحالي مش بيدعم الملف «{a['name']}»")
    if m["content"]:
        blocks.append({"type": "text", "text": m["content"]})
    return blocks


def openai_content(m: dict):
    atts = m.get("atts") or []
    if not atts:
        return m["content"]
    blocks = [{"type": "text", "text": m["content"]}] if m["content"] else []
    for a in atts:
        if a["kind"] == "image":
            blocks.append({"type": "image_url", "image_url": {"url": f"data:{a['mime']};base64,{b64(a['data'])}"}})
        elif a["kind"] == "text":
            blocks.append({"type": "text", "text": as_text(a)})
        else:
            raise HTTPException(400, f"النموذج الحالي مش بيدعم الملف «{a['name']}»")
    return blocks


async def call_llm(provider: str, model: str, system: str, history: list[dict]) -> str:
    while history and history[0]["role"] != "user":
        history = history[1:]
    if provider == "gemini":
        data = await gemini_generate(model, {
            "systemInstruction": {"parts": [{"text": system}]},
            "contents": [{"role": "user" if m["role"] == "user" else "model", "parts": gemini_parts(m)} for m in history],
            "generationConfig": {"maxOutputTokens": MAX_TOKENS}}, raise_busy=True)
        if data is None:
            raise HTTPException(502, "مزوّد النموذج رجّع خطأ. راجع المفتاح واسم النموذج في ملف .env")
        parts = ((data.get("candidates") or [{}])[0].get("content") or {}).get("parts") or []
        text = "".join(p.get("text", "") for p in parts)
    else:
        if provider == "anthropic":
            r = await http().post(
                "https://api.anthropic.com/v1/messages",
                headers={"x-api-key": ANTHROPIC_KEY, "anthropic-version": "2023-06-01", "content-type": "application/json"},
                json={"model": model, "max_tokens": MAX_TOKENS, "system": system,
                      "messages": [{"role": m["role"], "content": anthropic_content(m)} for m in history]}, timeout=120)
        else:
            r = await http().post(
                f"{LLM_BASE_URL}/chat/completions",
                headers={"Authorization": f"Bearer {LLM_KEY}"},
                json={"model": model, "max_tokens": MAX_TOKENS,
                      "messages": [{"role": "system", "content": system}] +
                                  [{"role": m["role"], "content": openai_content(m)} for m in history]}, timeout=120)
        if r.status_code != 200:
            print(f"[provider error] {provider} {model} -> {r.status_code}: {r.text[:500]}")
            raise HTTPException(502, f"مزوّد النموذج رجّع خطأ ({r.status_code}). راجع المفتاح واسم النموذج في ملف .env")
        data = r.json()
        if provider == "anthropic":
            text = "".join(b.get("text", "") for b in data.get("content", []) if b.get("type") == "text")
        else:
            text = data["choices"][0]["message"]["content"]
    if not text.strip():
        raise HTTPException(502, "النموذج رجّع رد فاضي، جرّب تاني")
    return text


@app.get("/api/health")
def health(response: Response):
    response.headers["Cache-Control"] = "public, max-age=30, s-maxage=60"
    tiers = {t: bool(provider_for(m)) for t, m in MODELS.items()}
    # 16kHz أحادي = 32 كيلوبايت في الثانية، و90% من الحد علشان يفضل مكان للنص
    record_sec = int(min(300, MAX_TOTAL_MB * 1024 * 1024 / 32000 * 0.9))
    return {"configured": all(tiers.values()), "tiers": tiers,
            "images": bool(GEMINI_KEY and GEMINI_IMAGE_MODELS.strip()) or "pollinations" in IMAGE_PROVIDERS,
            "limits": {"files": MAX_FILES, "file_mb": MAX_FILE_MB, "total_mb": MAX_TOTAL_MB, "record_sec": record_sec}}


# ---------- الإيجنت: أدوات (بحث وصور) وبث الرد ----------
AGENT_TOOLS = [{"functionDeclarations": [
    {"name": "web_search",
     "description": "Search the web (Google) for current information. Returns a short summary of what was found and the source links.",
     "parameters": {"type": "object", "properties": {
         "query": {"type": "string", "description": "The search query, in the language most likely to find good results."}},
         "required": ["query"]}},
    {"name": "generate_image",
     "description": "Create an image and attach it to your reply in the chat.",
     "parameters": {"type": "object", "properties": {
         "prompt": {"type": "string", "description": "A detailed English prompt for the complete image: subject, style, colors, "
                                                     "materials, setting, lighting, camera angle."}},
         "required": ["prompt"]}},
]}]
MAX_TOOL_ROUNDS = 4  # بعدها النموذج لازم يرد من غير أدوات
MAX_SEARCHES = 3     # بحث في الرد الواحد
SEARCH_SYSTEM = ("Search the web and report the facts that answer the query: names, dates, numbers, and anything still "
                 "unconfirmed. Be concise (under 200 words). Write in the language of the query.")


def dated(system: str) -> str:
    """النموذج ما يعرفش النهارده كام، فبنقوله (مهم للبحث والأخبار)."""
    return f"{system}Today's date is {time.strftime('%Y-%m-%d')}. "


async def gemini_stream(model: str, body: dict):
    """بث Gemini (streamGenerateContent بصيغة SSE). بيطلّع كل جزء JSON أول ما يوصل."""
    async with http().stream(
            "POST", f"https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent",
            params={"alt": "sse"}, headers={"x-goog-api-key": GEMINI_KEY, "content-type": "application/json"},
            json=body, timeout=httpx.Timeout(180, connect=15)) as r:
        if r.status_code != 200:
            err = (await r.aread()).decode(errors="replace")
            print(f"[gemini stream error] {model} -> {r.status_code}: {err[:500]}")
            if r.status_code in (429, 503):
                raise HTTPException(503, BUSY_MSG)
            raise HTTPException(502, "مزوّد النموذج رجّع خطأ. راجع المفتاح واسم النموذج في ملف .env")
        async for line in r.aiter_lines():
            if line.startswith("data:"):
                try:
                    yield json.loads(line[5:].strip())
                except ValueError:
                    continue


async def tavily_search(query: str) -> tuple[dict, list[dict]] | None:
    """بحث Tavily (مصمم للإيجنتس، وفيه خطة مجانية). None لو مفيش مفتاح أو فشل."""
    if not TAVILY_KEY:
        return None
    try:
        async with httpx.AsyncClient(timeout=30) as client:
            r = await client.post("https://api.tavily.com/search", headers={"Authorization": f"Bearer {TAVILY_KEY}"},
                                  json={"query": query, "max_results": 5, "include_answer": True, "search_depth": "basic"})
    except httpx.HTTPError as e:
        print(f"[tavily error] {type(e).__name__}")
        return None
    if r.status_code != 200:
        print(f"[tavily error] {r.status_code}: {r.text[:300]}")
        return None
    data = r.json()
    results = data.get("results") or []
    sources = [{"title": x.get("title") or x.get("url"), "url": x["url"]} for x in results if x.get("url")][:6]
    return {"summary": data.get("answer") or "",
            "results": [{"title": x.get("title"), "url": x.get("url"), "content": (x.get("content") or "")[:600]} for x in results],
            "sources": sources}, sources


async def gemini_search(query: str) -> tuple[dict, list[dict]] | None:
    """بحث Google من خلال Gemini (grounding). محتاج تفعيل الدفع على مفتاح Gemini، وإلا بيرجع 429."""
    body = {"systemInstruction": {"parts": [{"text": SEARCH_SYSTEM}]},
            "contents": [{"role": "user", "parts": [{"text": query}]}],
            "tools": [{"google_search": {}}], "generationConfig": {"maxOutputTokens": 800}}
    for model in dict.fromkeys([MODELS["fast"], MODELS["balanced"]]):
        if provider_for(model) != "gemini":
            continue
        data = await gemini_generate(model, body, timeout=60)
        cand = ((data or {}).get("candidates") or [{}])[0]
        summary = "".join(p.get("text", "") for p in (cand.get("content") or {}).get("parts") or []).strip()
        if not summary:
            continue
        sources, seen = [], set()
        for ch in (cand.get("groundingMetadata") or {}).get("groundingChunks") or []:
            w = ch.get("web") or {}
            if w.get("uri") and w["uri"] not in seen:
                seen.add(w["uri"])
                sources.append({"title": w.get("title") or w["uri"], "url": w["uri"]})
        sources = sources[:6]
        return {"summary": summary, "sources": sources}, sources
    return None


WIKI_UA = "TagseedBot/1.0 (https://tagseed-deploy.vercel.app)"  # ويكيبيديا بتطلب اسم واضح للعميل


async def wiki_search(query: str) -> tuple[dict, list[dict]] | None:
    """آخر حل من غير أي مفتاح: ويكيبيديا (عربي لو السؤال عربي). كويسة للمعلومات العامة، مش للأخبار."""
    lang = "ar" if re.search(r"[\u0600-\u06FF]", query) else "en"
    api = f"https://{lang}.wikipedia.org/w/api.php"
    try:
        async with httpx.AsyncClient(timeout=15, headers={"User-Agent": WIKI_UA}) as client:
            r = await client.get(api, params={"action": "query", "list": "search", "srsearch": query, "srlimit": 3,
                                              "format": "json", "utf8": 1})
            hits = (r.json().get("query") or {}).get("search") or [] if r.status_code == 200 else []
            if not hits:
                return None
            r = await client.get(api, params={"action": "query", "prop": "extracts", "exintro": 1, "explaintext": 1,
                                              "exchars": 1200, "pageids": "|".join(str(h["pageid"]) for h in hits),
                                              "format": "json", "utf8": 1})
            pages = (r.json().get("query") or {}).get("pages") or {} if r.status_code == 200 else {}
    except (httpx.HTTPError, ValueError) as e:
        print(f"[wiki error] {type(e).__name__}")
        return None
    results, sources = [], []
    for h in hits:
        page = pages.get(str(h["pageid"])) or {}
        title = page.get("title") or h["title"]
        url = f"https://{lang}.wikipedia.org/wiki/{quote(title.replace(' ', '_'))}"
        results.append({"title": title, "url": url, "content": (page.get("extract") or "")[:1200]})
        sources.append({"title": f"ويكيبيديا: {title}" if lang == "ar" else f"Wikipedia: {title}", "url": url})
    return {"results": results, "sources": sources,
            "note": "These are encyclopedia articles, not live web results. They may not cover very recent news; "
                    "say so if the user asked about something recent."}, sources


async def web_search(query: str) -> tuple[dict, list[dict]]:
    """أداة البحث: Tavily لو فيه مفتاح، وبعدين Google من خلال Gemini، وآخر حل ويكيبيديا. يرجّع (نتيجة للنموذج، المصادر)."""
    for engine in (tavily_search, gemini_search, wiki_search):
        found = await engine(query)
        if found:
            return found
    return {"error": "Web search is unavailable right now. Tell the user you couldn't search, answer from what you know, "
                     "and say the information may be outdated."}, []


async def image_tool(ctx: dict, prompt: str) -> dict:
    """أداة الصور: بتخصم من حد الصور، وتحفظ الصورة في ctx علشان تتلزق في الرد."""
    try:
        consumed = take_quota(ctx["uid"], "img")
    except HTTPException:
        return {"ok": False, "error": "The user's daily image limit is used up. Tell them briefly they can make more images tomorrow."}
    image = await make_image(prompt)
    if not image:
        if consumed:
            refund_quota(ctx["uid"], "img")
        return {"ok": False, "error": "The image service is busy. Tell the user briefly to send the same request again in a minute."}
    ctx["images"].append((image, prompt))
    return {"ok": True, "result": "The image was created and is attached to your reply. Just say briefly what you made."}


async def model_stream(ctx: dict, body: dict):
    """بث من النموذج المختار، ولو عليه ضغط قبل أول كلمة نكمّل بالنموذج السريع."""
    try:
        async for chunk in gemini_stream(ctx["model"], body):
            ctx["started"] = True
            yield chunk
    except HTTPException as e:
        fast = MODELS["fast"]
        if ctx["started"] or e.detail != BUSY_MSG or ctx["tier"] == "fast" or provider_for(fast) != "gemini":
            raise
        print(f"[fallback] {ctx['model']} busy -> {fast}")
        ctx.update(tier="fast", model=fast)
        async for chunk in gemini_stream(fast, body):
            ctx["started"] = True
            yield chunk


async def run_agent(ctx: dict):
    """حلقة الإيجنت على Gemini: النموذج بيكتب أو بيطلب أداة، بننفّذها ونرجّعله النتيجة، لحد ما يخلص.
    بيطلّع أحداث: delta (جزء من النص) و step (خطوة أداة)."""
    hist = ctx["hist"]
    while hist and hist[0]["role"] != "user":
        hist = hist[1:]
    contents = [{"role": "user" if m["role"] == "user" else "model", "parts": gemini_parts(m)} for m in hist]
    searches = 0
    for rnd in range(MAX_TOOL_ROUNDS + 1):
        body = {"systemInstruction": {"parts": [{"text": dated(ctx["ws"]["system_tools"])}]}, "contents": contents,
                "tools": AGENT_TOOLS, "generationConfig": {"maxOutputTokens": MAX_TOKENS}}
        if rnd == MAX_TOOL_ROUNDS:
            body["toolConfig"] = {"functionCallingConfig": {"mode": "NONE"}}
        parts, calls, first = [], [], True
        async for chunk in model_stream(ctx, body):
            for p in ((chunk.get("candidates") or [{}])[0].get("content") or {}).get("parts") or []:
                parts.append(p)  # بنرجّع الأجزاء زي ما هي (فيها thoughtSignature اللي Gemini محتاجه)
                if p.get("functionCall"):
                    calls.append(p["functionCall"])
                elif p.get("text") and not p.get("thought"):
                    text = p["text"]
                    if first and ctx["reply"] and not ctx["reply"].endswith("\n"):
                        text = "\n\n" + text  # كلام قبل الأداة وكلام بعدها
                    first = False
                    ctx["reply"] += text
                    yield {"type": "delta", "text": text}
        if not calls:
            return
        contents.append({"role": "model", "parts": parts})
        responses = []
        for call in calls:
            name, args, sid = call.get("name"), call.get("args") or {}, uuid.uuid4().hex[:8]
            if name == "web_search" and searches < MAX_SEARCHES:
                searches += 1
                query = str(args.get("query", "")).strip()[:300]
                yield {"type": "step", "id": sid, "tool": name, "status": "running", "label": query}
                result, sources = await web_search(query)
                yield {"type": "step", "id": sid, "tool": name, "status": "error" if "error" in result else "done",
                       "label": query, "sources": sources}
            elif name == "generate_image" and not ctx["image_tried"]:
                ctx["image_tried"] = True
                yield {"type": "step", "id": sid, "tool": name, "status": "running"}
                result = await image_tool(ctx, str(args.get("prompt", "")).strip()[:1500])
                yield {"type": "step", "id": sid, "tool": name, "status": "done" if result.get("ok") else "error"}
            else:
                result = {"error": "This tool can't be used again in this reply. Answer with what you have."}
            response = {"name": name, "response": result}
            if call.get("id"):
                response["id"] = call["id"]
            responses.append({"functionResponse": response})
        contents.append({"role": "user", "parts": responses})


async def run_plain(ctx: dict):
    """باقي المزوّدين: رد واحد من غير أدوات (الصور بعلامة [[IMAGE]])."""
    ws = ctx["ws"]
    try:
        reply = await call_llm(ctx["provider"], ctx["model"], dated(ws["system"]), ctx["hist"])
    except HTTPException as e:
        fast = MODELS["fast"]
        if e.detail != BUSY_MSG or ctx["tier"] == "fast" or not provider_for(fast):
            raise
        print(f"[fallback] {ctx['model']} busy -> {fast}")
        ctx.update(tier="fast", model=fast, provider=provider_for(fast))
        reply = await call_llm(ctx["provider"], fast, dated(ws["system"]), ctx["hist"])
    ctx["reply"] = reply
    yield {"type": "delta", "text": strip_image_tags(reply)}


async def prepare_chat(body: "ChatIn", u) -> dict:
    """التحقق، خصم الحد، حفظ رسالة المستخدم، وتجهيز السياق. أي خطأ هنا بيرجع JSON عادي."""
    ws = WORKSPACES.get(body.workspace)
    if not ws:
        raise HTTPException(400, "مساحة عمل غير معروفة")
    uid, cid, text = u["id"], body.conversation_id, body.message.strip()
    atts = decode_attachments(body.attachments)
    if not text and not atts:
        raise HTTPException(400, "اكتب رسالة أو ارفق ملف")
    tier = "strong" if is_pro(u) else ws["tier"] or pick_tier(text)  # Pro: أقوى نموذج دايمًا
    if atts and tier == "fast":  # الصور والملفات تحتاج نموذج أقوى من السريع
        tier = "balanced"
    model = MODELS[tier]
    provider = provider_for(model)
    if not provider:  # الخدمة مش مهيّأة: ما نخصمش من الحد ولا نرجّع رد وهمي
        raise HTTPException(503, f"الخدمة غير مهيّأة للمستوى ({tier}). ضيف مفتاح API واسم النموذج في ملف .env ثم أعد تشغيل السيرفر")
    with db() as c:
        if cid and not c.execute("SELECT 1 FROM conversations WHERE id=? AND user_id=? AND workspace=?",
                                 (cid, uid, body.workspace)).fetchone():
            raise HTTPException(404, "المحادثة غير موجودة")
    ctx = dict(ws=ws, uid=uid, cid=cid, text=text, atts=atts, tier=tier, model=model, provider=provider,
               consumed=take_quota(uid), new_conv=False, msg_id=None, saved=[], hist=[], reply="",
               images=[], image_tried=False, started=False, done=False, blob_urls=[])
    title = text[:40] or (atts[0]["name"][:40] if atts else "")
    if atts and not text and all(a["kind"] == "audio" for a in atts):
        title = "رسالة صوتية"
    try:
        # الرفع للـ Blob قبل فتح الـ transaction، علشان الاتصال بالـ DB ما يفضلش مفتوح وقت الرفع
        stored = []
        for a in atts:
            data, url = await store_bytes(a["data"], a["mime"], ctx["blob_urls"])
            stored.append((uuid.uuid4().hex, data, url))
        with db() as c:
            if not cid:
                ctx["cid"], ctx["new_conv"] = uuid.uuid4().hex, True
                c.execute("INSERT INTO conversations(id,user_id,workspace,title,created) VALUES(?,?,?,?,?)",
                          (ctx["cid"], uid, body.workspace, title, time.time()))
            ctx["msg_id"] = c.execute("INSERT INTO messages(conversation_id,role,content,created) VALUES(?,?,?,?) RETURNING id",
                                      (ctx["cid"], "user", text, time.time())).fetchone()[0]
            for a, (aid, data, url) in zip(atts, stored):
                c.execute(ATT_INSERT, (aid, ctx["msg_id"], a["name"], a["mime"], len(a["data"]), data, time.time(), url))
                ctx["saved"].append({"id": aid, "name": a["name"], "mime": a["mime"], "size": len(a["data"])})
            rows = c.execute("SELECT id,role,content FROM messages WHERE conversation_id=? ORDER BY id", (ctx["cid"],)).fetchall()[-20:]
            hist = [dict(role=r["role"], content=r["content"], id=r["id"]) for r in rows]
            # المرفقات بتتبعت مع آخر رسايل بس (CONTEXT_FILE_MSGS) علشان حجم الطلب والتكلفة
            recent = [m["id"] for m in hist[-CONTEXT_FILE_MSGS:]] if CONTEXT_FILE_MSGS > 0 else []
            att_rows = list(c.execute(
                f"SELECT id,message_id,name,mime,data,blob_url FROM attachments WHERE message_id IN ({','.join('?' * len(recent))})",
                recent)) if recent else []
        # ملفات الرسالة الحالية موجودة في الذاكرة، فمش بنقراها تاني من الـ Blob
        in_memory = {aid: a["data"] for a, (aid, _, _) in zip(atts, stored)}
        for a in att_rows:
            m = next(x for x in hist if x["id"] == a["message_id"])
            if m["role"] != "user":  # الصور اللي ولّدناها بتفضل في النص كوصف (علامة IMAGE) مش كملف
                continue
            if a["id"] in in_memory:
                raw = in_memory[a["id"]]
            elif a["blob_url"]:
                raw = await blob_get(a["blob_url"])
            else:
                raw = a["data"]
            m.setdefault("atts", []).append({"name": a["name"], "mime": a["mime"], "kind": att_kind(a["mime"], a["name"]), "data": raw})
        ctx["hist"] = hist
    except Exception:
        rollback_chat(ctx)
        raise
    return ctx


def rollback_chat(ctx: dict):
    """الرد فشل أو اتلغى: نرجّع الحد ونشيل رسالة المستخدم عشان ما تتكررش في السياق."""
    if ctx["done"]:
        return
    ctx["done"] = True
    if ctx["consumed"]:
        refund_quota(ctx["uid"])
    with db() as c:
        if ctx["msg_id"]:
            c.execute("DELETE FROM attachments WHERE message_id=?", (ctx["msg_id"],))
            c.execute("DELETE FROM messages WHERE id=?", (ctx["msg_id"],))
        if ctx["new_conv"]:
            c.execute("DELETE FROM conversations WHERE id=?", (ctx["cid"],))
    blob_delete(ctx.get("blob_urls", []))


async def finish_chat(ctx: dict):
    """صور العلامة (لو المزوّد من غير أدوات أو النموذج نسي)، وحفظ الرد. آخر حدث: done فيه الرد كامل."""
    reply, uid, note = ctx["reply"], ctx["uid"], ""
    if not reply.strip() and not ctx["images"]:
        raise HTTPException(502, "النموذج رجّع رد فاضي، جرّب تاني")
    if not ctx["images"] and not ctx["image_tried"]:
        tag = IMAGE_TAG_RE.search(reply)
        img_prompt = tag.group(1).strip() if tag else None
        if not tag and not ctx["atts"] and IMAGE_ASK_RE.search(ctx["text"]):  # المستخدم طلب صورة صراحةً والنموذج نسي
            img_prompt = await enhance_prompt(ctx["text"], edit=False)
            reply = f"{reply}\n[[IMAGE: {img_prompt}]]"
        if img_prompt:
            sid = uuid.uuid4().hex[:8]
            yield {"type": "step", "id": sid, "tool": "generate_image", "status": "running"}
            try:
                img_consumed = take_quota(uid, "img")
            except HTTPException:
                note = "خلصت صور النهارده، ترجع بكرة."
            else:
                image = await make_image(img_prompt)
                if image:
                    ctx["images"].append((image, img_prompt))
                else:
                    if img_consumed:
                        refund_quota(uid, "img")
                    note = "خدمة الصور عليها ضغط دلوقتي، ابعت نفس الطلب تاني بعد دقيقة."
            yield {"type": "step", "id": sid, "tool": "generate_image", "status": "done" if ctx["images"] else "error"}
    else:
        # الصور اللي اتعملت بالأداة بتتحفظ كعلامة في الرد، علشان النموذج يقدر يعدّل عليها في الرسايل الجاية
        reply = strip_image_tags(reply) + "".join(f"\n[[IMAGE: {p}]]" for _, p in ctx["images"])
    shown = strip_image_tags(reply) or ("اتفضل الصورة." if ctx["images"] else "")
    if note:
        shown = f"{shown}\n\n{note}"
    reply_atts = []
    # الصور بتتعمل قبل الـ transaction (نفس فكرة الرفع في prepare_chat)
    uploads = []
    for (mime, raw), _ in ctx["images"]:
        data, url = await store_bytes(raw, mime, ctx["blob_urls"])
        uploads.append((data, url))
    with db() as c:
        rid = c.execute("INSERT INTO messages(conversation_id,role,content,model,created) VALUES(?,?,?,?,?) RETURNING id",
                        (ctx["cid"], "assistant", reply, ctx["model"], time.time())).fetchone()[0]
        for ((mime, raw), _), (data, url) in zip(ctx["images"], uploads):
            aid = uuid.uuid4().hex
            name = f"tagseed-{time.strftime('%Y%m%d-%H%M%S')}.{'png' if mime == 'image/png' else 'jpg'}"
            c.execute(ATT_INSERT, (aid, rid, name, mime, len(raw), data, time.time(), url))
            reply_atts.append({"id": aid, "name": name, "mime": mime, "size": len(raw)})
        fresh = c.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()
    ctx["done"] = True
    yield {"type": "done", "data": {
        "conversation_id": ctx["cid"], "reply": shown, "tier": ctx["tier"], "model": ctx["model"],
        "requests_left": left(fresh), "attachments": ctx["saved"], "reply_attachments": reply_atts,
        "images_left": left(fresh, "img")}}


async def chat_events(ctx: dict):
    runner = run_agent(ctx) if ctx["provider"] == "gemini" else run_plain(ctx)
    async for ev in runner:
        yield ev
    async for ev in finish_chat(ctx):
        yield ev


@app.post("/api/chat")
async def chat(body: ChatIn, u=Depends(current_user)):
    """نفس الإيجنت من غير بث، للعملاء اللي مش بيدعموا SSE."""
    ctx = await prepare_chat(body, u)
    try:
        async for ev in chat_events(ctx):
            if ev["type"] == "done":
                return ev["data"]
    except BaseException:
        rollback_chat(ctx)
        raise
    rollback_chat(ctx)
    raise HTTPException(502, "النموذج رجّع رد فاضي، جرّب تاني")


def sse(event: dict) -> str:
    return f"data: {json.dumps(event, ensure_ascii=False)}\n\n"


@app.post("/api/chat/stream")
async def chat_stream(body: ChatIn, u=Depends(current_user)):
    """بث الرد (Server-Sent Events). الأحداث: start، delta، step، done، error.
    أخطاء التحقق والحد اليومي بترجع JSON عادي قبل ما البث يبدأ."""
    ctx = await prepare_chat(body, u)

    async def events():
        yield sse({"type": "start", "conversation_id": ctx["cid"], "tier": ctx["tier"]})
        try:
            async for ev in chat_events(ctx):
                yield sse(ev)
        except HTTPException as e:
            rollback_chat(ctx)
            yield sse({"type": "error", "detail": e.detail})
        except Exception as e:  # noqa: BLE001
            print(f"[stream error] {type(e).__name__}: {e}")
            rollback_chat(ctx)
            yield sse({"type": "error", "detail": "حصلت مشكلة، جرّب تاني"})
        finally:
            if not ctx["done"]:  # المستخدم وقف الرد أو قفل الصفحة
                rollback_chat(ctx)

    return StreamingResponse(events(), media_type="text/event-stream",
                             headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})


# ---------- تحويل الرد لصوت ----------
class TtsIn(BaseModel):
    text: str = Field(min_length=1, max_length=20000)


def speech_text(text: str) -> str:
    """ننضّف الرد قبل قراءته: الكود والرموز ما بتتقراش."""
    t = re.sub(r"```[\s\S]*?```", " (في الرد كود، تقدر تشوفه مكتوب) ", text)
    t = re.sub(r"https?://\S+", " ", t)
    t = re.sub(r"[*_#>`|~]+", " ", t)
    return re.sub(r"\s+", " ", t).strip()[:TTS_MAX_CHARS]


def pcm_to_wav(pcm: bytes, rate: int) -> bytes:
    import struct
    return (b"RIFF" + struct.pack("<I", 36 + len(pcm)) + b"WAVEfmt " +
            struct.pack("<IHHIIHH", 16, 1, 1, rate, rate * 2, 2, 16) + b"data" + struct.pack("<I", len(pcm)) + pcm)


@app.post("/api/tts")
async def tts(body: TtsIn, u=Depends(current_user)):
    models = [m.strip() for m in TTS_MODELS.split(",") if m.strip()]
    if not GEMINI_KEY or not models:
        raise HTTPException(503, "تحويل الرد لصوت غير مهيّأ. ضيف GEMINI_API_KEY في ملف .env")
    text = speech_text(body.text)
    if not text:
        raise HTTPException(400, "مفيش نص يتقري")
    consumed = take_quota(u["id"], "tts")
    try:
        for model in models:
            try:  # نموذج بطيء؟ ننتقل للي بعده بدل ما المستخدم يستنى
                data = await gemini_generate(model, {
                    "contents": [{"role": "user", "parts": [{"text": text}]}],
                    "generationConfig": {"responseModalities": ["AUDIO"],
                                         "speechConfig": {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": TTS_VOICE}}}}},
                    timeout=25)
            except httpx.TimeoutException:
                print(f"[tts timeout] {model}")
                continue
            parts = (((data or {}).get("candidates") or [{}])[0].get("content") or {}).get("parts") or []
            inline = next((p.get("inlineData") for p in parts if p.get("inlineData")), None)
            if not inline:
                continue
            audio, mime = base64.b64decode(inline["data"]), inline.get("mimeType", "")
            if not mime.startswith("audio/wav"):  # PCM خام (audio/l16; rate=24000) → WAV
                m = re.search(r"rate=(\d+)", mime)
                audio = pcm_to_wav(audio, int(m.group(1)) if m else 24000)
            return Response(audio, media_type="audio/wav", headers={"Cache-Control": "no-store"})
        raise HTTPException(502, "تعذّر تحويل الرد لصوت دلوقتي، جرّب تاني")
    except Exception:
        if consumed:
            refund_quota(u["id"], "tts")
        raise


# ---------- الصور (توليد وتعديل) ----------
DATA_URL_RE = re.compile(r"^data:(image/(?:png|jpeg|webp));base64,([A-Za-z0-9+/=]+)$")


class ImageIn(BaseModel):
    prompt: str = Field(min_length=1, max_length=2000)
    source_image: str | None = Field(default=None, max_length=12_000_000)  # data URL للتعديل


async def enhance_prompt(prompt: str, edit: bool) -> str:
    """يحوّل وصف المستخدم (بأي لغة) لوصف إنجليزي دقيق. لو فشل نستخدم الوصف زي ما هو."""
    model = MODELS["fast"]
    provider = provider_for(model)
    if not provider:
        return prompt
    kind = "an image EDIT instruction" if edit else "a photorealistic image generation prompt"
    system = (f"Rewrite the user's request as {kind} in English: one precise paragraph, keep every detail the user "
              "gave (item, color, material, style, setting), add nothing contradictory. Output only the prompt.")
    try:
        return (await call_llm(provider, model, system, [{"role": "user", "content": prompt}])).strip()[:1500]
    except HTTPException:
        return prompt


async def gemini_image(models: list[str], parts: list[dict]) -> str | None:
    """يجرّب نماذج صور Gemini بالترتيب. يرجّع data URL أو None (مثلًا لو الحساب على الخطة المجانية)."""
    for model in models:
        data = await gemini_generate(model, {"contents": [{"role": "user", "parts": parts}],
                                             "generationConfig": {"responseModalities": ["TEXT", "IMAGE"]}})
        cand = ((data or {}).get("candidates") or [{}])[0]
        for p in (cand.get("content") or {}).get("parts") or []:
            inline = p.get("inlineData") or p.get("inline_data")
            if inline and inline.get("data"):
                return f"data:{inline.get('mimeType') or inline.get('mime_type') or 'image/png'};base64,{inline['data']}"
    return None


def _as_data_url(r: httpx.Response, where: str) -> str | None:
    mime = r.headers.get("content-type", "").split(";")[0]
    if r.status_code != 200 or not mime.startswith("image/") or len(r.content) < 1024:
        print(f"[pollinations error] {where} {r.status_code} {mime} {r.text[:200] if not mime.startswith('image/') else ''}")
        return None
    return f"data:{mime};base64,{base64.b64encode(r.content).decode()}"


async def pollinations_image(prompt: str) -> str | None:
    """صور Pollinations. مع POLLINATIONS_TOKEN (مفتاح sk_ من enter.pollinations.ai) بنستخدم الـ API الجديد
    gen.pollinations.ai من غير حد الـ IP. من غيره (أو لو المفتاح فشل) بنرجع للـ API القديم المجاني."""
    seed = uuid.uuid4().int % 1_000_000
    try:
        async with httpx.AsyncClient(timeout=90, follow_redirects=True) as client:
            if POLLINATIONS_TOKEN:
                r = await client.get(f"https://gen.pollinations.ai/image/{quote(prompt[:1000])}",
                                     params={"model": "flux", "width": 1024, "height": 1024, "seed": seed},
                                     headers={"Authorization": f"Bearer {POLLINATIONS_TOKEN}"})
                url = _as_data_url(r, "gen")
                if url:
                    return url
            # الـ API القديم من غير مفتاح: صورة كل 45 ثانية لكل IP، وعلى Vercel الـ IP مشترك مع مواقع تانية.
            # لو الانتظار أقل من 40 ثانية (الدالة عندها 60) نستنى ونعيد مرة
            url = f"https://image.pollinations.ai/prompt/{quote(prompt[:1000])}"
            params = {"width": 1024, "height": 1024, "seed": seed, "nologo": "true", "model": "flux", "enhance": "true"}
            r = await client.get(url, params=params)
            wait = re.search(r"[Rr]etry after (\d+)\s*s", r.text) if r.status_code in (402, 429) else None
            if wait and int(wait.group(1)) <= 40:
                await asyncio.sleep(int(wait.group(1)) + 1)
                r = await client.get(url, params=params)
    except httpx.HTTPError as e:
        print(f"[pollinations error] {type(e).__name__}")
        return None
    return _as_data_url(r, "classic")


@app.post("/api/images")
async def images(body: ImageIn, u=Depends(current_user)):
    models = [m.strip() for m in GEMINI_IMAGE_MODELS.split(",") if m.strip()] if GEMINI_KEY else []
    use_free = "pollinations" in IMAGE_PROVIDERS
    if not models and not use_free:
        raise HTTPException(503, "توليد الصور غير مهيّأ. ضيف GEMINI_IMAGE_MODELS أو فعّل pollinations في IMAGE_PROVIDERS")
    src = None
    if body.source_image:
        m = DATA_URL_RE.match(body.source_image)
        if not m:
            raise HTTPException(400, "صيغة الصورة غير مدعومة (PNG أو JPEG أو WebP)")
        src = (m.group(1), m.group(2))
    uid = u["id"]
    consumed = take_quota(uid, "img")
    try:
        en = await enhance_prompt(body.prompt, edit=bool(src))
        if src:
            text = ("Edit this exact image. Keep the subject, pose, composition, lighting and background unchanged "
                    f"and apply only this modification realistically: {en}")
            parts = [{"text": text}, {"inlineData": {"mimeType": src[0], "data": src[1]}}]
        else:
            full = f"A single photorealistic photograph, natural light: {en}{DETAIL_SUFFIX}"
            parts = [{"text": full}]
        image = await gemini_image(models, parts) if "gemini" in IMAGE_PROVIDERS else None
        if not image and not src and use_free:  # الخطة المجانية لـ Gemini مفيهاش صور: نستخدم Pollinations
            image = await pollinations_image(full)
        if not image:
            if src:
                raise HTTPException(503, "تعديل صورة موجودة بالذكاء الاصطناعي محتاج تفعيل الدفع على حساب Google. "
                                         "توليد صورة جديدة شغال مجانًا")
            raise HTTPException(502, "تعذّر توليد الصورة دلوقتي. جرّب تاني بعد شوية أو بوصف مختلف")
        with db() as c:
            fresh = c.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()
        return {"image": image, "images_left": left(fresh, "img")}
    except Exception:
        if consumed:
            refund_quota(uid, "img")
        raise


@app.get("/api/conversations")
def conversations(workspace: str = "general", u=Depends(current_user)):
    with db() as c:
        return [dict(r) for r in c.execute(
            "SELECT id,title FROM conversations WHERE user_id=? AND workspace=? ORDER BY created DESC LIMIT ?",
            (u["id"], workspace, CONV_LIST_LIMIT))]


@app.get("/api/conversations/{cid}")
def messages(cid: str, u=Depends(current_user)):
    with db() as c:
        if not c.execute("SELECT 1 FROM conversations WHERE id=? AND user_id=?", (cid, u["id"])).fetchone():
            raise HTTPException(404, "المحادثة غير موجودة")
        msgs = [dict(r) for r in c.execute(
            "SELECT id,role,content,model FROM messages WHERE conversation_id=? ORDER BY id", (cid,))]
        for m in msgs:
            if m["role"] == "assistant":
                m["content"] = strip_image_tags(m["content"])
        by_id = {m["id"]: m for m in msgs}
        for a in c.execute("SELECT a.id,a.message_id,a.name,a.mime,a.size FROM attachments a JOIN messages m ON m.id=a.message_id "
                           "WHERE m.conversation_id=? ORDER BY a.created, a.id", (cid,)):
            by_id[a["message_id"]].setdefault("attachments", []).append(
                {"id": a["id"], "name": a["name"], "mime": a["mime"], "size": a["size"]})
        return msgs


@app.get("/api/attachments/{aid}")
def attachment(aid: str, u=Depends(current_user)):
    with db() as c:
        a = c.execute("SELECT a.name,a.mime,a.data,a.blob_url FROM attachments a JOIN messages m ON m.id=a.message_id "
                      "JOIN conversations v ON v.id=m.conversation_id WHERE a.id=? AND v.user_id=?", (aid, u["id"])).fetchone()
    if not a:
        raise HTTPException(404, "الملف غير موجود")
    data = a["data"]
    if a["blob_url"]:  # الملف في Blob خاص: بنقراه بالتوكن ونبعته للمستخدم (الرابط نفسه مش مفتوح لأي حد)
        r = httpx.get(a["blob_url"], headers={"authorization": f"Bearer {BLOB_TOKEN}"}, timeout=30)
        if r.status_code != 200:
            print(f"[blob get error] {r.status_code}")
            raise HTTPException(502, "تعذّر قراءة الملف دلوقتي")
        data = r.content
    # بنحدد النوع من المحتوى المتسجّل (مش من MIME اللي جه من العميل). أي حاجة مش صورة/صوت/PDF بتتعرض كنص عادي
    kind = att_kind(a["mime"], a["name"])
    if kind in {"image", "audio", "pdf"}:
        media = norm_mime(kind, a["mime"])
    else:
        media = "text/plain; charset=utf-8"
    return Response(data, media_type=media,
                    headers={"Content-Disposition": f"inline; filename*=UTF-8''{quote(a['name'])}",
                             "X-Content-Type-Options": "nosniff", "Cache-Control": "private, max-age=3600"})


# ---------- الواجهة بعد البناء ----------
# في النشر الخادم بيقدّم الواجهة كمان (رابط واحد للموقع). محليًا Vite هو اللي بيقدّمها، والفولدر ده مش موجود.
# لازم يفضل آخر حاجة في الملف علشان مسارات /api تتطابق الأول.
FRONTEND_DIST = os.getenv("FRONTEND_DIST", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "frontend", "dist"))
if os.path.isdir(FRONTEND_DIST):
    app.mount("/", StaticFiles(directory=FRONTEND_DIST, html=True), name="frontend")
