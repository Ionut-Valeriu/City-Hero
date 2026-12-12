import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists and toggles Light / Dark theme mode cleanly across the app.
class ThemeProvider extends ChangeNotifier {
  static const _prefKey = 'cityhero_theme_mode';

  ThemeMode _themeMode;

  ThemeProvider({ThemeMode initialMode = ThemeMode.light})
      : _themeMode = initialMode;

  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'dark' && _themeMode != ThemeMode.dark) {
        _themeMode = ThemeMode.dark;
        notifyListeners();
      } else if (saved == 'light' && _themeMode != ThemeMode.light) {
        _themeMode = ThemeMode.light;
        notifyListeners();
      }
    } catch (_) {
      // Fall back to default light mode if preferences are unavailable.
    }
  }

  Future<void> toggle() =>
      setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey,
        mode == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // Ignore persistence failures gracefully.
    }
  }
}
