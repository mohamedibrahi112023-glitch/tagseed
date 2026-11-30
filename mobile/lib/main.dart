import 'package:material_ui/material_ui.dart';

import 'api/api.dart';
import 'screens/auth_screen.dart';
import 'screens/shell_screen.dart';
import 'settings.dart';
import 'theme/theme.dart';
import 'theme/theme_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = await Api.create()..init();
  final theme = await ThemeController.create();
  final prefs = await AppPrefs.create();
  runApp(TagseedApp(api: api, theme: theme, prefs: prefs));
}

class TagseedApp extends StatelessWidget {
  const TagseedApp({super.key, required this.api, required this.theme, required this.prefs});
  final Api api;
  final ThemeController theme;
  final AppPrefs prefs;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: theme,
      builder: (context, mode, _) => MaterialApp(
        title: 'Tagseed',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: mode,
        // التطبيق عربي بالكامل، فالاتجاه من اليمين للشمال في كل الشاشات
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ValueListenableBuilder<bool>(
          valueListenable: api.signedIn,
          builder: (context, signedIn, _) =>
              signedIn ? ShellScreen(api: api, theme: theme, prefs: prefs) : AuthScreen(api: api, theme: theme),
        ),
      ),
    );
  }
}
