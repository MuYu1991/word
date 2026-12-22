/// 与网页练习对齐的题型模式 / 出题分配
library;

const kPracticeTypeModes = <({String id, String title, String desc})>[
  (id: 'spell', title: '拼写', desc: '看中文，写英文'),
  (id: 'listen', title: '听写', desc: '听发音，写英文'),
  (id: 'en2zh', title: '英选中', desc: '看英文，选中文'),
  (id: 'zh2en', title: '中选英', desc: '看中文，选英文'),
];

List<String> practiceTypesForMode(String mode) {
  switch (mode) {
    case 'listen':
      return const ['listen'];
    case 'en2zh':
      return const ['en2zh'];
    case 'zh2en':
      return const ['zh2en'];
    case 'spell':
    default:
      return const ['spell'];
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
