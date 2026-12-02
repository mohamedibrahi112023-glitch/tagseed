"""ينقل المرفقات القديمة من Postgres (عمود data) لـ Vercel Blob الخاص.
بيشتغل على دفعات، ولو وقف في النص تقدر تعيد تشغيله: اللي اتنقل قبل كده بيتخطى.

الاستخدام (PowerShell، من فولدر المشروع):
    $env:DATABASE_URL = "postgresql://..."
    $env:BLOB_READ_WRITE_TOKEN = "vercel_blob_rw_..."
    backend\\.venv\\Scripts\\python backend\\migrate_attachments_to_blob.py
"""
import asyncio
import sys

from main import BLOB_TOKEN, blob_put, db

BATCH = 50


async def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")  # العربي ما يقعش على كونسول ويندوز
    if not BLOB_TOKEN:
        print("BLOB_READ_WRITE_TOKEN مش متضبط. ضيفه الأول.")
        return 1
    moved = 0
    failed_ids: list[str] = []  # الملفات اللي فشلت في التشغيل ده: منرجعلهاش تاني عشان ما نلفش في نفس الدايرة
    while True:
        skip = f"AND id NOT IN ({','.join('?' * len(failed_ids))})" if failed_ids else ""
        with db() as c:
            rows = [(r["id"], r["mime"], bytes(r["data"])) for r in c.execute(
                f"SELECT id, mime, data FROM attachments WHERE blob_url IS NULL AND data IS NOT NULL "
                f"AND length(data) > 0 {skip} LIMIT ?", (*failed_ids, BATCH))]
        if not rows:
            break
        for aid, mime, raw in rows:
            try:
                url = await blob_put(raw, mime)
            except Exception as e:  # noqa: BLE001 - نكمل الباقي ونعرض الفشل في الآخر
                print(f"[فشل] {aid}: {type(e).__name__}")
                failed_ids.append(aid)
                continue
            with db() as c:  # التحديث بعد الرفع: لو وقف قبله، الملف يتنقل تاني في التشغيل الجاي
                c.execute("UPDATE attachments SET blob_url=?, data=? WHERE id=?", (url, b"", aid))
            moved += 1
        print(f"اتنقل {moved} ملف لحد دلوقتي" + (f"، وفشل {len(failed_ids)}" if failed_ids else ""))
    failed = len(failed_ids)
    print(f"خلصنا: {moved} اتنقل، {failed} فشل")
    return 0 if not failed else 2


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
