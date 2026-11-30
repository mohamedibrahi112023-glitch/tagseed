"""تفعيل أو إلغاء Pro لمستخدم بالإيميل، لحد ما الدفع يتربط.

الاستخدام (من فولدر المشروع):
    backend\\.venv\\Scripts\\python backend\\set_plan.py user@example.com pro
    backend\\.venv\\Scripts\\python backend\\set_plan.py user@example.com free
    backend\\.venv\\Scripts\\python backend\\set_plan.py --waitlist     (اللي طلبوا Pro)

بيشتغل على نفس قاعدة البيانات اللي في backend/.env (SQLite محليًا، أو DATABASE_URL على Postgres).
"""
import sys

from main import db


def main(args: list[str]) -> int:
    if args == ["--waitlist"]:
        with db() as c:
            rows = c.execute("SELECT email, pro_interest FROM users WHERE pro_interest IS NOT NULL AND subscribed=0 "
                             "ORDER BY pro_interest").fetchall()
        for r in rows:
            print(r["email"])
        print(f"{len(rows)} مستخدم مستني Pro")
        return 0
    if len(args) != 2 or args[1] not in {"pro", "free"}:
        print(__doc__)
        return 1
    email, plan = args[0].strip().lower(), args[1]
    with db() as c:
        cur = c.execute("UPDATE users SET subscribed=? WHERE email=?", (1 if plan == "pro" else 0, email))
    if cur.rowcount == 0:
        print(f"مفيش حساب بالإيميل ده: {email}")
        return 1
    print(f"{email} بقى على خطة {plan}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
