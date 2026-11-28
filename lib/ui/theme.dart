import 'package:flutter/material.dart';

class SfColors {
  static const bg = Color(0xFF0B0F16);
  static const bgDeep = Color(0xFF070A10);
  static const surface = Color(0xFF0F141D);
  static const surfaceHigh = Color(0xFF141B26);
  static const surfaceHover = Color(0xFF1A2230);
  static const accent = Color(0xFF5B8DEF);
  static const accent2 = Color(0xFF9B7BFF);
  static const accentSoft = Color(0x1F5B8DEF);
  static const text = Color(0xFFE9EEF8);
  static const textDim = Color(0xFFA9B4C8);
  static const textFaint = Color(0xFF6B7688);
  static const border = Color(0xFF243044);
  static const borderSoft = Color(0xFF1A2230);
  static const success = Color(0xFF4ED6A5);
  static const warning = Color(0xFFF4A340);
  static const danger = Color(0xFFF27878);
  static const info = Color(0xFF5AC8FA);
}

class SfRadius {
  static const sm = 7.0;
  static const md = 9.0;
  static const lg = 13.0;
  static const xl = 18.0;
}

ThemeData buildSfTheme() {
  const fallback = <String>['Microsoft YaHei UI', 'Microsoft YaHei', 'PingFang SC', 'Noto Sans CJK SC', 'Noto Sans CJK'];
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: false,
    fontFamily: 'Segoe UI',
    fontFamilyFallback: fallback,
    scaffoldBackgroundColor: SfColors.bg,
    canvasColor: SfColors.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );

  return base.copyWith(
    colorScheme: const ColorScheme.dark(
      primary: SfColors.accent,
      secondary: SfColors.accent2,
      surface: SfColors.surface,
      error: SfColors.danger,
      onPrimary: Colors.white,
      onSurface: SfColors.text,
    ),
    dividerTheme: const DividerThemeData(color: SfColors.borderSoft, thickness: 1, space: 1),
    iconTheme: const IconThemeData(color: SfColors.textDim, size: 18),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: SfColors.accent,
      selectionColor: Color(0x555B8DEF),
      selectionHandleColor: SfColors.accent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SfColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: SfColors.borderSoft),
      ),
      textStyle: const TextStyle(fontSize: 12.5, color: SfColors.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xFF1C2432),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: SfColors.borderSoft),
      ),
      textStyle: const TextStyle(fontSize: 11, color: SfColors.text),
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
        borderSide: const BorderSide(color: SfColors.borderSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.accent),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.md),
        borderSide: const BorderSide(color: SfColors.borderSoft),
      ),
      labelStyle: const TextStyle(color: SfColors.textDim, fontSize: 12.5),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return SfColors.textFaint;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return SfColors.accent;
        return SfColors.border;
      }),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF1B2432),
      contentTextStyle: TextStyle(fontSize: 12.5, color: SfColors.text),
      elevation: 12,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.transparent, elevation: 0),
  );
}
