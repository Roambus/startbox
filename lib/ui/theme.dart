import 'package:flutter/material.dart';

/// WinUI / Windows 11 实际使用的颜色令牌（深浅两套）。
class SfPalette {
  const SfPalette({
    required this.brightness,
    required this.bg,
    required this.bgDeep,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHover,
    required this.control,
    required this.controlHover,
    required this.accent,
    required this.accentHover,
    required this.accentSoft,
    required this.onAccent,
    required this.accent2,
    required this.text,
    required this.textDim,
    required this.textFaint,
    required this.border,
    required this.borderSoft,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
  });

  final Brightness brightness;
  final Color bg;
  final Color bgDeep;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHover;
  final Color control;
  final Color controlHover;
  final Color accent;
  final Color accentHover;
  final Color accentSoft;
  final Color onAccent;
  final Color accent2;
  final Color text;
  final Color textDim;
  final Color textFaint;
  final Color border;
  final Color borderSoft;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  bool get isDark => brightness == Brightness.dark;

  SfPalette copyWith({Color? bg, Color? bgDeep}) => SfPalette(
        brightness: brightness,
        bg: bg ?? this.bg,
        bgDeep: bgDeep ?? this.bgDeep,
        surface: surface,
        surfaceHigh: surfaceHigh,
        surfaceHover: surfaceHover,
        control: control,
        controlHover: controlHover,
        accent: accent,
        accentHover: accentHover,
        accentSoft: accentSoft,
        onAccent: onAccent,
        accent2: accent2,
        text: text,
        textDim: textDim,
        textFaint: textFaint,
        border: border,
        borderSoft: borderSoft,
        success: success,
        warning: warning,
        danger: danger,
        info: info,
      );
}

/// Windows 11 深色默认值：
/// 背景 #202020，卡片 LayerFillColorDefault ≈ #2B2B2B，
/// 强调色 AccentFillColorDefault = #60CDFF（按钮黑字），
/// 主文本 #FFFFFF / 次文本 60.6% / 三级文本 44.6%。
const sfDarkPalette = SfPalette(
  brightness: Brightness.dark,
  bg: Color(0xFF202020),
  bgDeep: Color(0xFF1C1C1C),
  surface: Color(0xFF2B2B2B),
  surfaceHigh: Color(0xFF2F2F2F),
  surfaceHover: Color(0xFF383838),
  control: Color(0xFF2D2D2D),
  controlHover: Color(0xFF383838),
  accent: Color(0xFF60CDFF),
  accentHover: Color(0xFF6FD3FF),
  accentSoft: Color(0x2460CDFF),
  onAccent: Color(0xFF000000),
  accent2: Color(0xFF4CC2A0),
  text: Color(0xFFFFFFFF),
  textDim: Color(0x9BFFFFFF),
  textFaint: Color(0x72FFFFFF),
  border: Color(0x1AFFFFFF),
  borderSoft: Color(0x0FFFFFFF),
  success: Color(0xFF6CCB5F),
  warning: Color(0xFFFCE100),
  danger: Color(0xFFFF99A4),
  info: Color(0xFF60CDFF),
);

/// Windows 11 浅色默认值：
/// 背景 #F3F3F3，卡片 #FFFFFF，强调色 #005FB8（按钮白字），
/// 主文本 #1A1A1A / 次文本 60.6% / 三级文本 44.6%。
const sfLightPalette = SfPalette(
  brightness: Brightness.light,
  bg: Color(0xFFF3F3F3),
  bgDeep: Color(0xFFEDEDED),
  surface: Color(0xFFFFFFFF),
  surfaceHigh: Color(0xFFFFFFFF),
  surfaceHover: Color(0xFFF7F7F7),
  control: Color(0xFFFFFFFF),
  controlHover: Color(0xFFF6F6F6),
  accent: Color(0xFF005FB8),
  accentHover: Color(0xFF0067C0),
  accentSoft: Color(0x14005FB8),
  onAccent: Color(0xFFFFFFFF),
  accent2: Color(0xFF00786A),
  text: Color(0xFF1A1A1A),
  textDim: Color(0x9B000000),
  textFaint: Color(0x72000000),
  border: Color(0x18000000),
  borderSoft: Color(0x0F000000),
  success: Color(0xFF0F7B0F),
  warning: Color(0xFF9D5D00),
  danger: Color(0xFFC42B1C),
  info: Color(0xFF005FB8),
);

/// 全局调色板。切换主题时由根部重建，所有控件重新读取颜色。
class SfColors {
  static SfPalette _palette = sfDarkPalette;

  static SfPalette get palette => _palette;
  static bool get isDark => _palette.isDark;

  static void apply(Brightness brightness, {Color? bg}) {
    if (bg == null) {
      _palette = brightness == Brightness.dark ? sfDarkPalette : sfLightPalette;
      return;
    }
    // 自定义背景色时，按背景明暗选择配色，保证文字与图标始终可读。
    final dark = bg.computeLuminance() < 0.45;
    final base = dark ? sfDarkPalette : sfLightPalette;
    _palette = base.copyWith(
      bg: bg,
      bgDeep: Color.lerp(bg, Colors.black, 0.10)!,
    );
  }

  static Color get bg => _palette.bg;
  static Color get bgDeep => _palette.bgDeep;
  static Color get surface => _palette.surface;
  static Color get surfaceHigh => _palette.surfaceHigh;
  static Color get surfaceHover => _palette.surfaceHover;
  static Color get control => _palette.control;
  static Color get controlHover => _palette.controlHover;
  static Color get accent => _palette.accent;
  static Color get accentHover => _palette.accentHover;
  static Color get accentSoft => _palette.accentSoft;
  static Color get onAccent => _palette.onAccent;
  static Color get accent2 => _palette.accent2;
  static Color get text => _palette.text;
  static Color get textDim => _palette.textDim;
  static Color get textFaint => _palette.textFaint;
  static Color get border => _palette.border;
  static Color get borderSoft => _palette.borderSoft;
  static Color get success => _palette.success;
  static Color get warning => _palette.warning;
  static Color get danger => _palette.danger;
  static Color get info => _palette.info;
  static Color get folder => const Color(0xFFE8A33D);
}

/// WinUI 控件圆角：控件 4，卡片/浮出层 8。
class SfRadius {
  static const sm = 4.0;
  static const md = 4.0;
  static const lg = 8.0;
  static const xl = 8.0;
}

ThemeData buildSfTheme(Brightness brightness) {
  // 使用当前生效的调色板（可能带有自定义背景色）。
  final p = SfColors.palette;
  final base = ThemeData(
    brightness: p.brightness,
    useMaterial3: false,
    fontFamily: 'Segoe UI Variable Text',
    fontFamilyFallback: const <String>[
      'Segoe UI',
      'Microsoft YaHei UI',
      'Microsoft YaHei',
      'PingFang SC',
      'Noto Sans CJK SC',
      'Noto Sans CJK',
    ],
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );

  return base.copyWith(
    colorScheme: ColorScheme(
      brightness: p.brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.accent2,
      onSecondary: p.isDark ? Colors.black : Colors.white,
      surface: p.surface,
      onSurface: p.text,
      error: p.danger,
      onError: p.isDark ? Colors.black : Colors.white,
    ),
    dividerTheme: DividerThemeData(color: p.borderSoft, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.textDim, size: 16),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withOpacity(0.35),
      selectionHandleColor: p.accent,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF9F9F9),
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SfRadius.lg),
        side: BorderSide(color: p.borderSoft),
      ),
      textStyle: TextStyle(fontSize: 13, color: p.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF9F9F9),
        borderRadius: BorderRadius.circular(SfRadius.sm),
        border: Border.all(color: p.borderSoft),
      ),
      textStyle: TextStyle(fontSize: 12, color: p.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(5),
      radius: const Radius.circular(2.5),
      thumbColor: WidgetStateProperty.all(
        p.isDark ? const Color(0x4DFFFFFF) : const Color(0x4D000000),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.control,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: TextStyle(color: p.textFaint, fontSize: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: BorderSide(color: p.accent, width: 1.4),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SfRadius.sm),
        borderSide: BorderSide(color: p.border),
      ),
      labelStyle: TextStyle(color: p.textDim, fontSize: 12.5),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return p.isDark ? Colors.black : Colors.white;
        }
        return p.isDark ? const Color(0xFF9A9A9A) : const Color(0xFF5B5B5B);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.accent;
        return Colors.transparent;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return p.isDark ? const Color(0x66FFFFFF) : const Color(0x66000000);
      }),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 2,
      activeTrackColor: p.accent,
      inactiveTrackColor: p.isDark ? const Color(0x33FFFFFF) : const Color(0x33000000),
      thumbColor: p.accent,
      overlayColor: p.accent.withOpacity(0.12),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9, elevation: 0),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      showValueIndicator: ShowValueIndicator.never,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF9F9F9),
      contentTextStyle: TextStyle(fontSize: 12.5, color: p.text),
      elevation: 8,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.transparent, elevation: 0),
  );
}
