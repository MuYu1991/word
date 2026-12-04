import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 沉浸式系统栏：透明底 + 图标相对内容反色（不做系统灰白衬底）。
class AppSystemUi {
  AppSystemUi._();

  /// [darkContent] 为 true 表示状态栏下方偏深（含橙色 Hero）→ 浅色图标。
  static SystemUiOverlayStyle forBackground({required bool darkContent}) {
    final icons = darkContent ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      // iOS：Brightness.dark = 白字/白图标
      statusBarBrightness: darkContent ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
      // 关闭系统衬底，保持真正透明沉浸；对比靠图标反色
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// 跟随当前主题：浅色页深色图标，深色页浅色图标。
  static SystemUiOverlayStyle of(BuildContext context) => forBackground(
        darkContent: Theme.of(context).brightness == Brightness.dark,
      );

  /// 橙色 Hero / 高饱和顶栏
  static final onVibrant = forBackground(darkContent: true);

  /// 启动白底
  static final onLight = forBackground(darkContent: false);
}
