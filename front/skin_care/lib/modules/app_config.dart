import 'package:shared_preferences/shared_preferences.dart';

/// App settings that survive restarts.
///
/// The backend URL defaults to the cloud API and can be changed in Settings
/// for local development.
class AppConfig {
  AppConfig._();

  static const String defaultApiBaseUrl = 'https://derma-scan.anupguragain.com.np';
  static const String keyApiBaseUrl = 'apiBaseUrl';
  static const String keyThemeMode = 'themeMode';
  static const String keyDisclaimerAccepted = 'disclaimerAcceptedV1';

  static Future<String> apiBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return normalizeBaseUrl(prefs.getString(keyApiBaseUrl) ?? defaultApiBaseUrl);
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
