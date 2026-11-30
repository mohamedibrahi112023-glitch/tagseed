# قواعد R8 للتطبيق. Flutter وكل plugin بيضيفوا قواعدهم لوحدهم، ودي إضافات بس.

# Flutter بيشير لمكتبة Play Core (للـ deferred components) واحنا مش بنستخدمها
-dontwarn com.google.android.play.core.**

# نحافظ على أسماء الأسطر في الـ stack traces علشان نعرف نقرا الأخطاء من الموبايل
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
