import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/page_header.dart';
import '../widgets/secondary_scaffold.dart';

class WrongbookScreen extends StatelessWidget {
  const WrongbookScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final active = store.wrongMap.entries.toList()
      ..sort((a, b) => b.value.wrongCount.compareTo(a.value.wrongCount));
    final days = store.wrongDays();

    return SecondaryScaffold(
      header: AppNavBar(
        title: '错词本',
        subtitle: '待加强 ${active.length}',
        trailing: HeaderStatsCard(
          stats: [
            PageHeaderStat('${active.length}', '待练'),
            PageHeaderStat('${days.length}', '天数'),
          ],
        ),
      ),
      belowHeader: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          '待加强（连对 $wrongClearStreak 次移出；屏蔽中连对 $wrongClearStreakBlocked 次）',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.text(context),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          if (active.isEmpty)
            _box(
              context,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    '暂无待加强错词',
                    style: TextStyle(color: AppColors.text3(context)),
                  ),
                ),
              ),
            )
          else
            ...active.map((e) {
              final w = store.findWord(e.key);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w?.word ?? e.key,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.text(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if ((w?.phonetic ?? '').isNotEmpty) w!.phonetic,
                              w?.meaning ?? '',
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
                          '错 ${e.value.wrongCount}',
                          style: const TextStyle(
                            color: AppColors.danger,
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
            Text('暂无历史', style: TextStyle(color: AppColors.text3(context)))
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
      ),
    );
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
