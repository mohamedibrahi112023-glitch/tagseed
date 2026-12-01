import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'http_client.dart';

/// عنوان الخادم. غيّره وقت البناء: flutter run --dart-define=API_URL=https://...
/// من غيره: نسخة الـ release بتكلم الموقع المنشور (قبل كده كانت بتكلم localhost فالـ APK ما يشتغلش)،
/// ونسخة التطوير بتكلم السيرفر المحلي.
const _apiOverride = String.fromEnvironment('API_URL');
const apiBase = _apiOverride != ''
    ? _apiOverride
    : (kReleaseMode ? 'https://tagseed-deploy.vercel.app' : 'http://localhost:8000');
const _tokenKey = 'tagseed_token';

class ApiException implements Exception {
  ApiException(this.message, [this.status = 0]);
  final String message;
  final int status;
  bool get dailyLimit => status == 429 && message == 'daily_limit';
  @override
  String toString() => message;
}

/// نفس واجهة الويب (backend/main.py). الجلسة متخزنة في shared_preferences.
class Api {
  Api._(this._prefs) : _token = _prefs.getString(_tokenKey);

  static Future<Api> create() async => Api._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;
  final http.Client _client = makeClient();
  String? _token;

  /// بيتغيّر لما المستخدم يدخل أو يخرج أو الجلسة تنتهي
  final ValueNotifier<bool> signedIn = ValueNotifier(false);

  void init() => signedIn.value = _token != null;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse('$apiBase/api$path').replace(queryParameters: query);

  Future<void> _setToken(String? t) async {
    _token = t;
    t == null ? await _prefs.remove(_tokenKey) : await _prefs.setString(_tokenKey, t);
    signedIn.value = t != null;
  }

  Future<void> signOut() => _setToken(null);

  ApiException _failure(int status, String body) {
    if (status == 401) {
      signOut();
      return ApiException('الجلسة انتهت، سجّل دخول تاني', 401);
    }
    try {
      final detail = jsonDecode(body)['detail'];
      if (detail is String) return ApiException(detail, status);
    } catch (_) {}
    return ApiException('حصلت مشكلة، جرّب تاني', status);
  }

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    final req = http.Request(method, _uri(path, query))..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);
    final http.Response r;
    try {
      r = await http.Response.fromStream(await _client.send(req));
    } on http.ClientException {
      throw ApiException('مش قادرين نوصل للخادم. اتأكد من الإنترنت وجرّب تاني');
    }
    final text = utf8.decode(r.bodyBytes);
    if (r.statusCode >= 400) throw _failure(r.statusCode, text);
    return text.isEmpty ? null : jsonDecode(text);
  }

  Future<void> login(String email, String password) async {
    final d = await _send('POST', '/auth/login', body: {'email': email, 'password': password});
    await _setToken(d['token'] as String);
  }

  Future<void> register({required String name, required String email, required String password}) async {
    final d = await _send('POST', '/auth/register', body: {
      'display_name': name, 'email': email, 'password': password, 'accept_terms': true,
    });
    await _setToken(d['token'] as String);
  }

  Future<Map<String, dynamic>> me() async => Map<String, dynamic>.from(await _send('GET', '/me'));

  /// الخطط (مجاني و Pro) من الخادم، نفس اللي في صفحة الويب
  Future<List<Map<String, dynamic>>> plans() async =>
      List<Map<String, dynamic>>.from((await _send('GET', '/plans'))['plans']);

  /// الدفع لسه مش متربط: بيسجّل إن المستخدم عايز Pro. بيرجّع "waitlist" أو "pro"
  Future<String> requestPro() async => (await _send('POST', '/me/upgrade'))['status'] as String;

  /// تعديل الملف الشخصي: الاسم، المساحة الافتراضية، المجال، البلد (اللي مش null بس بيتغيّر)
  Future<void> updateProfile({String? name, String? homeWs, String? role, String? country}) => _send('PATCH', '/me', body: {
        'display_name': ?name,
        'home_ws': ?homeWs,
        'role': ?role,
        'country': ?country,
      });

  /// تغيير كلمة المرور: الأجهزة التانية بتخرج، والجهاز ده بياخد جلسة جديدة
  Future<void> changePassword(String current, String next) async {
    final d = await _send('POST', '/me/password', body: {'current': current, 'new': next});
    await _setToken(d['token'] as String);
  }

  Future<int> clearConversations() async => (await _send('DELETE', '/me/conversations'))['deleted'] as int;

  Future<void> deleteAccount(String password) async {
    await _send('POST', '/me/delete', body: {'password': password});
    await signOut();
  }

  final Map<String, Future<Uint8List>> _voices = {};

  /// قراءة الرد بصوت عربي (WAV من الخادم). نفس النص ما بيتولّدش مرتين.
  Future<Uint8List> speech(String text) => _voices.putIfAbsent(text, () async {
        final req = http.Request('POST', _uri('/tts'))..headers.addAll(_headers)..body = jsonEncode({'text': text});
        try {
          final r = await http.Response.fromStream(await _client.send(req));
          if (r.statusCode != 200) {
            final e = _failure(r.statusCode, utf8.decode(r.bodyBytes));
            throw e.message == 'daily_voice_limit' ? ApiException('خلصت قراءات الصوت المسموحة النهارده', 429) : e;
          }
          return r.bodyBytes;
        } catch (e) {
          _voices.remove(text); // المحاولة الجاية تطلب تاني
          if (e is http.ClientException) throw ApiException('مش قادرين نوصل للخادم. اتأكد من الإنترنت وجرّب تاني');
          rethrow;
        }
      });

  Future<List<Map<String, dynamic>>> workspaces() async =>
      List<Map<String, dynamic>>.from(await _send('GET', '/workspaces'));

  Future<List<Map<String, dynamic>>> conversations(String workspace) async =>
      List<Map<String, dynamic>>.from(await _send('GET', '/conversations', query: {'workspace': workspace}));

  Future<List<Map<String, dynamic>>> messages(String cid) async =>
      List<Map<String, dynamic>>.from(await _send('GET', '/conversations/$cid'));

  final Map<String, Future<Uint8List>> _files = {};

  /// المرفقات محتاجة الجلسة، فبنحمّلها بنفسنا ونخزنها
  Future<Uint8List> attachment(String id) => _files.putIfAbsent(id, () async {
        final r = await _client.get(_uri('/attachments/$id'), headers: _headers);
        if (r.statusCode != 200) {
          _files.remove(id);
          throw _failure(r.statusCode, utf8.decode(r.bodyBytes));
        }
        return r.bodyBytes;
      });

  /// بث الرد من /chat/stream. الأحداث: start, delta, step, done, error.
  /// stop: لما يكتمل، الطلب بيتلغي والخادم مش بيحفظ الرد.
  Stream<Map<String, dynamic>> streamChat({
    required String message,
    required String workspace,
    String? conversationId,
    List<Map<String, String>> attachments = const [],
    required Future<void> stop,
  }) async* {
    final req = http.AbortableStreamedRequest('POST', _uri('/chat/stream'), abortTrigger: stop)
      ..headers.addAll(_headers);
    req.sink.add(utf8.encode(jsonEncode(
        {'message': message, 'workspace': workspace, 'conversation_id': conversationId, 'attachments': attachments})));
    unawaited(req.sink.close());
    final http.StreamedResponse r;
    try {
      r = await _client.send(req);
    } on http.RequestAbortedException {
      return;
    } on http.ClientException {
      throw ApiException('مش قادرين نوصل للخادم. اتأكد من الإنترنت وجرّب تاني');
    }
    if (r.statusCode >= 400) throw _failure(r.statusCode, await r.stream.bytesToString());
    try {
      await for (final line in r.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (!line.startsWith('data:')) continue;
        try {
          yield Map<String, dynamic>.from(jsonDecode(line.substring(5)));
        } on FormatException {
          continue;
        }
      }
    } on http.RequestAbortedException {
      return;
    }
  }
}
