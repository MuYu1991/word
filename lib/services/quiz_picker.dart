import 'dart:math';

import '../models/word.dart';

const quizRecentLimit = 240;

/// 与 UniApp `pickQuizWords` 对齐：未练且未刚抽过优先；刚抽过的新词不再霸占第一题。
List<WordItem> pickQuizWords({
  required List<WordItem> pool,
  required int count,
  required List<String> recentKeys,
  Map<String, WrongMeta>? wrongMap,
  bool wrongOnly = false,
}) {
  var list = List<WordItem>.from(pool);
  if (wrongOnly && wrongMap != null) {
    list = list.where((w) => wrongMap.containsKey(w.key)).toList();
  }
  final n = count.clamp(1, list.isEmpty ? 1 : list.length);
  if (list.isEmpty) return [];

  final now = DateTime.now().millisecondsSinceEpoch;
  const day = 24 * 60 * 60 * 1000;
  final recent = recentKeys.map((e) => e.toLowerCase()).toSet();
  final rand = Random();

  final ranked = list.map((w) {
    final practiceCount = w.practiceCount;
    final lastTouch = w.updatedAt > w.createdAt ? w.updatedAt : w.createdAt;
    final daysSince = lastTouch > 0 ? (now - lastTouch) / day : 999.0;
    final recentlyDrawn = recent.contains(w.key);
    final wrongMeta = wrongMap?[w.key];
    final freshNever = practiceCount <= 0 && !recentlyDrawn ? 1 : 0;
    final sortCount = practiceCount <= 0 && recentlyDrawn ? 1 : practiceCount;
    return _Ranked(
      word: w,
      freshNever: freshNever,
      sortCount: sortCount,
      daysSince: daysSince,
      recentlyDrawn: recentlyDrawn ? 1 : 0,
      wrongCount: wrongMeta?.wrongCount ?? 0,
      lastWrongAt: wrongMeta?.lastWrongAt ?? 0,
      rand: rand.nextDouble(),
    );
  }).toList();

  ranked.sort((a, b) {
    if (wrongOnly) {
      if (a.wrongCount != b.wrongCount) return b.wrongCount.compareTo(a.wrongCount);
      if (a.lastWrongAt != b.lastWrongAt) {
        return b.lastWrongAt.compareTo(a.lastWrongAt);
      }
      if (a.recentlyDrawn != b.recentlyDrawn) {
        return a.recentlyDrawn.compareTo(b.recentlyDrawn);
      }
      return a.rand.compareTo(b.rand);
    }
    if (a.freshNever != b.freshNever) return b.freshNever.compareTo(a.freshNever);
    if (a.recentlyDrawn != b.recentlyDrawn) {
      return a.recentlyDrawn.compareTo(b.recentlyDrawn);
    }
    if (a.sortCount != b.sortCount) return a.sortCount.compareTo(b.sortCount);
    final da = a.daysSince.floor();
    final db = b.daysSince.floor();
    if (da != db) return db.compareTo(da);
    return a.rand.compareTo(b.rand);
  });

  final selected = <WordItem>[];
  var i = 0;
  while (selected.length < n && i < ranked.length) {
    final sc = ranked[i].sortCount;
    final fresh = ranked[i].freshNever;
    final recentFlag = ranked[i].recentlyDrawn;
    final dayBucket = ranked[i].daysSince.floor();
    var j = i;
    while (j < ranked.length &&
        ranked[j].sortCount == sc &&
        ranked[j].freshNever == fresh &&
        ranked[j].recentlyDrawn == recentFlag &&
        ranked[j].daysSince.floor() == dayBucket) {
      j++;
    }
    final bucket = ranked.sublist(i, j);
    for (var k = bucket.length - 1; k > 0; k--) {
      final t = rand.nextInt(k + 1);
      final tmp = bucket[k];
      bucket[k] = bucket[t];
      bucket[t] = tmp;
    }
    for (final item in bucket) {
      if (selected.length >= n) break;
      selected.add(item.word);
    }
    i = j;
  }
  return selected;
}

List<String> rememberQuizWords(List<WordItem> words, List<String> prev) {
  final keys = words
      .map((w) => w.key)
      .where((k) => k.isNotEmpty)
      .toList();
  if (keys.isEmpty) return prev;
  final next = [...keys, ...prev.where((k) => !keys.contains(k))];
  if (next.length > quizRecentLimit) {
    return next.sublist(0, quizRecentLimit);
  }
  return next;
}

class _Ranked {
  _Ranked({
    required this.word,
    required this.freshNever,
    required this.sortCount,
    required this.daysSince,
    required this.recentlyDrawn,
    required this.wrongCount,
    required this.lastWrongAt,
    required this.rand,
  });

  final WordItem word;
  final int freshNever;
  final int sortCount;
  final double daysSince;
  final int recentlyDrawn;
  final int wrongCount;
  final int lastWrongAt;
  final double rand;
}
