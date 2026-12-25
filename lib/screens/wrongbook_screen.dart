import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/center_toast.dart';
import '../widgets/page_header.dart';
import '../widgets/secondary_scaffold.dart';

/// 从错词本发起练习时回传：`true` 仅高频，`false` 全部错词
typedef WrongbookPracticeResult = bool;

class WrongbookScreen extends StatefulWidget {
  const WrongbookScreen({super.key, this.enablePracticeActions = false});

  /// 为 true 时底栏显示「练习全部 / 仅练高频」（练习页打开时用）
  final bool enablePracticeActions;

  @override
  State<WrongbookScreen> createState() => _WrongbookScreenState();
}

class _WrongbookScreenState extends State<WrongbookScreen> {
  /// `all` | `hot`
  String _tab = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = context.read<WordStore>();
      if (s.hotWrongCount <= 0) setState(() => _tab = 'all');
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final active = store.wrongMap.entries.toList()
      ..sort((a, b) {
        final c = b.value.wrongCount.compareTo(a.value.wrongCount);
        if (c != 0) return c;
        return b.value.lastWrongAt.compareTo(a.value.lastWrongAt);
      });
    final hot = active.where((e) => e.value.wrongCount >= wrongHotMin).toList();
    final visible = _tab == 'hot' ? hot : active;
    final days = store.wrongDays();

    return SecondaryScaffold(
      header: AppNavBar(
        title: '错词本',
        subtitle: _tab == 'hot'
            ? '高频 ${hot.length}'
            : '待加强 ${active.length}',
        trailing: HeaderStatsCard(
          stats: [
            PageHeaderStat('${active.length}', '待练'),
            PageHeaderStat('${hot.length}', '高频'),
          ],
        ),
      ),
      belowHeader: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _WrongTabChip(
                    label: '全部 · ${active.length}',
                    selected: _tab == 'all',
                    onTap: () => setState(() => _tab = 'all'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WrongTabChip(
                    label: '高频 · ${hot.length}',
                    selected: _tab == 'hot',
                    enabled: hot.isNotEmpty,
                    onTap: hot.isEmpty
                        ? null
                        : () => setState(() => _tab = 'hot'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '高频 = 累计打错 ≥ $wrongHotMin 次；连对 $wrongClearStreak 次移出（屏蔽中 $wrongClearStreakBlocked 次）',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.text3(context),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                if (visible.isEmpty)
                  _box(
                    context,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          _tab == 'hot' ? '暂无高频错词' : '暂无待加强错词',
                          style: TextStyle(color: AppColors.text3(context)),
                        ),
                      ),
                    ),
                  )
                else
                  ...visible.map((e) {
                    final w = store.findWord(e.key);
                    final isHot = e.value.wrongCount >= wrongHotMin;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isHot
                              ? AppColors.primaryOf(context)
                                  .withValues(alpha: 0.35)
                              : AppColors.border(context),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        w?.word ?? e.key,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text(context),
                                        ),
                                      ),
                                    ),
                                    if (isHot) ...[
                                      const SizedBox(width: 6),
                                      _HotTag(),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    if ((w?.meaning ?? '').isNotEmpty)
                                      w!.meaning,
                                    _formatAgo(e.value.lastWrongAt),
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.text2(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '错 ×${e.value.wrongCount}',
                                style: TextStyle(
                                  color: isHot
                                      ? AppColors.primaryOf(context)
                                      : AppColors.danger,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                store.isWordBlocked(e.key)
                                    ? '连对 ${e.value.correctStreak}/$wrongClearStreakBlocked · 屏蔽'
                                    : '连对 ${e.value.correctStreak}/$wrongClearStreak',
                                style: TextStyle(
                                  color: AppColors.text3(context),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                if (_tab == 'all') ...[
                  const SizedBox(height: 18),
                  Text(
                    '按日历史',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.text(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (days.isEmpty)
                    Text(
                      '暂无历史',
                      style: TextStyle(color: AppColors.text3(context)),
                    )
                  else
                    ...days.map((entry) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Theme(
                          data: Theme.of(context)
                              .copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            title: Text(entry.key),
                            subtitle: Text('${entry.value.length} 词'),
                            children: [
                              for (final w in entry.value)
                                ListTile(
                                  dense: true,
                                  title: Text('${w['word'] ?? ''}'),
                                  subtitle: Text('${w['meaning'] ?? ''}'),
                                  trailing: Text('错 ${w['wrongCount'] ?? 1}'),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ],
            ),
          ),
          if (widget.enablePracticeActions && active.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        foregroundColor: AppColors.text(context),
                        side: BorderSide(color: AppColors.border(context)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        '练习全部',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: hot.isEmpty
                          ? () {
                              showCenterToast(context, message: '暂无高频错词');
                            }
                          : () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        backgroundColor: AppColors.primaryOf(context),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        '仅练高频',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _formatAgo(int ms) {
    if (ms <= 0) return '尚未记录';
    final diff = DateTime.now().millisecondsSinceEpoch - ms;
    if (diff < 60 * 1000) return '刚刚';
    if (diff < 60 * 60 * 1000) return '${diff ~/ 60000} 分钟前';
    if (diff < 24 * 60 * 60 * 1000) return '${diff ~/ 3600000} 小时前';
    final days = diff ~/ 86400000;
    if (days <= 30) return '$days 天前';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.month}/${d.day}';
  }

  Widget _box(BuildContext context, {required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: child,
    );
  }
}

class _HotTag extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primaryOf(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Text(
        '高频',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.white,
          height: 1.2,
        ),
      ),
    );
  }
}

class _WrongTabChip extends StatelessWidget {
  const _WrongTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryOf(context);
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: selected
            ? primary.withValues(alpha: 0.14)
            : (AppColors.isDark(context)
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.78)),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? primary
                    : AppColors.border(context).withValues(alpha: 0.9),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? primary : AppColors.text2(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
