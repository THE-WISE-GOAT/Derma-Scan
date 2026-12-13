import 'package:shared_preferences/shared_preferences.dart';

/// App settings that survive restarts.
///
/// The build-time value comes from `--dart-define=API_BASE_URL=...`.
/// A saved value in Settings wins over it. The cloud API is the last fallback.
class AppConfig {
  AppConfig._();

  static const String _envApiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Current cloud backend (FastAPI on Render).
  static const String cloudApiBaseUrl = 'https://derma-scan-ym9z.onrender.com';

  static const String defaultApiBaseUrl =
      _envApiBaseUrl == '' ? cloudApiBaseUrl : _envApiBaseUrl;

  static const String keyApiBaseUrl = 'apiBaseUrl';
  static const String keyThemeMode = 'themeMode';
  static const String keyDisclaimerAccepted = 'disclaimerAcceptedV1';

  /// A health check can be slow when the free host wakes up.
  static const Duration healthTimeout = Duration(seconds: 45);

  static Future<String> apiBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(keyApiBaseUrl);
    if (saved != null && saved.trim().isNotEmpty) {
      return normalizeBaseUrl(saved);
    }
    return normalizeBaseUrl(defaultApiBaseUrl);
  }

  static Future<void> setApiBaseUrl(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value.trim().isEmpty) {
      await prefs.remove(keyApiBaseUrl);
      return;
    }
    await prefs.setString(keyApiBaseUrl, normalizeBaseUrl(value));
  }

  static String normalizeBaseUrl(String value) {
    var url = value.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (url.isEmpty) return defaultApiBaseUrl;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url;
  }

  static Future<bool> disclaimerAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyDisclaimerAccepted) ?? false;
  }

  static Future<void> setDisclaimerAccepted(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyDisclaimerAccepted, value);
  }
}
