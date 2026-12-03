import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// 单行输入框统一高度（对齐 UniApp 88rpx ≈ 44）
const kAppInputHeight = 44.0;

/// 对齐 UniApp theme / CSS 变量
class AppColors {
  static const primary = Color(0xFFF16F17);
  static const primary2 = Color(0xFFFF8A33);
  static const accent = Color(0xFFC45A0C);
  static const danger = Color(0xFFC43C4E);
  static const dangerSoft = Color(0xFFFDECEF);
  static const ok = Color(0xFF1F7A5C);
  static const okSoft = Color(0xFFE8F6F1);
  static const warn = Color(0xFFF59E0B);

  static const lightBg = Color(0xFFF7F4F0);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSoft = Color(0xFFFFF7F0);
  static const lightCard = Color(0xFFFFFAF5);
  static const lightInput = Color(0xFFFAF8F5);
  static const lightChip = Color(0xFFFFF1E6);
  static const lightText = Color(0xFF152033);
  static const lightText2 = Color(0xFF4D5B70);
  static const lightText3 = Color(0xFF8B97A8);
  static const lightBorder = Color(0xFFEADFD4);
  static const lightBorderSoft = Color(0xFFF0E4D8);
  static const lightPosBg = Color(0xFFD3D3D3);
  static const lightPosText = Color(0xFF555555);

  static const darkBg = Color(0xFF121212);
  static const darkSurface = Color(0xFF1E1E1E);
  static const darkSoft = Color(0xFF241C16);
  static const darkCard = Color(0xFF2A221C);
  static const darkChip = Color(0xFF3A2A1A);
  static const darkText = Color(0xFFF2EBE3);
  static const darkText2 = Color(0xFFC9BDB0);
  static const darkText3 = Color(0xFF9A9084);
  static const darkBorder = Color(0xFF3A342C);
  static const darkPrimary = Color(0xFFC46A28);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext c) => isDark(c) ? darkBg : lightBg;
  static Color surface(BuildContext c) => isDark(c) ? darkSurface : lightSurface;
  static Color soft(BuildContext c) => isDark(c) ? darkSoft : lightSoft;
  static Color card(BuildContext c) => isDark(c) ? darkCard : lightCard;
  static Color text(BuildContext c) => isDark(c) ? darkText : lightText;
  static Color text2(BuildContext c) => isDark(c) ? darkText2 : lightText2;
  static Color text3(BuildContext c) => isDark(c) ? darkText3 : lightText3;
  static Color border(BuildContext c) => isDark(c) ? darkBorder : lightBorder;
  static Color chip(BuildContext c) => isDark(c) ? darkChip : lightChip;
  static Color primaryOf(BuildContext c) => isDark(c) ? darkPrimary : primary;
}

/// 二级页：右滑/返回用水平平移，不用 Material3 默认缩小缩放
const _slidePageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: CupertinoPageTransitionsBuilder(),
    TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
  },
);

ThemeData buildLightTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      primary: AppColors.primary,
    ),
    scaffoldBackgroundColor: AppColors.lightBg,
  );
  return base.copyWith(
    pageTransitionsTheme: _slidePageTransitions,
    textTheme: GoogleFonts.notoSansScTextTheme(base.textTheme).apply(
      bodyColor: AppColors.lightText,
      displayColor: AppColors.lightText,
    ),
    dividerColor: AppColors.lightBorder,
    inputDecorationTheme: _inputTheme(
      fill: AppColors.lightInput,
      border: AppColors.lightBorder,
      focused: AppColors.primary,
      hint: AppColors.lightText3,
    ),
  );
}

ThemeData buildDarkTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.dark,
      primary: AppColors.darkPrimary,
    ),
    scaffoldBackgroundColor: AppColors.darkBg,
  );
  return base.copyWith(
    pageTransitionsTheme: _slidePageTransitions,
    textTheme: GoogleFonts.notoSansScTextTheme(base.textTheme).apply(
      bodyColor: AppColors.darkText,
      displayColor: AppColors.darkText,
    ),
    dividerColor: AppColors.darkBorder,
    inputDecorationTheme: _inputTheme(
      fill: AppColors.darkCard,
      border: AppColors.darkBorder,
      focused: AppColors.darkPrimary,
      hint: AppColors.darkText3,
    ),
  );
}

InputDecorationTheme _inputTheme({
  required Color fill,
  required Color border,
  required Color focused,
  required Color hint,
}) {
  OutlineInputBorder outline(Color c, {double w = 1}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecorationTheme(
    filled: true,
    fillColor: fill,
    hintStyle: TextStyle(color: hint, fontSize: 14, fontWeight: FontWeight.w400),
    // 与词库 / 抽记输入框统一（约 UniApp 88rpx）
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    isDense: false,
    border: outline(border),
    enabledBorder: outline(border),
    focusedBorder: outline(focused, w: 1.4),
    disabledBorder: outline(border.withValues(alpha: 0.5)),
  );
}

LinearGradient heroGradient(BuildContext context) {
  final p = AppColors.primaryOf(context);
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      AppColors.isDark(context) ? const Color(0xFFA85A22) : AppColors.primary2,
      p,
      AppColors.isDark(context) ? const Color(0xFF8A4A1C) : const Color(0xFFE85D04),
    ],
    stops: const [0, 0.42, 1],
  );
}

String iconForTheme(BuildContext context, String name) {
  return AppColors.isDark(context)
      ? 'assets/icons/$name-dark.png'
      : 'assets/icons/$name.png';
}
