import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'tokens.dart';

export 'tokens.dart';

/// ثيم التطبيق مبني بالكامل من tokens.dart (نفس قيم الويب).
ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? TagseedColors.light : TagseedColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.danger,
    onError: c.onDanger,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.inkMuted,
    outline: c.borderStrong,
    outlineVariant: c.borderSoft,
    surfaceContainerHighest: c.surfaceRaised,
  );
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final text = GoogleFonts.cairoTextTheme(base.textTheme).apply(bodyColor: c.ink, displayColor: c.ink);
  final radius = BorderRadius.circular(14);
  OutlineInputBorder field(Color color) =>
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: color, width: 2));
  final buttonShape = RoundedRectangleBorder(borderRadius: radius);
  const buttonText = TextStyle(fontWeight: TagseedFont.bold, fontSize: TagseedSize.base);

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    textTheme: text,
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.navBg,
      foregroundColor: c.navInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleMedium?.copyWith(color: c.navInk, fontWeight: TagseedFont.bold, fontSize: TagseedSize.lg),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: c.navBg, width: TagseedLayout.sidebar),
    dividerTheme: DividerThemeData(color: c.navHover, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.inkSubtle),
      contentPadding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s3, vertical: TagseedSpace.s3),
      border: field(c.border),
      enabledBorder: field(c.border),
      focusedBorder: field(c.focus),
      errorBorder: field(c.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        minimumSize: const Size(0, TagseedControl.comfy),
        padding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s6),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(0, TagseedControl.comfy),
        side: BorderSide(color: c.ink, width: 2),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.ink)),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.navBg,
      contentTextStyle: text.bodyMedium?.copyWith(color: c.navInk),
      behavior: SnackBarBehavior.floating,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : null),
      checkColor: WidgetStatePropertyAll(c.onPrimary),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
  );
}

extension TagseedTheme on BuildContext {
  TagseedColors get colors => Theme.of(this).extension<TagseedColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
