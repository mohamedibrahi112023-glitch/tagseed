"""حذف حساب نهائيًا بالإيميل (الحساب ومحادثاته ورسايله ومرفقاته ومحاولات دخوله الفاشلة).
مفيد لحسابات التجربة، أو لو مستخدم طلب حذف حسابه ومش قادر يدخل.

الاستخدام (من فولدر المشروع):
    backend\\.venv\\Scripts\\python backend\\delete_user.py user@example.com
    backend\\.venv\\Scripts\\python backend\\delete_user.py user@example.com --yes   (من غير سؤال تأكيد)

بيشتغل على نفس قاعدة البيانات اللي في backend/.env (SQLite محليًا).
علشان تشتغل على قاعدة بيانات الموقع المنشور (Neon)، حط رابطها قبل التشغيل في PowerShell:
    $env:DATABASE_URL = "postgresql://..."     (من Vercel: Storage ← Neon ← .env.local)
"""
import sys

from main import PG, blob_delete, db

USER_CONVS = "SELECT id FROM conversations WHERE user_id=?"


def main(args: list[str]) -> int:
    sys.stdout.reconfigure(encoding="utf-8")  # العربي ما يقعش لو الخرج اتحوّل لملف أو أداة تانية
    flags = {a for a in args if a.startswith("--")}
    rest = [a for a in args if not a.startswith("--")]
    if len(rest) != 1 or flags - {"--yes"}:
        print(__doc__)
        return 1
    email = rest[0].strip().lower()

    with db() as c:
        u = c.execute("SELECT id, display_name, created FROM users WHERE email=?", (email,)).fetchone()
        if not u:
            print(f"مفيش حساب بالإيميل ده: {email}")
            return 1
        convs = c.execute(f"SELECT COUNT(*) FROM ({USER_CONVS}) t", (u["id"],)).fetchone()[0]

    where = "قاعدة بيانات Postgres (DATABASE_URL)" if PG else "قاعدة بيانات SQLite المحلية"
    print(f"الحساب: {email}  |  الاسم: {u['display_name'] or '-'}  |  محادثات: {convs}")
    print(f"على: {where}")
    if "--yes" not in flags and input("هيتمسح نهائيًا ومفيش رجوع. اكتب yes للتأكيد: ").strip().lower() != "yes":
        print("اتلغى، ومفيش حاجة اتمسحت")
        return 1

    uid = u["id"]
    with db() as c:  # كله في معاملة واحدة: يا يتمسح كله يا مفيش حاجة
        blob_urls = [r["blob_url"] for r in c.execute(
            f"SELECT blob_url FROM attachments WHERE blob_url IS NOT NULL AND message_id IN "
            f"(SELECT id FROM messages WHERE conversation_id IN ({USER_CONVS}))", (uid,))]
        c.execute(f"DELETE FROM attachments WHERE message_id IN "
                  f"(SELECT id FROM messages WHERE conversation_id IN ({USER_CONVS}))", (uid,))
        msgs = c.execute(f"DELETE FROM messages WHERE conversation_id IN ({USER_CONVS})", (uid,)).rowcount
        c.execute("DELETE FROM conversations WHERE user_id=?", (uid,))
        c.execute("DELETE FROM login_fails WHERE email=?", (email,))
        c.execute("DELETE FROM users WHERE id=?", (uid,))
    blob_delete(blob_urls)  # بعد الـ commit: الملفات اللي في Blob
    print(f"اتمسح {email}: {convs} محادثة و{msgs} رسالة")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
