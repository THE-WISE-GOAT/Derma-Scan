import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_database.dart';
import 'modules/app_config.dart';
import 'modules/app_theme.dart';
import 'views/widget_tree.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  AppTheme.themeMode.value = _readThemeMode(prefs);

  // Open the local database early so the old preference cleanup runs once.
  try {
    await AppDatabase.instance.database;
  } catch (_) {
    // The app still starts; screens show a clear error if storage fails.
  }

  final accepted = await AppConfig.disclaimerAccepted();
  runApp(DermaScanApp(needsOnboarding: !accepted));
}

ThemeMode _readThemeMode(SharedPreferences prefs) {
  switch (prefs.getString(AppConfig.keyThemeMode)) {
    case 'dark':
      return ThemeMode.dark;
    case 'light':
      return ThemeMode.light;
    case 'system':
      return ThemeMode.system;
  }
  return (prefs.getBool('darkMode') ?? false)
      ? ThemeMode.dark
      : ThemeMode.system;
}

class DermaScanApp extends StatelessWidget {
  final bool needsOnboarding;

  const DermaScanApp({super.key, required this.needsOnboarding});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.themeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'DermaScan AI',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: WidgetTree(needsOnboarding: needsOnboarding),
        );
      },
    );
  }
}
