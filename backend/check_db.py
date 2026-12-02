"""فحص قراءة بس لقاعدة Postgres (Neon): الجداول، الأعمدة الناقصة، وعدد الصفوف.
مش بيكتب حاجة، ومش بيطبع إيميلات ولا محتوى محادثات.

الاستخدام (PowerShell، من فولدر المشروع):
    $env:DATABASE_URL = "postgresql://..."      (من Vercel: Storage ← Neon ← .env.local)
    backend\\.venv\\Scripts\\python backend\\check_db.py
"""
import os
import sys

import psycopg

# لازم تطابق USER_COLUMNS و init_db في main.py
EXPECTED = {
    "users": ["id", "email", "password_hash", "trials_used", "subscribed", "created", "usage_day", "usage_count",
              "img_day", "img_count", "tts_day", "tts_count", "display_name", "home_ws", "token_ver", "role",
              "country", "terms_at", "pro_interest"],
    "signups": ["ip", "created"],
    "login_fails": ["email", "ip", "created"],
    "conversations": ["id", "user_id", "workspace", "title", "created"],
    "messages": ["id", "conversation_id", "role", "content", "model", "created"],
    "attachments": ["id", "message_id", "name", "mime", "size", "data", "created", "blob_url"],
}


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    url = os.getenv("DATABASE_URL") or os.getenv("POSTGRES_URL")
    if not url:
        print("حط DATABASE_URL الأول في نفس شباك PowerShell، وبعدين شغّل السكربت.")
        return 1
    problems = 0
    with psycopg.connect(url, connect_timeout=10) as conn, conn.cursor() as cur:
        cur.execute("SELECT version()")
        print("الاتصال تمام:", cur.fetchone()[0].split(",")[0])
        cur.execute("SELECT table_name, column_name FROM information_schema.columns WHERE table_schema='public'")
        have: dict[str, set[str]] = {}
        for t, col in cur.fetchall():
            have.setdefault(t, set()).add(col)
        for table, cols in EXPECTED.items():
            if table not in have:
                print(f"[ناقص] جدول {table} مش موجود")
                problems += 1
                continue
            missing = [c for c in cols if c not in have[table]]
            if missing:
                print(f"[ناقص] {table}: أعمدة ناقصة {', '.join(missing)}")
                problems += 1
            # اسم الجدول من القايمة الثابتة فوق، فمفيش خطر حقن
            cur.execute(f"SELECT COUNT(*) FROM {table}")
            print(f"{table}: {cur.fetchone()[0]} صف")
        if "users" in have:
            cur.execute("SELECT COUNT(*) FILTER (WHERE subscribed=1), COUNT(*) FILTER (WHERE pro_interest IS NOT NULL) "
                        "FROM users")
            pro, waiting = cur.fetchone()
            print(f"users: {pro} Pro، و{waiting} طلبوا Pro")
    print("تمام، مفيش مشاكل في الهيكل." if not problems else f"في {problems} مشكلة في الهيكل، ابعتلي الناتج ده.")
    return 0 if not problems else 2


if __name__ == "__main__":
    sys.exit(main())
