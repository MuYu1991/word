import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/quotes.dart';
import 'blocked_screen.dart';
import 'history_screen.dart';
import 'today_added_screen.dart';
import 'wrongbook_screen.dart';

/// 「我的」页（原排行页）
class MineScreen extends StatelessWidget {
  const MineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final quote = context.watch<QuoteService>().textOf(QuoteSlots.mine);
    final added = store.todayAddedWords();
    final practiced = store.todayPracticeRank();
    final top = MediaQuery.viewPaddingOf(context).top;
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶栏固定：头像 + 昵称 + 日期金句
        Padding(
          padding: EdgeInsets.fromLTRB(16, top + 10, 16, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipOval(
                child: Image.asset(
                  store.avatarAsset,
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 52,
                    height: 52,
                    color: AppColors.chip(context),
                    alignment: Alignment.center,
                    child: Text(
                      store.nickname.isNotEmpty
                          ? store.nickname.substring(0, 1)
                          : 'M',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          store.nickname,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text(context),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: AppColors.text3(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${todayLabel()} · $quote',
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
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: 16 + safeBottom),
            child: ClipRect(
              child: !store.ready
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () async {
                        await Future.wait([
                          store.syncFromRemote(),
                          context.read<QuoteService>().refresh(QuoteSlots.mine),
                        ]);
                      },
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        children: [
                          _MenuCard(
                            icon: 'assets/icons/ctb.png',
                            title: '错词本',
                            subtitle: store.wrongCount > 0
                                ? '${store.wrongCount} 个待加强，可单独加强抽记'
                                : '暂无待加强错词',
                            onTap: () =>
                                _go(context, const WrongbookScreen()),
                          ),
                          const SizedBox(height: 8),
                          _MenuCard(
                            icon: 'assets/icons/pbc.png',
                            title: '屏蔽词',
                            subtitle: store.blockedActiveCount > 0
                                ? '${store.blockedActiveCount} 个生效中，可手动解除'
                                : '屏蔽不想复习的单词',
                            onTap: () =>
                                _go(context, const BlockedScreen()),
                          ),
                          const SizedBox(height: 8),
                          _MenuCard(
                            icon: 'assets/icons/today.png',
                            title: '今日单词',
                            subtitle: practiced.isEmpty
                                ? '今天还没有练习记录'
                                : '今日已练 ${practiced.length} 个词',
                            onTap: () => _go(
                              context,
                              const HistoryScreen(initialTab: 'practice'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _MenuCard(
                            icon: 'assets/icons/addword.png',
                            title: '今日新增单词',
                            subtitle: added.isEmpty
                                ? '今天还没有新增单词'
                                : '今日新增 ${added.length} 个，点进查看',
                            trailing: added.isEmpty
                                ? null
                                : '${added.length}',
                            onTap: () =>
                                _go(context, const TodayAddedScreen()),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  void _go(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final String icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.border(context).withValues(alpha: 0.9),
            ),
          ),
          child: Row(
            children: [
              Image.asset(icon, width: 28, height: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: AppColors.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.25,
                        color: AppColors.text3(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                Text(
                  trailing!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryOf(context),
                  ),
                ),
                const SizedBox(width: 2),
              ],
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.text3(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
