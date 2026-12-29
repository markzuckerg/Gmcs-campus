import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'theme_engine.dart';

/// Dynamic colour tokens backed by the active [ThemeEngine] palette.
abstract final class C {
  static CampusPalette get _p => ThemeEngine.instance.palette;

  static Color get desk => _p.desk;
  static Color get bg => _p.bg;
  static Color get surface => _p.surface;
  static Color get surface2 => _p.surface2;
  static Color get surfaceElevated => _p.surfaceElevated;
  static Color get fg => _p.fg;
  static Color get muted => _p.muted;
  static Color get brass => _p.accent;
  static Color get brassSoft => _p.accentSoft;
  static Color get brassGlow => _p.accentGlow;
  static Color get brassInk => _p.accentInk;
  static Color get line => _p.line;
  static Color get danger => _p.danger;
  static Color get online => _p.online;
  static Color get scrim => _p.scrim;
}

const double kRadius = 20;

TextStyle display(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w600,
  double? height,
}) {
  return GoogleFonts.fraunces(
    fontSize: size * ThemeEngine.instance.fontScale,
    color: color ?? C.fg,
    fontWeight: weight,
    height: height ?? 1.06,
  );
}

TextStyle body(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
}) {
  return GoogleFonts.outfit(
    fontSize: size * ThemeEngine.instance.fontScale,
    color: color ?? C.fg,
    fontWeight: weight,
    height: height,
  );
}

TextStyle label({Color? color}) {
  return GoogleFonts.outfit(
    fontSize: 11.5 * ThemeEngine.instance.fontScale,
    color: color ?? C.brass,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.2,
  );
}

ThemeData campusTheme() {
  final p = ThemeEngine.instance.palette;
  final isDark = p.brightness == Brightness.dark;
  final base = ThemeData(brightness: p.brightness, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    colorScheme: isDark
        ? ColorScheme.dark(
            primary: p.accent,
            onPrimary: p.accentInk,
            surface: p.surface,
            onSurface: p.fg,
            error: p.danger,
          )
        : ColorScheme.light(
            primary: p.accent,
            onPrimary: p.accentInk,
            surface: p.surface,
            onSurface: p.fg,
            error: p.danger,
          ),
    textTheme: base.textTheme.apply(bodyColor: p.fg, displayColor: p.fg),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accentSoft,
      selectionHandleColor: p.accent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: body(15.5, color: p.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: p.accent, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: p.accentInk,
        disabledBackgroundColor: p.accent.withValues(alpha: 0.35),
        disabledForegroundColor: p.accentInk,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadius),
        ),
        textStyle: body(16, weight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        textStyle: body(14, weight: FontWeight.w500),
      ),
    ),
  );
}
