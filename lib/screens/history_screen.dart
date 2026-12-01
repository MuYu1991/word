import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_nav_bar.dart';
import '../widgets/page_header.dart';
import '../widgets/secondary_scaffold.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.initialTab = 'all'});

  /// `all` | `added` | `practice`
  final String initialTab;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late String _tab;

  static const _tabs = [
    ('all', '全部'),
    ('added', '新增'),
    ('practice', '抽记'),
  ];

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final days = store.historyDayList().where((d) {
      if (_tab == 'added') return d.added > 0;
      if (_tab == 'practice') return d.practiced > 0;
      return true;
    }).toList();

    final tip = switch (_tab) {
      'added' => '按日期查看每天新增的单词',
      'practice' => '按日期查看每天的抽记记录',
      _ => '按日期查看过去的新增与抽记记录',
    };

    return SecondaryScaffold(
      header: AppNavBar(
        title: '历史记录',
        subtitle: days.isEmpty ? '暂无记录' : '共 ${days.length} 天',
        trailing: days.isEmpty
            ? null
            : HeaderStatsCard(
                stats: [
                  PageHeaderStat('${days.length}', '天数'),
                  PageHeaderStat(
                    '${days.fold<int>(0, (s, d) => s + d.added)}',
                    '新增',
                  ),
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
                for (final (key, label) in _tabs) ...[
                  if (key != _tabs.first.$1) const SizedBox(width: 8),
                  Expanded(
                    child: _TabChip(
                      label: label,
                      selected: _tab == key,
                      onTap: () => setState(() => _tab = key),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              tip,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.text3(context),
              ),
            ),
          ],
        ),
      ),
      body: days.isEmpty
          ? Center(
              child: Text(
                _tab == 'added'
                    ? '暂无新增记录'
                    : (_tab == 'practice' ? '暂无抽记记录' : '暂无历史'),
                style: TextStyle(color: AppColors.text3(context)),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: days.length,
              itemBuilder: (context, i) {
                final row = days[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _RowCard(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => HistoryDayScreen(day: row.day),
                        ),
                      );
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                row.day,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: AppColors.text(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '练习 ${row.practiced} · 新增 ${row.added}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.text3(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.text3(context),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryOf(context);
    return Material(
      color: selected
          ? primary
          : (AppColors.isDark(context)
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.78)),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 34,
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
              color: selected ? Colors.white : AppColors.text(context),
            ),
          ),
        ),
      ),
    );
  }
}

class HistoryDayScreen extends StatelessWidget {
  const HistoryDayScreen({super.key, required this.day});

  final String day;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final stat = store.dailyStats[day];
    final practiced = <MapEntry<String, int>>[];
    if (stat is Map) {
      final raw =
          stat['words'] ?? stat['practicedWords'] ?? stat['practiceWords'];
      if (raw is Map) {
        raw.forEach((k, v) {
          practiced.add(
            MapEntry('$k', v is num ? v.toInt() : int.tryParse('$v') ?? 0),
          );
        });
        practiced.sort((a, b) => b.value.compareTo(a.value));
      }
    }
    final addedWords = store.wordsAddedOnDay(day);

    return SecondaryScaffold(
      header: AppNavBar(
        title: day,
        subtitle: '当日明细',
        trailing: HeaderStatsCard(
          stats: [
            PageHeaderStat('${practiced.length}', '练习'),
            PageHeaderStat('${addedWords.length}', '新增'),
          ],
        ),
      ),
      belowHeader: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          '练习 ${practiced.length} · 新增 ${addedWords.length}',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.text3(context),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          _SectionTitle('练习'),
          const SizedBox(height: 8),
          if (practiced.isEmpty)
            _EmptyHint('当日无练习')
          else
            _RowCard(
              child: Column(
                children: [
                  for (var i = 0; i < practiced.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color:
                            AppColors.border(context).withValues(alpha: 0.6),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              practiced[i].key,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.text(context),
                              ),
                            ),
                          ),
                          Text(
                            '${practiced[i].value} 次',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 16),
          _SectionTitle('新增 ${addedWords.length}'),
          const SizedBox(height: 8),
          if (addedWords.isEmpty)
            _EmptyHint('当日无新增')
          else
            _RowCard(
              child: Column(
                children: [
                  for (var i = 0; i < addedWords.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color:
                            AppColors.border(context).withValues(alpha: 0.6),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            addedWords[i].word,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.text(context),
                            ),
                          ),
                          if (addedWords[i].meaning.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              addedWords[i].meaning,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.text3(context),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 15,
        color: AppColors.text(context),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text, style: TextStyle(color: AppColors.text3(context))),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: AppColors.isDark(context)
            ? Colors.white.withValues(alpha: 0.06)
            : AppColors.surface(context).withValues(alpha: 0.92),
        border: Border.all(
          color: AppColors.border(context).withValues(alpha: 0.85),
        ),
      ),
      child: child,
    );

    if (onTap == null) return body;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: body,
      ),
    );
  }
}
