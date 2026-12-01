import '../models/word.dart';

List<LetterCategory> normalizeCategories(dynamic raw) {
  if (raw is! List) return [];
  final cats = <LetterCategory>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final cat = LetterCategory.fromJson(Map<String, dynamic>.from(item));
    if (cat.letter.isEmpty) continue;
    final words = [...cat.words]
      ..sort((a, b) => a.word.toLowerCase().compareTo(b.word.toLowerCase()));
    cats.add(cat.copyWith(words: words));
  }
  cats.sort((a, b) => a.letter.compareTo(b.letter));
  return cats;
}

Map<String, WrongMeta> normalizeWrongMap(dynamic raw) {
  final out = <String, WrongMeta>{};
  if (raw is! Map) return out;
  raw.forEach((k, v) {
    final key = '$k'.trim().toLowerCase();
    if (key.isEmpty || v is! Map) return;
    final meta = WrongMeta.fromJson(Map<String, dynamic>.from(v));
    if (meta.wrongCount > 0) out[key] = meta;
  });
  return out;
}

({
  List<LetterCategory> categories,
  Map<String, dynamic> dailyStats,
  Map<String, WrongMeta> wrongWords,
}) unwrapPayload(dynamic payload) {
  if (payload is List) {
    return (
      categories: normalizeCategories(payload),
      dailyStats: <String, dynamic>{},
      wrongWords: <String, WrongMeta>{},
    );
  }
  if (payload is Map) {
    final map = Map<String, dynamic>.from(payload);
    return (
      categories: normalizeCategories(map['categories'] ?? map['data']),
      dailyStats: Map<String, dynamic>.from(
        (map['dailyStats'] is Map) ? map['dailyStats'] as Map : {},
      ),
      wrongWords: normalizeWrongMap(map['wrongWords']),
    );
  }
  return (
    categories: <LetterCategory>[],
    dailyStats: <String, dynamic>{},
    wrongWords: <String, WrongMeta>{},
  );
}

/// [input] 支持 DateTime / 毫秒时间戳；空则用现在（对齐 UniApp dayKey）
String dayKey([Object? input]) {
  final DateTime d;
  if (input is DateTime) {
    d = input;
  } else if (input is int && input > 0) {
    d = DateTime.fromMillisecondsSinceEpoch(input);
  } else if (input is num && input > 0) {
    d = DateTime.fromMillisecondsSinceEpoch(input.toInt());
  } else {
    d = DateTime.now();
  }
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

String normalizeAnswer(String s) {
  return s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
