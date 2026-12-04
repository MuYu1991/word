import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../theme/system_ui.dart';
import '../utils/quotes.dart';

class HeroStat {
  const HeroStat(this.value, this.label);
  final String value;
  final String label;
}

/// 对齐 UniApp 橙色渐变 hero
class AppHero extends StatelessWidget {
  const AppHero({
    super.key,
    required this.badge,
    required this.title,
    this.subtitle,
    this.stats = const [],
    this.trailing,
    this.compact = false,
    this.compactTitle,
    this.compactTrailing,
  });

  final String badge;
  final String title;
  final String? subtitle;
  final List<HeroStat> stats;
  final Widget? trailing;
  final bool compact;
  final String? compactTitle;
  final Widget? compactTrailing;

  @override
  Widget build(BuildContext context) {
    // edge-to-edge 下用 viewPadding，避免 Scaffold 把 padding.top 吃成 0
    final top = MediaQuery.viewPaddingOf(context).top;
    final quote = context.watch<QuoteService>().textOf(QuoteSlots.vocab);
    final sub = subtitle ?? '${todayLabel()} | $quote';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppSystemUi.onVibrant,
      child: Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: compact ? 10 : 12),
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, compact ? 12 : 14),
      decoration: BoxDecoration(
        gradient: heroGradient(context),
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(compact ? 12 : 16),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: compact
            ? SizedBox(
                key: const ValueKey('mini'),
                height: 36,
                child: Row(
                  children: [
                    Text(
                      compactTitle ?? title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    ?compactTrailing,
                  ],
                ),
              )
            : Row(
                key: const ValueKey('full'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          badge.toUpperCase(),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ] else if (stats.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < stats.length; i++) ...[
                          if (i > 0)
                            Container(
                              width: 1,
                              height: 18,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          Column(
                            children: [
                              Text(
                                stats[i].value,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  height: 1,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                stats[i].label,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
        ),
      ),
    );
  }
}

class HeroLinkChip extends StatelessWidget {
  const HeroLinkChip({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
