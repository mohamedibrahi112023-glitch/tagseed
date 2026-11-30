// Generated from design/tokens.json by design/build-tokens.mjs. Do not edit by hand.
import 'package:material_ui/material_ui.dart';

/// Semantic colors, same names as the CSS variables (bg -> --bg, inkMuted -> --ink-muted).
@immutable
class TagseedColors extends ThemeExtension<TagseedColors> {
  const TagseedColors({required this.bg, required this.surface, required this.surfaceRaised, required this.surfaceSunken, required this.ink, required this.inkMuted, required this.inkSubtle, required this.primary, required this.onPrimary, required this.accent, required this.onAccent, required this.border, required this.borderStrong, required this.borderSoft, required this.focus, required this.navBg, required this.navInk, required this.navMuted, required this.navHover, required this.navHeading, required this.userBubble, required this.onUserBubble, required this.danger, required this.onDanger, required this.dangerLive, required this.warning, required this.success, required this.scrim, required this.overlay});
  final Color bg;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceSunken;
  final Color ink;
  final Color inkMuted;
  final Color inkSubtle;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color onAccent;
  final Color border;
  final Color borderStrong;
  final Color borderSoft;
  final Color focus;
  final Color navBg;
  final Color navInk;
  final Color navMuted;
  final Color navHover;
  final Color navHeading;
  final Color userBubble;
  final Color onUserBubble;
  final Color danger;
  final Color onDanger;
  final Color dangerLive;
  final Color warning;
  final Color success;
  final Color scrim;
  final Color overlay;

  static const light = TagseedColors(
    bg: Color(0xFFEFDCD1),
    surface: Color(0xFFF8F0EB),
    surfaceRaised: Color(0xFFFFFDFB),
    surfaceSunken: Color(0xFFD9C3B8),
    ink: Color(0xFF28356E),
    inkMuted: Color(0xFF4B5080),
    inkSubtle: Color(0xFF666B96),
    primary: Color(0xFF28356E),
    onPrimary: Color(0xFFEFDCD1),
    accent: Color(0xFFBB9593),
    onAccent: Color(0xFF1B2552),
    border: Color(0xFFBB9593),
    borderStrong: Color(0xFF666B96),
    borderSoft: Color(0xFFE3C9C7),
    focus: Color(0xFF28356E),
    navBg: Color(0xFF28356E),
    navInk: Color(0xFFEFDCD1),
    navMuted: Color(0xFFC9CCE0),
    navHover: Color(0xFF666B96),
    navHeading: Color(0xFFBB9593),
    userBubble: Color(0xFF28356E),
    onUserBubble: Color(0xFFEFDCD1),
    danger: Color(0xFF9B2C2C),
    onDanger: Color(0xFFFFF7F5),
    dangerLive: Color(0xFFC53030),
    warning: Color(0xFFB7791F),
    success: Color(0xFF2F6B3A),
    scrim: Color(0x731B2552),
    overlay: Color(0xD9EFDCD1),
  );

  static const dark = TagseedColors(
    bg: Color(0xFF131833),
    surface: Color(0xFF1C2245),
    surfaceRaised: Color(0xFF242B55),
    surfaceSunken: Color(0xFF0E1228),
    ink: Color(0xFFF1E6DE),
    inkMuted: Color(0xFFB9BCD8),
    inkSubtle: Color(0xFF9296BC),
    primary: Color(0xFFE6C6C2),
    onPrimary: Color(0xFF1B2552),
    accent: Color(0xFFBB9593),
    onAccent: Color(0xFF1B2552),
    border: Color(0xFF4A527E),
    borderStrong: Color(0xFF7A7FA8),
    borderSoft: Color(0xFF323A66),
    focus: Color(0xFFE6C6C2),
    navBg: Color(0xFF0E1228),
    navInk: Color(0xFFF1E6DE),
    navMuted: Color(0xFF9DA1C4),
    navHover: Color(0xFF2A3260),
    navHeading: Color(0xFFD4ABA8),
    userBubble: Color(0xFF343D73),
    onUserBubble: Color(0xFFF1E6DE),
    danger: Color(0xFFF08A84),
    onDanger: Color(0xFF2A0E0E),
    dangerLive: Color(0xFFF26B63),
    warning: Color(0xFFE8B866),
    success: Color(0xFF7FC48C),
    scrim: Color(0x99050814),
    overlay: Color(0xE0131833),
  );

  @override
  TagseedColors copyWith() => this;

  @override
  TagseedColors lerp(TagseedColors? o, double t) {
    if (o == null) return this;
    return TagseedColors(
      bg: Color.lerp(bg, o.bg, t)!,
      surface: Color.lerp(surface, o.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, o.surfaceRaised, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, o.surfaceSunken, t)!,
      ink: Color.lerp(ink, o.ink, t)!,
      inkMuted: Color.lerp(inkMuted, o.inkMuted, t)!,
      inkSubtle: Color.lerp(inkSubtle, o.inkSubtle, t)!,
      primary: Color.lerp(primary, o.primary, t)!,
      onPrimary: Color.lerp(onPrimary, o.onPrimary, t)!,
      accent: Color.lerp(accent, o.accent, t)!,
      onAccent: Color.lerp(onAccent, o.onAccent, t)!,
      border: Color.lerp(border, o.border, t)!,
      borderStrong: Color.lerp(borderStrong, o.borderStrong, t)!,
      borderSoft: Color.lerp(borderSoft, o.borderSoft, t)!,
      focus: Color.lerp(focus, o.focus, t)!,
      navBg: Color.lerp(navBg, o.navBg, t)!,
      navInk: Color.lerp(navInk, o.navInk, t)!,
      navMuted: Color.lerp(navMuted, o.navMuted, t)!,
      navHover: Color.lerp(navHover, o.navHover, t)!,
      navHeading: Color.lerp(navHeading, o.navHeading, t)!,
      userBubble: Color.lerp(userBubble, o.userBubble, t)!,
      onUserBubble: Color.lerp(onUserBubble, o.onUserBubble, t)!,
      danger: Color.lerp(danger, o.danger, t)!,
      onDanger: Color.lerp(onDanger, o.onDanger, t)!,
      dangerLive: Color.lerp(dangerLive, o.dangerLive, t)!,
      warning: Color.lerp(warning, o.warning, t)!,
      success: Color.lerp(success, o.success, t)!,
      scrim: Color.lerp(scrim, o.scrim, t)!,
      overlay: Color.lerp(overlay, o.overlay, t)!,
    );
  }
}

abstract final class TagseedFont {
  static const family = 'Cairo';
  static const regular = FontWeight.w400;
  static const semibold = FontWeight.w600;
  static const bold = FontWeight.w700;
}

abstract final class TagseedSize {
  static const double xs = 12.0;
  static const double sm = 13.0;
  static const double md = 14.0;
  static const double base = 16.0;
  static const double lg = 18.0;
  static const double xl = 22.0;
  static const double s2xl = 28.0;
  static const double s3xl = 36.0;
}

abstract final class TagseedSpace {
  static const double s1 = 4.0;
  static const double s2 = 8.0;
  static const double s3 = 12.0;
  static const double s4 = 16.0;
  static const double s5 = 20.0;
  static const double s6 = 24.0;
  static const double s8 = 32.0;
  static const double s10 = 40.0;
  static const double s12 = 48.0;
  static const double s16 = 64.0;
}

abstract final class TagseedRadius {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double pill = 999.0;
}

abstract final class TagseedControl {
  static const double min = 44.0;
  static const double comfy = 48.0;
}

abstract final class TagseedLayout {
  static const double sidebar = 280.0;
  static const double reading = 820.0;
  static const double page = 1312.0;
  static const double narrow = 700.0;
}

abstract final class TagseedLeading {
  static const double tight = 1.4;
  static const double body = 1.8;
}

abstract final class TagseedMotion {
  static const fast = Duration(milliseconds: 120);
  static const base = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
}
