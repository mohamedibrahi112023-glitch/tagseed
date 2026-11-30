import 'package:material_ui/material_ui.dart';

// تخمين نوع الطلب وهو بيتكتب (نفس قواعد frontend/src/intent.jsx). تلميح بس، النموذج هو اللي بيقرر.
final _image = RegExp(
    r'(اعمل|اعملي|ولّد|ولد|ارسم|ارسمي|ارسملي|صمم|صمّم|صممي|صمملي|طلع|هات|وريني|ورّيني|عايز اشوف|عايزة اشوف)'
    r'[^.؟?!\n]{0,40}(صورة|صوره|صور|رسمة|رسمه|تصميم|لوجو|شعار|فستان|عباية|أوضة|اوضة|ريسبشن)'
    r'|\b(generate|create|draw|make|show)\b[^.?!\n]{0,40}\b(image|picture|photo|logo)\b|^(صورة|صوره) ',
    caseSensitive: false);
final _search = RegExp(
    r'(دوّر|دور على|ابحث|إبحث|آخر|اخر|أحدث|احدث|أخبار|اخبار|النهارده|انهارده|الأسبوع ده|الشهر ده|السنة دي|سعر|أسعار|اسعار|'
    r'كام سعر|مين كسب|نتيجة|إصدار|اصدار|20[2-3]\d|٢٠[٢-٣][٠-٩])|\b(latest|news|today|price|search|release)\b',
    caseSensitive: false);

enum AskKind { image, search, write }

AskKind? guessIntent(String text) {
  final t = text.trim();
  if (t.length < 6) return null;
  if (_image.hasMatch(t)) return AskKind.image;
  if (_search.hasMatch(t)) return AskKind.search;
  return null;
}

const intentText = {AskKind.image: 'هيرسم صورة', AskKind.search: 'هيدوّر على النت'};

IconData intentIcon(AskKind? i) => switch (i) {
      AskKind.image => Icons.image_outlined,
      AskKind.search => Icons.search_rounded,
      _ => Icons.edit_outlined,
    };

/// تحية حسب الوقت، بالاسم لو موجود
String greeting(String? name) {
  final h = DateTime.now().hour;
  final part = h < 5 ? 'مساء الخير' : h < 12 ? 'صباح الخير' : h < 17 ? 'أهلًا' : 'مساء الخير';
  final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
  return first.isEmpty ? part : '$part يا $first';
}
