import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 沉浸式系统栏：透明底；浅色模式黑色图标，深色模式白色图标。
class AppSystemUi {
  AppSystemUi._();

  static const _channel = MethodChannel('cn.studycert.word/system_ui');
  static int _token = 0;
  static bool? _lastDarkIcons;

  /// 浅色内容底 → 黑色状态栏文字/图标
  static SystemUiOverlayStyle get light => _style(darkIcons: true);

  /// 深色内容底 → 白色状态栏文字/图标
  static SystemUiOverlayStyle get dark => _style(darkIcons: false);

  static SystemUiOverlayStyle get onVibrant => dark;
  static SystemUiOverlayStyle get onLight => light;

  static SystemUiOverlayStyle _style({required bool darkIcons}) {
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          darkIcons ? Brightness.dark : Brightness.light,
      statusBarBrightness: darkIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          darkIcons ? Brightness.dark : Brightness.light,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  static SystemUiOverlayStyle of(BuildContext context) =>
      forBrightness(Theme.of(context).brightness);

  static SystemUiOverlayStyle forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// 跟系统深浅（ThemeMode.system；勿用 MaterialApp 外的 Theme.of）
  static SystemUiOverlayStyle forPlatform() => forBrightness(
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
      );

  static Future<void> apply(BuildContext context) =>
      applyStyle(of(context));

  static Future<void> applyPlatform() => applyStyle(forPlatform());

  /// 同步 Flutter + 原生。深浅切换时强制破缓存并重试，避免安卓卡在白色图标。
  static Future<void> applyStyle(SystemUiOverlayStyle style) async {
    final token = ++_token;
    final darkIcons = style.statusBarIconBrightness == Brightness.dark;
    final switched = _lastDarkIcons != null && _lastDarkIcons != darkIcons;
    _lastDarkIcons = darkIcons;

    if (switched) {
      // 打破 SystemChrome「与上次相同则跳过」；并给 OEM 一个翻转边沿
      SystemChrome.setSystemUIOverlayStyle(_style(darkIcons: !darkIcons));
      await _invokeNative(darkIcons: !darkIcons, force: true);
      await Future<void>.delayed(Duration.zero);
      if (token != _token) return;
    }

    SystemChrome.setSystemUIOverlayStyle(style);
    await _invokeNative(darkIcons: darkIcons, force: switched);

    if (!switched) return;

    for (final delay in const [
      Duration(milliseconds: 16),
      Duration(milliseconds: 80),
      Duration(milliseconds: 320),
    ]) {
      await Future<void>.delayed(delay);
      if (token != _token) return;
      SystemChrome.setSystemUIOverlayStyle(style);
      await _invokeNative(darkIcons: darkIcons, force: true);
    }
  }

  static Future<void> _invokeNative({
    required bool darkIcons,
    required bool force,
  }) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('setStatusBarDarkIcons', {
        'darkIcons': darkIcons,
        'force': force,
        'seq': _token,
      });
    } catch (_) {}
  }
}
