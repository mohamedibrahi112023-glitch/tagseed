import 'package:material_ui/material_ui.dart';

import 'shapes.dart';
import 'tokens.dart';

export 'shapes.dart';
export 'tokens.dart';

/// سلم الخطوط: كله Cairo (مضمّن في التطبيق) ومقاساته من التوكنز، فكل الشاشات بنفس الشكل.
TextTheme _textTheme(TagseedColors c) {
  TextStyle s(double size, FontWeight w, {double h = TagseedLeading.tight, Color? color}) =>
      TextStyle(fontFamily: TagseedFont.family, fontSize: size, fontWeight: w, height: h, color: color ?? c.ink);
  return TextTheme(
    displaySmall: s(TagseedSize.s3xl, FontWeight.w800),
    headlineMedium: s(TagseedSize.s2xl, TagseedFont.bold),
    headlineSmall: s(TagseedSize.xl, TagseedFont.bold),
    titleLarge: s(TagseedSize.xl, TagseedFont.bold),
    titleMedium: s(TagseedSize.lg, TagseedFont.bold),
    titleSmall: s(TagseedSize.base, TagseedFont.semibold),
    bodyLarge: s(TagseedSize.base, TagseedFont.regular, h: 1.6),
    bodyMedium: s(TagseedSize.base, TagseedFont.regular, h: 1.6),
    bodySmall: s(TagseedSize.md, TagseedFont.regular, h: 1.5, color: c.inkMuted),
    labelLarge: s(TagseedSize.base, TagseedFont.bold),
    labelMedium: s(TagseedSize.sm, TagseedFont.semibold),
    labelSmall: s(TagseedSize.xs, TagseedFont.semibold),
  );
}

/// ثيم التطبيق مبني بالكامل من tokens.dart (نفس قيم الويب).
ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.light ? TagseedColors.light : TagseedColors.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.accent,
    onSecondary: c.onAccent,
    secondaryContainer: c.accent,
    onSecondaryContainer: c.onAccent,
    error: c.danger,
    onError: c.onDanger,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.inkMuted,
    outline: c.borderStrong,
    outlineVariant: c.borderSoft,
    surfaceContainerHighest: c.surfaceRaised,
    surfaceContainerHigh: c.surfaceRaised,
    surfaceContainer: c.surface,
    surfaceContainerLow: c.surface,
  );
  // fontFamily على مستوى الثيم: أي نص (أزرار، قوايم، حوارات) بياخد Cairo حتى لو ستايله من غير خط
  final base = ThemeData(brightness: brightness, useMaterial3: true, fontFamily: TagseedFont.family);
  final text = _textTheme(c);
  // حواف الخانات أحد شوية علشان تمشي مع الأركان المقطوعة
  final radius = BorderRadius.circular(Facet.sm);
  OutlineInputBorder field(Color color) =>
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: color, width: 2));
  final buttonShape = facet(Facet.md);
  final buttonText = text.labelLarge;

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    textTheme: text,
    primaryTextTheme: text,
    extensions: [c],
    iconTheme: IconThemeData(color: c.ink, size: 22),
    appBarTheme: AppBarTheme(
      backgroundColor: c.navBg,
      foregroundColor: c.navInk,
      iconTheme: IconThemeData(color: c.navInk),
      actionsIconTheme: IconThemeData(color: c.navInk),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleMedium?.copyWith(color: c.navInk),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surfaceRaised,
      indicatorColor: c.accent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((s) =>
          IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? c.onAccent : c.inkSubtle)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelMedium!.copyWith(
          color: s.contains(WidgetState.selected) ? c.ink : c.inkSubtle,
          fontWeight: s.contains(WidgetState.selected) ? TagseedFont.bold : TagseedFont.semibold)),
    ),
    drawerTheme: DrawerThemeData(backgroundColor: c.navBg, width: TagseedLayout.sidebar),
    dividerTheme: DividerThemeData(color: c.borderSoft, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: c.inkMuted,
      textColor: c.ink,
      titleTextStyle: text.titleSmall,
      subtitleTextStyle: text.bodySmall,
      contentPadding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4, vertical: 2),
      minVerticalPadding: TagseedSpace.s2,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.inkSubtle),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.surfaceSunken),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(facet(Facet.md)),
        textStyle: WidgetStatePropertyAll(text.labelMedium),
        side: WidgetStatePropertyAll(BorderSide(color: c.border, width: 1.5)),
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.surfaceRaised),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.ink),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.ink),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: facet(Facet.xl),
      titleTextStyle: text.titleMedium,
      contentTextStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.borderSoft,
      shape: const BeveledRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Facet.xl))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      textStyle: text.bodyMedium,
      shape: facet(Facet.md),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceRaised,
      hintStyle: text.bodyMedium?.copyWith(color: c.inkSubtle),
      labelStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
      floatingLabelStyle: text.labelMedium?.copyWith(color: c.ink),
      contentPadding: const EdgeInsets.symmetric(horizontal: TagseedSpace.s4, vertical: TagseedSpace.s3),
      border: field(c.borderSoft),
      enabledBorder: field(c.borderSoft),
      focusedBorder: field(c.focus),
      errorBorder: field(c.danger),
      focusedErrorBorder: field(c.danger),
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
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.ink, textStyle: buttonText)),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.navBg,
      contentTextStyle: text.bodyMedium?.copyWith(color: c.navInk),
      behavior: SnackBarBehavior.floating,
      shape: facet(Facet.md),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : null),
      checkColor: WidgetStatePropertyAll(c.onPrimary),
      shape: facet(3),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.primary),
    chipTheme: ChipThemeData(shape: facet(Facet.sm, side: BorderSide(color: c.borderSoft))),
  );
}

extension TagseedTheme on BuildContext {
  TagseedColors get colors => Theme.of(this).extension<TagseedColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
}
