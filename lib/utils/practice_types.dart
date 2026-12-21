/// 与网页练习对齐的题型模式 / 出题分配
library;

const kPracticeTypeModes = <({String id, String title, String desc})>[
  (id: 'all', title: '综合', desc: '拼写、听写、选择轮换'),
  (id: 'spell', title: '拼写', desc: '看中文，写英文'),
  (id: 'listen', title: '听写', desc: '听发音，写英文'),
  (id: 'choice', title: '选择', desc: '英选中 / 中选英'),
];

List<String> practiceTypesForMode(String mode) {
  switch (mode) {
    case 'spell':
      return const ['spell'];
    case 'listen':
      return const ['listen'];
    case 'choice':
      return const ['en2zh', 'zh2en'];
    case 'all':
    default:
      return const ['spell', 'listen', 'en2zh', 'zh2en'];
  }
}

String practiceModeLabel(String mode) {
  for (final m in kPracticeTypeModes) {
    if (m.id == mode) return m.title;
  }
  return '练习';
}

String practiceQTypeLabel(String qType) {
  switch (qType) {
    case 'spell':
      return '释义拼写';
    case 'listen':
      return '听音拼写';
    case 'en2zh':
      return '英选中';
    case 'zh2en':
      return '中选英';
    default:
      return '练习';
  }
}

/// 按所选模式内题型顺序轮换；缺释义/单词时降级到已选范围内
List<String> assignPracticeQuestionTypes({
  required int count,
  required String mode,
  required List<bool> hasMeaning,
  required List<bool> hasWord,
}) {
  final selected = practiceTypesForMode(mode);
  if (selected.isEmpty || count <= 0) {
    return List.filled(count.clamp(0, 9999), 'spell');
  }
  final fallbackWrite = selected.contains('listen') ? 'listen' : 'spell';
  final fallbackSpell = selected.contains('spell') ? 'spell' : fallbackWrite;
  final out = <String>[];
  for (var i = 0; i < count; i++) {
    var q = selected[i % selected.length];
    final meaning = i < hasMeaning.length ? hasMeaning[i] : true;
    final word = i < hasWord.length ? hasWord[i] : true;
    if ((q == 'en2zh' || q == 'zh2en') && !meaning) {
      q = (selected.contains('spell') || selected.contains('listen'))
          ? fallbackSpell
          : selected.first;
    }
    if (q == 'listen' && !word) {
      q = selected.contains('spell') ? 'spell' : selected.first;
    }
    out.add(q);
  }
  return out;
}

bool practiceIsSpellLike(String qType) =>
    qType == 'spell' || qType == 'listen';

bool practiceIsChoice(String qType) =>
    qType == 'en2zh' || qType == 'zh2en';
