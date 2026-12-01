import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/quotes.dart';

class PageHeaderStat {
  const PageHeaderStat(this.value, this.label);
  final String value;
  final String label;
}

/// 首页同款浅色顶栏（适配 bg / bg-dark）
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.badge,
    required this.title,
    this.subtitle,
    this.stats = const [],
    this.trailing,
    this.titleTrailing,
    this.compact = false,
    this.compactTitle,
    this.compactTrailing,
    this.quoteSlot = QuoteSlots.practice,
  });

  final String badge;
  final String title;
  final String? subtitle;
  final List<PageHeaderStat> stats;
  final Widget? trailing;
  /// 标题右侧小卡片（如连续打卡天数）
  final Widget? titleTrailing;
  final bool compact;
  final String? compactTitle;
  final Widget? compactTrailing;
  /// 顶部励志文案槽位（各页独立）
  final String quoteSlot;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final quote = context.watch<QuoteService>().textOf(quoteSlot);
    final sub = subtitle ?? '${todayLabel()} · $quote';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, top + (compact ? 6 : 10), 16, 10),
      child: compact
          ? SizedBox(
              height: 36,
              child: Row(
                children: [
                  Text(
                    compactTitle ?? title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text(context),
                    ),
                  ),
                  const Spacer(),
                  ?compactTrailing,
                ],
              ),
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        badge.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                                color: AppColors.text(context),
                              ),
                            ),
                          ),
                          if (titleTrailing != null) ...[
                            const SizedBox(width: 8),
                            titleTrailing!,
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.text3(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 10),
                  trailing!,
                ] else if (stats.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  HeaderStatsCard(stats: stats),
                ],
              ],
            ),
    );
  }
}

/// 顶栏右侧统计卡：左右排布
class HeaderStatsCard extends StatelessWidget {
  const HeaderStatsCard({super.key, required this.stats});
  final List<PageHeaderStat> stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.isDark(context)
            ? AppColors.darkChip
            : const Color(0xFFFFF1E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < stats.length; i++) ...[
            if (i > 0) ...[
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: AppColors.primary.withValues(alpha: 0.18),
              ),
            ],
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  stats[i].value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: AppColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stats[i].label,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.text2(context),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 浅色顶栏上的小链接按钮
class HeaderLinkChip extends StatelessWidget {
  const HeaderLinkChip({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.isDark(context)
              ? Colors.white.withValues(alpha: 0.08)
              : AppColors.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: AppColors.primaryOf(context),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
