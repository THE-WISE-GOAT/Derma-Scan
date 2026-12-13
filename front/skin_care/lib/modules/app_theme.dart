// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static final ValueNotifier<ThemeMode> themeMode =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  // Clinical palette.
  static const Color teal = Color(0xFF0D9488);
  static const Color tealDark = Color(0xFF2DD4BF);
  static const Color sage = Color(0xFF64748B);
  static const Color slate = Color(0xFF0F172A);
  static const Color ink = Color(0xFF0B1220);
  static const Color paper = Color(0xFFF6FAF9);

  static Color warn(BuildContext context) => Theme.of(context).brightness ==
          Brightness.dark
      ? const Color(0xFFFBBF24)
      : const Color(0xFFB45309);

  static Color danger(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFFCA5A5)
          : const Color(0xFFB91C1C);

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final scheme = ColorScheme.fromSeed(
      seedColor: isDark ? tealDark : teal,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? tealDark : teal,
      onPrimary: isDark ? const Color(0xFF03201D) : Colors.white,
      primaryContainer:
          isDark ? const Color(0xFF134E4A) : const Color(0xFFCCFBF1),
      onPrimaryContainer:
          isDark ? const Color(0xFFCCFBF1) : const Color(0xFF134E4A),
      secondary: isDark ? const Color(0xFFB6C7C1) : const Color(0xFF475569),
      onSecondary: isDark ? ink : Colors.white,
      secondaryContainer:
          isDark ? const Color(0xFF243532) : const Color(0xFFE7EFEC),
      onSecondaryContainer: isDark ? const Color(0xFFE2E8E6) : slate,
      surface: isDark ? const Color(0xFF0F1B1D) : Colors.white,
      onSurface: isDark ? const Color(0xFFF1F5F9) : slate,
      onSurfaceVariant: isDark ? const Color(0xFFB8C6C4) : const Color(0xFF475569),
      outline: isDark ? const Color(0xFF51635F) : const Color(0xFF94A3B8),
      outlineVariant:
          isDark ? const Color(0xFF2C3D3A) : const Color(0xFFD5E0DD),
      error: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
      onError: isDark ? ink : Colors.white,
      errorContainer:
          isDark ? const Color(0xFF4C1D1D) : const Color(0xFFFEE2E2),
      onErrorContainer:
          isDark ? const Color(0xFFFECACA) : const Color(0xFF7F1D1D),
      surfaceContainerLowest: isDark ? ink : Colors.white,
      surfaceContainerHighest:
          isDark ? const Color(0xFF1B2B2D) : const Color(0xFFEDF4F2),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      // The app backdrop paints the gradient; scaffolds stay clear.
      scaffoldBackgroundColor: Colors.transparent,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
    );

    final text = base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
            height: 1.12,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            height: 1.18,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            height: 1.22,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            height: 1.25,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            height: 1.3,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.5),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.5),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        );

    OutlineInputBorder fieldBorder() => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant, width: 1.2),
        );

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor:
            isDark ? const Color(0xFF081214) : paper,
        surfaceTintColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isDark
                ? scheme.outline.withValues(alpha: 0.6)
                : scheme.outlineVariant,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          textStyle: text.labelLarge,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 52),
          textStyle: text.labelLarge,
          side: BorderSide(color: scheme.outline, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: text.labelLarge,
          foregroundColor: scheme.primary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.6)
            : const Color(0xFFF0F6F4),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        border: fieldBorder(),
        enabledBorder: fieldBorder(),
        focusedBorder: fieldBorder().copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        errorBorder: fieldBorder().copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.4),
        ),
        focusedErrorBorder: fieldBorder().copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        height: 72,
        elevation: 3,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.onSurface
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark
            ? scheme.surfaceContainerHighest
            : const Color(0xFFEFF5F3),
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: text.labelMedium?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle:
            text.labelMedium?.copyWith(color: scheme.onPrimaryContainer),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: text.bodyMedium?.copyWith(
          color: isDark ? ink : Colors.white,
        ),
        backgroundColor:
            isDark ? const Color(0xFFE2E8E6) : const Color(0xFF1F2F2D),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primary.withValues(alpha: 0.14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
      ),
    );
  }
}
