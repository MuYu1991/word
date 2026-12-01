import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/page_header.dart';
import '../widgets/secondary_scaffold.dart';
import 'history_screen.dart';

/// 「今日新增单词」二级页
class TodayAddedScreen extends StatelessWidget {
  const TodayAddedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final added = store.todayAddedWords();

    return SecondaryScaffold(
      header: AppNavBar(
        title: '今日新增',
        subtitle: added.isEmpty ? '今天还没有新增' : '共 ${added.length} 个',
        trailing: HeaderStatsCard(
          stats: [
            PageHeaderStat('${added.length}', '新增'),
          ],
        ),
      ),
      belowHeader: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '仅展示今天加入词库的单词',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.text3(context),
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const HistoryScreen(initialTab: 'added'),
                  ),
                );
              },
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryOf(context),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                '新增历史',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
      body: added.isEmpty
          ? Center(
              child: Text(
                '今天还没有新增单词',
                style: TextStyle(color: AppColors.text3(context)),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: added.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final w = added[i];
                return Material(
                  color: AppColors.card(context),
                  borderRadius: BorderRadius.circular(14),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    title: Text(
                      w.word,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.text(context),
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (w.phonetic.isNotEmpty) w.phonetic,
                        if (w.meaning.isNotEmpty) w.meaning,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.text3(context),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
