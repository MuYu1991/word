import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/center_toast.dart';
import '../widgets/page_header.dart';
import '../widgets/secondary_scaffold.dart';

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = store.blockedMap.entries.toList()
      ..sort((a, b) {
        final aa = (a.value['unblockAt'] as num?)?.toInt() ?? 0;
        final bb = (b.value['unblockAt'] as num?)?.toInt() ?? 0;
        return bb.compareTo(aa);
      });
    final active = items.where((e) {
      final u = (e.value['unblockAt'] as num?)?.toInt() ?? 0;
      return u <= 0 || u > now;
    }).toList();

    return SecondaryScaffold(
      header: AppNavBar(
        title: '屏蔽词',
        subtitle: '生效中 ${active.length}',
        trailing: HeaderStatsCard(
          stats: [
            PageHeaderStat('${active.length}', '屏蔽中'),
            PageHeaderStat('${items.length}', '记录'),
          ],
        ),
      ),
      belowHeader: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          '屏蔽期间不会出现在抽记训练中',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.text3(context),
          ),
        ),
      ),
      body: items.isEmpty
          ? Center(
              child: Text(
                '暂无屏蔽词\n在单词详情里可设置屏蔽天数',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.text3(context),
                  height: 1.5,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final e = items[i];
                final meta = e.value;
                final unblockAt = (meta['unblockAt'] as num?)?.toInt() ?? 0;
                final days = (meta['days'] as num?)?.toInt() ?? 0;
                final activeItem = unblockAt <= 0 || unblockAt > now;
                final left = unblockAt > now
                    ? ((unblockAt - now) / (24 * 60 * 60 * 1000)).ceil()
                    : 0;
                final word = store.findWord(e.key);
                return Material(
                  color: AppColors.card(context),
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    title: Text(
                      word?.word ?? e.key,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.text(context),
                      ),
                    ),
                    subtitle: Text(
                      activeItem
                          ? '屏蔽 $days 天 · 剩余约 $left 天'
                          : '已到期，可重新屏蔽或忽略',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.text3(context),
                      ),
                    ),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryOf(context),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      onPressed: () async {
                        await store.unblockWord(e.key);
                        if (!context.mounted) return;
                        showCenterToast(
                          context,
                          message: '已解除屏蔽「${e.key}」',
                        );
                      },
                      child: const Text(
                        '解除',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

Future<void> showBlockWordDialog(
  BuildContext context, {
  required String word,
}) async {
  const presets = [7, 14, 30,60];
  final days = await showGeneralDialog<int>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: Colors.black.withValues(alpha: 0.4),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, anim, secondary) {
      final dark = AppColors.isDark(ctx);
      final primary = AppColors.primaryOf(ctx);
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 320,
            margin: const EdgeInsets.symmetric(horizontal: 28),
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
            decoration: BoxDecoration(
              color: AppColors.surface(ctx),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '屏蔽「$word」',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text(ctx),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '屏蔽期间不会出现在抽记训练中',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppColors.text3(ctx),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.start,
                  children: [
                    for (final d in presets)
                      // 勿给 Container 设 alignment：Wrap 会给满宽约束，
                      // 带 alignment 的 Container 会撑满一行 → 一行一个
                      GestureDetector(
                        onTap: () => Navigator.pop(ctx, d),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: dark
                                ? AppColors.darkChip
                                : AppColors.lightChip,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            child: Text(
                              '$d 天',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                                color: primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 40,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: dark
                          ? Colors.white.withValues(alpha: 0.10)
                          : AppColors.lightChip,
                      foregroundColor:
                          dark ? AppColors.darkText2 : AppColors.lightText2,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      '取消',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
  if (days == null || !context.mounted) return;
  try {
    await context.read<WordStore>().blockWord(word, days: days);
    if (!context.mounted) return;
    showCenterToast(context, message: '已屏蔽「$word」$days 天');
  } catch (e) {
    if (!context.mounted) return;
    showCenterToast(context, message: '屏蔽失败: $e');
  }
}