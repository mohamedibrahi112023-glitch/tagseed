import 'package:material_ui/material_ui.dart';

import 'api/api.dart';
import 'screens/auth_screen.dart';
import 'screens/workspaces_screen.dart';
import 'theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = await Api.create()..init();
  runApp(TagseedApp(api: api));
}

class TagseedApp extends StatelessWidget {
  const TagseedApp({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tagseed',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // التطبيق عربي بالكامل، فالاتجاه من اليمين للشمال في كل الشاشات
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ValueListenableBuilder<bool>(
        valueListenable: api.signedIn,
        builder: (context, signedIn, _) => signedIn ? WorkspacesScreen(api: api) : AuthScreen(api: api),
      ),
    );
  }
}
