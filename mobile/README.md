# Tagseed (Flutter)

تطبيق Tagseed للموبايل (Android و iOS) والويب، على نفس الخادم ونفس نظام التصميم بتاع الموقع.

## الموجود

- دخول وتسجيل حساب، والجلسة بتفضل محفوظة.
- مساحات العمل، وزرار الوضع الفاتح والداكن (بيتحفظ)، وصفحة الخطط (مجاني و Pro).
- الشات بالبث: الرد بيظهر أول بأول، وخطوات الإيجنت (بحث، صورة) بتبان وهي شغالة، مع المصادر.
- زرار إيقاف الرد، ونسخ، واقتراحات للبداية في كل مساحة، والصور اللي الإيجنت بيعملها.
- قائمة جانبية فيها الأقسام والمحادثات القديمة.
- وضع فاتح وداكن حسب إعداد الجهاز، وكل الواجهة من اليمين للشمال.
- مرفقات في الشات: صور من المعرض أو الكاميرا وملفات (`lib/media/attachments.dart`).
- التسجيل الصوتي وقراءة الردود بالصوت (`lib/media/voice.dart`).
- محرر الصور: قص وفلاتر وطبقات وملصقات، وبيتفتح من الشات ومن تبويب المحرر (`lib/editor`).
- صفحة الحساب: الملف الشخصي، تغيير كلمة المرور، مسح المحادثات، تسجيل الخروج، وحذف الحساب.

## التشغيل

المطلوب: Flutter 3.50 أو أحدث، والخادم شغال (شوف README الرئيسي).

```powershell
cd mobile
flutter pub get
flutter run -d chrome --dart-define=API_URL=http://localhost:8000
```

على موبايل Android حقيقي، حط عنوان الكمبيوتر على الشبكة بدل `localhost`، أو عنوان الخادم المنشور:

```powershell
flutter run --dart-define=API_URL=https://your-server.example.com
```

على الويب، الخادم لازم يسمح بعنوان التطبيق في `CORS_ORIGINS` في `backend/.env`.

## بناء APK

فيه نسختين (flavors)، ولازم تختار واحدة في أي تشغيل أو بناء على Android:

| النسخة | الاسم على الموبايل | الـ package |
| --- | --- | --- |
| `production` | Tagseed | `app.tagseed.tagseed` |
| `staging` | Tagseed Staging | `app.tagseed.tagseed.staging` (بيتثبت جنب العادي) |

```powershell
flutter build apk --release --flavor staging --dart-define=API_URL=https://tagseed-deploy.vercel.app
flutter build apk --release --flavor production --dart-define=API_URL=https://tagseed-deploy.vercel.app
```

الملف بيطلع في `build/app/outputs/flutter-apk/`. نسخة الـ release فيها R8 (تصغير الكود والموارد)، وملف
`build/app/outputs/mapping/<flavor>Release/mapping.txt` لازم يتحفظ مع كل نسخة علشان تقرا الأخطاء من الموبايل.
لسه موقّعة بمفتاح التجربة: تنفع للتثبيت والتجربة، بس Google Play محتاج مفتاح توقيع خاص.
لو عايز ملف أصغر لكل نوع موبايل: زوّد `--split-per-abi`.

## الألوان والخطوط

`lib/theme/tokens.dart` متولّد من `design/tokens.json`، متعدّلوش بإيدك. بعد أي تعديل في التوكنز:

```powershell
node design/build-tokens.mjs
```

الثيم نفسه في `lib/theme/theme.dart`، وبيستخدم `material_ui` (مكتبة Material الجديدة من Flutter 3.47).
