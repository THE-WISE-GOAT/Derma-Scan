// Flutter 3.47 moved Material to material_ui. The old import is kept so the
// app still builds on earlier Flutter versions.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/app_database.dart';
import 'data/profile_store.dart';
import 'modules/app_config.dart';
import 'modules/app_theme.dart';
import 'views/widget_tree.dart';
import 'views/widgets/ui_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  AppTheme.themeMode.value = _readThemeMode(prefs);

  // Open the local database early so migrations and old preference cleanup
  // run once at start.
  try {
    await AppDatabase.instance.database;
  } catch (_) {
    // The app still starts; screens show a clear error if storage fails.
  }

  try {
    await ProfileStore.load();
  } catch (_) {
    // A broken profile must not stop the app.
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
          builder: (context, child) =>
              MedicalBackdrop(child: child ?? const SizedBox.shrink()),
          home: WidgetTree(needsOnboarding: needsOnboarding),
        );
      },
    );
  }
}
