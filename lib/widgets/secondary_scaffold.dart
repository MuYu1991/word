import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// 二级页壳：顶栏固定；中间内容区为圆角卡片，滚动只在卡片内。
class SecondaryScaffold extends StatelessWidget {
  const SecondaryScaffold({
    super.key,
    required this.header,
    required this.body,
    this.belowHeader,
    this.bottomGap = 16,
    this.cardRadius = 20,
    this.horizontalInset = 14,
  });

  /// 顶栏（[AppNavBar]），不参与滚动
  final Widget header;

  /// 顶栏下方固定区（如 Tab、提示），在卡片外
  final Widget? belowHeader;

  /// 卡片内可滚动内容
  final Widget body;

  /// 卡片距屏幕底的额外间距（另加系统安全区）
  final double bottomGap;

  /// 内容卡片圆角
  final double cardRadius;

  /// 卡片左右边距
  final double horizontalInset;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final radius = BorderRadius.circular(cardRadius);
    final fill = dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.82);
    final border = dark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.95);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Image(
                image: AssetImage(
                  dark ? 'assets/bg-dark.png' : 'assets/bg.png',
                ),
                fit: BoxFit.cover,
                alignment: Alignment.center,
                gaplessPlayback: true,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                if (belowHeader != null) belowHeader!,
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalInset,
                      2,
                      horizontalInset,
                      bottomGap + safeBottom,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: dark ? 0.28 : 0.08,
                            ),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: radius,
                        clipBehavior: Clip.antiAlias,
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: Container(
                            decoration: BoxDecoration(
                              color: fill,
                              borderRadius: radius,
                              border: Border.all(color: border),
                            ),
                            // 强制吃满卡片高度，避免 ListView 在部分机型上高度为 0
                            child: SizedBox.expand(child: body),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
