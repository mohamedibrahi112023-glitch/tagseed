# نظام التصميم (Design tokens)

مصدر واحد لكل الألوان والخطوط والمسافات في Tagseed، للويب ولتطبيق فلاتر.

- `tokens.json`: القيم نفسها. عدّل هنا بس.
- `build-tokens.mjs`: بيولّد ملفات كل منصة من `tokens.json`.
- `frontend/src/tokens.css`: ملف متولّد (متعدّلوش بإيدك).

```powershell
node design/build-tokens.mjs
```

## الألوان

ألوان دلالية، مش أسماء ألوان. اكتب `var(--primary)` مش `#28356E`، علشان الوضع الداكن يشتغل لوحده.

| التوكن | استخدامه |
| --- | --- |
| `bg`, `surface`, `surface-raised`, `surface-sunken` | الخلفيات من الأبعد للأقرب |
| `ink`, `ink-muted`, `ink-subtle` | النصوص حسب الأهمية |
| `primary` / `on-primary` | الأزرار الأساسية |
| `accent` / `on-accent` | زرار "محادثة جديدة"، والحاجات المميزة |
| `border`, `border-strong`, `border-soft`, `focus` | الحدود وحالة التركيز |
| `nav-*` | الشريط الجانبي والهيدر الكحلي |
| `user-bubble` / `on-user-bubble` | فقاعة رسالة المستخدم |
| `danger`, `warning`, `success`, `danger-live` | الحالات |

الوضع الداكن بيتفعّل تلقائيًا حسب إعداد الجهاز، ويتفرض بـ `data-theme="dark"` أو `data-theme="light"` على `<html>`.

## باقي التوكنز

| المجموعة | في CSS | القيم |
| --- | --- | --- |
| حجم الخط | `--fs-*` | 12، 13، 14، 16، 18، 22، 28، 36 |
| المسافات | `--sp-*` | مضاعفات 4px |
| الحواف | `--r-*` | 8، 12، 16، 24، pill |
| أقل مقاس لعناصر التحكم | `--ctl-min`, `--ctl-comfy` | 44، 48 |
| الحركة | `--dur-*` | 120، 200، 320ms |
| العرض | `--w-sidebar`, `--w-reading`, `--w-page` | 280، 820، 1312 |

الخط Cairo. عرض الرسائل `--w-reading` علشان السطر ميطولش عن اللازم.
