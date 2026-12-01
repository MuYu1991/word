import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../widgets/page_header.dart';
import 'history_screen.dart';
import 'wrongbook_screen.dart';

class RankScreen extends StatefulWidget {
  const RankScreen({super.key});

  @override
  State<RankScreen> createState() => _RankScreenState();
}

class _RankScreenState extends State<RankScreen> {
  bool _rankOpen = true;
  bool _addedOpen = true;
  bool _heroCollapsed = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final next = _scroll.offset > 48
          ? true
          : (_scroll.offset < 12 ? false : _heroCollapsed);
      if (next != _heroCollapsed) setState(() => _heroCollapsed = next);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final rank = store.todayPracticeRank();
    final added = store.todayAddedWords();

    return Column(
      children: [
        PageHeader(
          badge: 'Daily Rank',
          title: '今日排行',
          compact: _heroCollapsed,
          compactTitle: '今日排行',
          compactTrailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderLinkChip(
                label: '错词',
                onTap: () => _goWrong(context),
              ),
              const SizedBox(width: 8),
              HeaderLinkChip(
                label: '历史',
                onTap: () => _goHistory(context),
              ),
            ],
          ),
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HeaderLinkChip(
                    label:
                        '错词本${store.wrongCount > 0 ? ' ${store.wrongCount}' : ''}',
                    onTap: () => _goWrong(context),
                  ),
                  const SizedBox(width: 6),
                  HeaderLinkChip(
                    label: '历史',
                    onTap: () => _goHistory(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    _miniStat(context, '${added.length}', '新增'),
                    const SizedBox(width: 12),
                    _miniStat(context, '${store.todayPracticedCount}', '抽记'),
                    const SizedBox(width: 12),
                    _miniStat(context, '${rank.length}', '练词'),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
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
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      if (store.wrongCount > 0)
                        GestureDetector(
                          onTap: () => _goWrong(context),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface(context)
                                  .withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppColors.primaryOf(context)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '错词本',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text(context),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${store.wrongCount} 个常错词，可单独加强抽记',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.text3(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right,
                                  color: AppColors.primaryOf(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      _Collapse(
                        open: _rankOpen,
                        onToggle: () =>
                            setState(() => _rankOpen = !_rankOpen),
                        title: '今日抽记排行',
                        count: rank.length,
                        link: '查看历史',
                        onLink: () => _goHistory(context),
                        child: rank.isEmpty
                            ? _empty('今天还没有抽记记录')
                            : Column(
                                children: [
                                  for (var i = 0; i < rank.length; i++)
                                    _RankRow(
                                      index: i,
                                      word: rank[i].word,
                                      phonetic: rank[i].phonetic,
                                      meaning: rank[i].meaning,
                                      count: rank[i].practiceCount,
                                    ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 12),
                      _Collapse(
                        open: _addedOpen,
                        onToggle: () =>
                            setState(() => _addedOpen = !_addedOpen),
                        title: '今日新增单词',
                        count: added.length,
                        link: '新增历史',
                        onLink: () => _goHistory(context),
                        child: added.isEmpty
                            ? _empty('今天还没有新增单词')
                            : Column(
                                children: [
                                  for (final w in added)
                                    ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        w.word,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.text(context),
                                        ),
                                      ),
                                      subtitle: Text(
                                        w.phonetic.isNotEmpty
                                            ? w.phonetic
                                            : w.meaning,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _miniStat(BuildContext context, String n, String label) {
    return Column(
      children: [
        Text(
          n,
          style: TextStyle(
            color: AppColors.primaryOf(context),
            fontWeight: FontWeight.w800,
            fontSize: 16,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: AppColors.text2(context),
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  Widget _empty(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(text, style: TextStyle(color: AppColors.text3(context))),
      );

  void _goWrong(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const WrongbookScreen()),
    );
  }

  void _goHistory(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
  }
}

class _Collapse extends StatelessWidget {
  const _Collapse({
    required this.open,
    required this.onToggle,
    required this.title,
    required this.count,
    required this.link,
    required this.onLink,
    required this.child,
  });

  final bool open;
  final VoidCallback onToggle;
  final String title;
  final int count;
  final String link;
  final VoidCallback onLink;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(context).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.text(context),
                      ),
                    ),
                  ),
                  Text(
                    '$count',
                    style: TextStyle(
                      color: AppColors.primaryOf(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: onLink,
                    child: Text(
                      link,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.primaryOf(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    color: AppColors.text3(context),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: child,
            ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.index,
    required this.word,
    required this.phonetic,
    required this.meaning,
    required this.count,
  });

  final int index;
  final String word;
  final String phonetic;
  final String meaning;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = [
      const Color(0xFFF59E0B),
      const Color(0xFF94A3B8),
      const Color(0xFFB45309),
    ];
    final badge = index < 3 ? colors[index] : AppColors.text3(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: badge.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: badge,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  word,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text(context),
                  ),
                ),
                Text(
                  phonetic.isNotEmpty ? phonetic : meaning,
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
          Text(
            '$count 次',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.primaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
