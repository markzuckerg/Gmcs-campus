import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CampusThemeId {
  midnightMoss,
  obsidianMint,
  velvetEspresso,
  amoledBlack,
  daylightPaper,
}

enum ChatDensity { comfortable, compact }

class CampusPalette {
  const CampusPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.desk,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surfaceElevated,
    required this.fg,
    required this.muted,
    required this.accent,
    required this.accentInk,
    required this.line,
    required this.danger,
    required this.online,
  });

  final CampusThemeId id;
  final String name;
  final Brightness brightness;
  final Color desk;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surfaceElevated;
  final Color fg;
  final Color muted;
  final Color accent;
  final Color accentInk;
  final Color line;
  final Color danger;
  final Color online;

  Color get accentSoft => accent.withValues(alpha: 0.16);
  Color get accentGlow => accent.withValues(alpha: 0.30);
  Color get scrim =>
      brightness == Brightness.dark ? const Color(0xB80A0D0A) : const Color(0x881A1814);
}

abstract final class CampusPalettes {
  static const midnightMoss = CampusPalette(
    id: CampusThemeId.midnightMoss,
    name: 'Midnight Moss',
    brightness: Brightness.dark,
    desk: Color(0xFF0A0D0A),
    bg: Color(0xFF0F130E),
    surface: Color(0xFF18201A),
    surface2: Color(0xFF222E26),
    surfaceElevated: Color(0xFF2A382F),
    fg: Color(0xFFF5F1E8),
    muted: Color(0xFFA8A394),
    accent: Color(0xFFE5B45B),
    accentInk: Color(0xFF211808),
    line: Color(0xFF2F3E34),
    danger: Color(0xFFE27A68),
    online: Color(0xFF5BD486),
  );

  static const obsidianMint = CampusPalette(
    id: CampusThemeId.obsidianMint,
    name: 'Obsidian Mint',
    brightness: Brightness.dark,
    desk: Color(0xFF070A0C),
    bg: Color(0xFF0B1014),
    surface: Color(0xFF131B22),
    surface2: Color(0xFF1C2730),
    surfaceElevated: Color(0xFF24333F),
    fg: Color(0xFFF0F5F9),
    muted: Color(0xFF8FA3B0),
    accent: Color(0xFF4BE3AC),
    accentInk: Color(0xFF07231A),
    line: Color(0xFF243440),
    danger: Color(0xFFFF6E7A),
    online: Color(0xFF4BE3AC),
  );

  static const velvetEspresso = CampusPalette(
    id: CampusThemeId.velvetEspresso,
    name: 'Velvet Espresso',
    brightness: Brightness.dark,
    desk: Color(0xFF0D0908),
    bg: Color(0xFF140E0C),
    surface: Color(0xFF211815),
    surface2: Color(0xFF2E221E),
    surfaceElevated: Color(0xFF3A2B26),
    fg: Color(0xFFF7EFEA),
    muted: Color(0xFFB39F95),
    accent: Color(0xFFE8986E),
    accentInk: Color(0xFF29140B),
    line: Color(0xFF40302A),
    danger: Color(0xFFE86A6A),
    online: Color(0xFF72D68A),
  );

  static const amoledBlack = CampusPalette(
    id: CampusThemeId.amoledBlack,
    name: 'AMOLED Stealth',
    brightness: Brightness.dark,
    desk: Color(0xFF000000),
    bg: Color(0xFF000000),
    surface: Color(0xFF0E0E10),
    surface2: Color(0xFF1A1A1F),
    surfaceElevated: Color(0xFF24242B),
    fg: Color(0xFFF4F4F6),
    muted: Color(0xFF8E8E98),
    accent: Color(0xFFD6B26E),
    accentInk: Color(0xFF191306),
    line: Color(0xFF25252C),
    danger: Color(0xFFFF6B6B),
    online: Color(0xFF4ADE80),
  );

  static const daylightPaper = CampusPalette(
    id: CampusThemeId.daylightPaper,
    name: 'Daylight Paper',
    brightness: Brightness.light,
    desk: Color(0xFFECE8DF),
    bg: Color(0xFFF7F4EE),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEDE8DE),
    surfaceElevated: Color(0xFFFFFFFF),
    fg: Color(0xFF1C1A16),
    muted: Color(0xFF6B6559),
    accent: Color(0xFFB8791E),
    accentInk: Color(0xFFFFFFFF),
    line: Color(0xFFDCD5C7),
    danger: Color(0xFFC84638),
    online: Color(0xFF1F9D55),
  );

  static const List<CampusPalette> all = [
    midnightMoss,
    obsidianMint,
    velvetEspresso,
    amoledBlack,
    daylightPaper,
  ];

  static CampusPalette byId(CampusThemeId id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return midnightMoss;
  }
}

/// Live-reactive theme, font scale, and chat density controller.
class ThemeEngine extends ChangeNotifier {
  ThemeEngine._();
  static final ThemeEngine instance = ThemeEngine._();

  CampusPalette _palette = CampusPalettes.midnightMoss;
  ChatDensity _density = ChatDensity.comfortable;
  double _fontScale = 1.0;

  CampusPalette get palette => _palette;
  ChatDensity get density => _density;
  double get fontScale => _fontScale;

  Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      final themeName = p.getString('campus_theme');
      if (themeName != null) {
        for (final id in CampusThemeId.values) {
          if (id.name == themeName) {
            _palette = CampusPalettes.byId(id);
            break;
          }
        }
      }
      final densName = p.getString('campus_density');
      if (densName == ChatDensity.compact.name) {
        _density = ChatDensity.compact;
      }
      final scale = p.getDouble('campus_font_scale');
      if (scale != null && scale >= 0.85 && scale <= 1.25) {
        _fontScale = scale;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTheme(CampusThemeId id) async {
    _palette = CampusPalettes.byId(id);
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('campus_theme', id.name);
    } catch (_) {}
  }

  Future<void> setDensity(ChatDensity d) async {
    _density = d;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('campus_density', d.name);
    } catch (_) {}
  }

  Future<void> setFontScale(double scale) async {
    _fontScale = scale.clamp(0.85, 1.25);
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setDouble('campus_font_scale', _fontScale);
    } catch (_) {}
  }
}
