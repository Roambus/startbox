import 'package:flutter/material.dart';

/// Central design tokens for StartForge.
class SfColors {
  static const bg = Color(0xFF0A0D13);
  static const bgDeep = Color(0xFF070A0F);
  static const surface = Color(0xFF11161F);
  static const surfaceHigh = Color(0xFF161D29);
  static const surfaceHover = Color(0xFF1B2431);
  static const border = Color(0xFF222C3C);
  static const borderSoft = Color(0xFF1A2331);
  static const text = Color(0xFFE9EEF7);
  static const textDim = Color(0xFF98A5BB);
  static const textFaint = Color(0xFF66738A);
  static const accent = Color(0xFF6C8CFF);
  static const accent2 = Color(0xFF9D7BFF);
  static const accentSoft = Color(0x1F6C8CFF);
  static const success = Color(0xFF39D6A0);
  static const danger = Color(0xFFFF6B81);
  static const warning = Color(0xFFFFB454);
  static const info = Color(0xFF57C7FF);
}

class SfRadius {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 22.0;
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: SfColors.accent,
    onPrimary: Colors.white,
    secondary: SfColors.accent2,
    onSecondary: Colors.white,
    surface: SfColors.surface,
    onSurface: SfColors.text,
    error: SfColors.danger,
    onError: Colors.white,
  );

  final base = ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Segoe UI',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Microsoft YaHei', 'Segoe UI Emoji'],
    scaffoldBackgroundColor: SfColors.bg,
    splashFactory: InkSparkle.splashFactory,
  );

  final textTheme = base.textTheme
      .copyWith(
        headlineMedium: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: SfColors.text,
        ),
        headlineSmall: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: SfColors.text,
        ),
        titleMedium: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: SfColors.text,
        ),
        titleSmall: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: SfColors.text,
        ),
        bodyMedium: const TextStyle(
          fontSize: 13,
          height: 1.35,
          color: SfColors.text,
        ),
        bodySmall: const TextStyle(
          fontSize: 11.5,
          height: 1.35,
          color: SfColors.textDim,
        ),
        labelLarge: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: SfColors.text,
        ),
      )
      .apply(bodyColor: SfColors.text, displayColor: SfColors.text);

  return base.copyWith(
    textTheme: textTheme,
    dividerTheme: const DividerThemeData(color: SfColors.borderSoft, thickness: 1, space: 1),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: SfColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: SfColors.border),
      ),
      textStyle: const TextStyle(fontSize: 12, color: SfColors.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(3),
      thumbColor: WidgetStateProperty.all(const Color(0x33FFFFFF)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF0D1219),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: const TextStyle(color: SfColors.textFaint, fontSize: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.accent, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.danger),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SfColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: SfColors.border),
      ),
      textStyle: const TextStyle(fontSize: 13, color: SfColors.text),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return SfColors.textFaint;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return SfColors.accent.withOpacity(0.9);
        return const Color(0xFF2A3444);
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}
