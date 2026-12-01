import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 悬浮柔光玻璃 Tab 条（两侧大圆角）
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.index,
    required this.onChanged,
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// 内容区需预留的底部空隙（条高度 + 外边距，不含系统 safe area）
  static const double barHeight = 62;
  static const double outerGap = 12;
  static double clearanceOf(BuildContext context) =>
      barHeight + outerGap * 2 + MediaQuery.viewPaddingOf(context).bottom;

  static const _tabs = [
    (
      label: '词库',
      icon: 'assets/tabs/tab-vocab.png',
      active: 'assets/tabs/tab-vocab-active.png',
      activeDark: 'assets/tabs/tab-vocab-active-dark.png',
    ),
    (
      label: '抽记',
      icon: 'assets/tabs/tab-practice.png',
      active: 'assets/tabs/tab-practice-active.png',
      activeDark: 'assets/tabs/tab-practice-active-dark.png',
    ),
    (
      label: '我的',
      icon: 'assets/tabs/tab-rank.png',
      active: 'assets/tabs/tab-rank-active.png',
      activeDark: 'assets/tabs/tab-rank-active-dark.png',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    const radius = 28.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, outerGap + bottom),
      child: DecoratedBox(
        // 阴影放在裁剪外层，否则会被 ClipRRect 吃掉
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.38 : 0.10),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: AppColors.primary.withValues(alpha: dark ? 0.12 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? [
                          Colors.white.withValues(alpha: 0.16),
                          Colors.white.withValues(alpha: 0.06),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.78),
                          Colors.white.withValues(alpha: 0.52),
                        ],
                ),
                border: Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.85),
                  width: 1.1,
                ),
              ),
              child: SizedBox(
                height: barHeight,
                child: Row(
                  children: List.generate(_tabs.length, (i) {
                    final t = _tabs[i];
                    final on = i == index;
                    final icon = on
                        ? (dark ? t.activeDark : t.active)
                        : t.icon;
                    return Expanded(
                      child: InkWell(
                        onTap: () => onChanged(i),
                        borderRadius: BorderRadius.circular(24),
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: on
                                  ? AppColors.primaryOf(context).withValues(
                                      alpha: dark ? 0.22 : 0.12,
                                    )
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Image.asset(icon, width: 25, height: 25),
                                Text(
                                  t.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                                    color: on
                                        ? AppColors.primaryOf(context)
                                        : (dark
                                            ? Colors.white70
                                            : AppColors.text3(context)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
