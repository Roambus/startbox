import 'package:flutter/material.dart';

/// Windows 11 原生暗色（Fluent）配色。
/// 中性色取自 Mica / Layer / Card 三层，强调色取自 WinUI 暗色主题的
/// AccentFillColorDefault（#60CDFF），避免出现与系统割裂的深蓝紫渐变。
class SfColors {
  static const bg = Color(0xFF202020);
  static const bgDeep = Color(0xFF1C1C1C);
  static const surface = Color(0xFF272727);
  static const surfaceHigh = Color(0xFF2D2D2D);
  static const surfaceHover = Color(0xFF333333);
  static const control = Color(0xFF2D2D2D);
  static const controlHover = Color(0xFF383838);
  static const accent = Color(0xFF60CDFF);
  static const accentHover = Color(0xFF6FD3FF);
  static const accentSoft = Color(0x2460CDFF);
  static const onAccent = Color(0xFF000000);
  static const accent2 = Color(0xFF4CC2A0);
  static const text = Color(0xFFFFFFFF);
  static const textDim = Color(0xB8FFFFFF);
  static const textFaint = Color(0x8AFFFFFF);
  static const border = Color(0x24FFFFFF);
  static const borderSoft = Color(0x12FFFFFF);
  static const success = Color(0xFF6CCB5F);
  static const warning = Color(0xFFF9D34C);
  static const danger = Color(0xFFFF99A4);
  static const info = Color(0xFF60CDFF);
}

/// WinUI 控件圆角：控件 4，卡片/浮出层 8。
class SfRadius {
  static const sm = 4.0;
  static const md = 4.0;
  static const lg = 8.0;
  static const xl = 8.0;
}

ThemeData buildSfTheme() {
  const fallback = <String>[
    'Segoe UI',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'PingFang SC',
    'Noto Sans CJK SC',
    'Noto Sans CJK',
  ];
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: false,
    fontFamily: 'Segoe UI Variable Text',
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
      onPrimary: SfColors.onAccent,
      onSurface: SfColors.text,
      onError: SfColors.onAccent,
    ),
    dividerTheme: const DividerThemeData(color: SfColors.borderSoft, thickness: 1, space: 1),
    iconTheme: const IconThemeData(color: SfColors.textDim, size: 16),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: SfColors.accent,
      selectionColor: Color(0x5960CDFF),
      selectionHandleColor: SfColors.accent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SfColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SfRadius.lg),
        side: const BorderSide(color: SfColors.borderSoft),
      ),
      textStyle: const TextStyle(fontSize: 13, color: SfColors.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C2C),
        borderRadius: BorderRadius.circular(SfRadius.sm),
        border: Border.all(color: SfColors.borderSoft),
      ),
      textStyle: const TextStyle(fontSize: 12, color: SfColors.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(5),
      radius: const Radius.circular(2.5),
      thumbColor: WidgetStateProperty.all(const Color(0x4DFFFFFF)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SfColors.control,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: const TextStyle(color: SfColors.textFaint, fontSize: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: const BorderSide(color: SfColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: const BorderSide(color: SfColors.accent, width: 1.4),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: const BorderSide(color: SfColors.border),
      ),
      labelStyle: const TextStyle(color: SfColors.textDim, fontSize: 12.5),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return const Color(0xFF9A9A9A);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return SfColors.accent;
        return Colors.transparent;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return const Color(0x66FFFFFF);
      }),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xFF2C2C2C),
      contentTextStyle: TextStyle(fontSize: 12.5, color: SfColors.text),
      elevation: 8,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.transparent, elevation: 0),
  );
}
