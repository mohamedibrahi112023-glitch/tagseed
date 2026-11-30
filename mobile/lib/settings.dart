import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إعدادات الجهاز (مش الحساب): بتتحفظ محليًا بين المرات.
class AppPrefs {
  AppPrefs._(this._prefs)
      : autoSpeak = ValueNotifier(_prefs.getBool(_autoSpeakKey) ?? false),
        enterToSend = ValueNotifier(_prefs.getBool(_enterKey) ?? false) {
    autoSpeak.addListener(() => _prefs.setBool(_autoSpeakKey, autoSpeak.value));
    enterToSend.addListener(() => _prefs.setBool(_enterKey, enterToSend.value));
  }

  static const _autoSpeakKey = 'tagseed_auto_speak';
  static const _enterKey = 'tagseed_enter_send';

  static Future<AppPrefs> create() async => AppPrefs._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  /// قراءة كل رد بصوت أول ما يخلص
  final ValueNotifier<bool> autoSpeak;

  /// زرار Enter في الكيبورد يبعت الرسالة بدل سطر جديد
  final ValueNotifier<bool> enterToSend;
}
