import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// نفس قواعد الخادم (backend/main.py: att_kind) والويب (frontend/src/media.js)
const maxFiles = 5;
const maxFileBytes = 3 * 1024 * 1024; // حد الملف على Vercel
const maxTotalBytes = 3 * 1024 * 1024;

const textExtensions = [
  'txt', 'md', 'csv', 'json', 'xml', 'html', 'css', 'js', 'jsx', 'ts', 'tsx', 'py', 'java', 'c', 'cpp', 'h', 'cs',
  'go', 'rs', 'php', 'rb', 'sql', 'yaml', 'yml', 'log', 'ini', 'sh',
];
const documentExtensions = ['pdf', ...textExtensions];

const _mimes = {
  'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'webp': 'image/webp', 'gif': 'image/gif',
  'heic': 'image/heic', 'heif': 'image/heif', 'pdf': 'application/pdf', 'wav': 'audio/wav', 'mp3': 'audio/mpeg',
  'ogg': 'audio/ogg', 'flac': 'audio/flac', 'aac': 'audio/aac', 'json': 'application/json', 'xml': 'application/xml',
  'js': 'application/javascript',
};

String _ext(String name) => name.contains('.') ? name.split('.').last.toLowerCase() : '';

String mimeFor(String name) => _mimes[_ext(name)] ?? (textExtensions.contains(_ext(name)) ? 'text/plain' : '');

/// image / pdf / audio / text أو null لو مش مدعوم
String? kindOf(String mime, String name) {
  if (mime.startsWith('image/')) return 'image';
  if (mime == 'application/pdf' || _ext(name) == 'pdf') return 'pdf';
  if (mime.startsWith('audio/')) return 'audio';
  if (mime.startsWith('text/') || textExtensions.contains(_ext(name))) return 'text';
  return null;
}

IconData kindIcon(String? kind) => switch (kind) {
      'image' => Icons.image_outlined,
      'pdf' => Icons.picture_as_pdf_outlined,
      'audio' => Icons.graphic_eq_rounded,
      _ => Icons.description_outlined,
    };

String fmtSize(int b) => b < 1024 * 1024 ? '${(b / 1024).round().clamp(1, 1023)} ك.ب' : '${(b / 1024 / 1024).toStringAsFixed(1)} م.ب';

/// مرفق مختار ولسه ما اتبعتش
class PendingFile {
  PendingFile({required this.name, required this.mime, required this.bytes, this.seconds});
  final String name;
  final String mime;
  final Uint8List bytes;
  /// مدة الرسالة الصوتية لو كانت تسجيل
  final int? seconds;

  String? get kind => kindOf(mime, name);
  int get size => bytes.length;

  Map<String, String> toJson() => {'name': name, 'mime': mime, 'data': base64Encode(bytes)};

  /// شكلها في فقاعة المستخدم بعد الإرسال (قبل ما الخادم يرجّع المرفقات المحفوظة)
  Map<String, dynamic> toBubble() => {'name': name, 'mime': mime, 'size': size, 'bytes': bytes};
}

/// بيتأكد إن الملف ينفع يتبعت، ويرجّع رسالة الخطأ لو لأ
String? checkFile(PendingFile f, List<PendingFile> current) {
  if (f.kind == null) return 'نوع الملف «${f.name}» مش مدعوم. المدعوم: صور، PDF، صوت، وملفات نصية وأكواد';
  if (current.length >= maxFiles) return 'أقصى عدد مرفقات في الرسالة $maxFiles';
  if (f.size > maxFileBytes) return 'الملف «${f.name}» أكبر من 3 ميجا';
  final total = current.fold<int>(0, (s, x) => s + x.size) + f.size;
  if (total > maxTotalBytes) return 'مجموع المرفقات أكبر من 3 ميجا';
  return null;
}
