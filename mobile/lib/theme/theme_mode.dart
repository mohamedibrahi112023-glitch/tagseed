import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// المظهر اللي المستخدم اختاره (فاتح، داكن، أو زي الجهاز)، ومحفوظ بين المرات.
/// نفس فكرة زرار الوضع في الويب (frontend/src/theme.jsx).
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController._(this._prefs) : super(_read(_prefs));

  static const _key = 'tagseed_theme';

  static Future<ThemeController> create() async => ThemeController._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  static ThemeMode _read(SharedPreferences p) => switch (p.getString(_key)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  void set(ThemeMode mode) {
    value = mode;
    mode == ThemeMode.system ? _prefs.remove(_key) : _prefs.setString(_key, mode.name);
  }

  /// بيقلب بين الفاتح والداكن حسب اللي ظاهر دلوقتي
  void toggle(BuildContext context) =>
      set(Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
}

/// زرار الوضع: الأيقونة بتوري الوضع اللي هيتحوّل له
class ThemeToggle extends StatelessWidget {
  const ThemeToggle({super.key, required this.controller, this.color});
  final ThemeController controller;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'الوضع الفاتح' : 'الوضع الداكن',
      color: color,
      onPressed: () => controller.toggle(context),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, a) => RotationTransition(turns: Tween(begin: .75, end: 1.0).animate(a), child: child),
        child: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(dark)),
      ),
    );
  }
}
