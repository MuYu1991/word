class WordItem {
  WordItem({
    required this.word,
    this.phonetic = '',
    this.pos = '',
    this.meaning = '',
    this.audio = '',
    this.practiceCount = 0,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  final String word;
  final String phonetic;
  final String pos;
  final String meaning;
  final String audio;
  final int practiceCount;
  final int createdAt;
  final int updatedAt;

  String get key => word.trim().toLowerCase();

  WordItem copyWith({
    String? word,
    String? phonetic,
    String? pos,
    String? meaning,
    String? audio,
    int? practiceCount,
    int? createdAt,
    int? updatedAt,
  }) {
    return WordItem(
      word: word ?? this.word,
      phonetic: phonetic ?? this.phonetic,
      pos: pos ?? this.pos,
      meaning: meaning ?? this.meaning,
      audio: audio ?? this.audio,
      practiceCount: practiceCount ?? this.practiceCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory WordItem.fromJson(Map<String, dynamic> json) {
    return WordItem(
      word: '${json['word'] ?? ''}'.trim(),
      phonetic: '${json['phonetic'] ?? ''}',
      pos: '${json['pos'] ?? ''}',
      meaning: '${json['meaning'] ?? json['definition'] ?? ''}',
      audio: '${json['audio'] ?? ''}',
      practiceCount: _asInt(json['practiceCount']),
      createdAt: _asInt(json['createdAt']),
      updatedAt: _asInt(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'word': word,
        'phonetic': phonetic,
        'pos': pos,
        'meaning': meaning,
        'audio': audio,
        'practiceCount': practiceCount,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  static int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
}

class LetterCategory {
  LetterCategory({required this.letter, required this.words});

  final String letter;
  final List<WordItem> words;

  LetterCategory copyWith({String? letter, List<WordItem>? words}) {
    return LetterCategory(
      letter: letter ?? this.letter,
      words: words ?? this.words,
    );
  }

  factory LetterCategory.fromJson(Map<String, dynamic> json) {
    final words = (json['words'] as List? ?? [])
        .whereType<Map>()
        .map((e) => WordItem.fromJson(Map<String, dynamic>.from(e)))
        .where((w) => w.word.isNotEmpty)
        .toList();
    return LetterCategory(
      letter: '${json['letter'] ?? ''}'.toUpperCase(),
      words: words,
    );
  }

  Map<String, dynamic> toJson() => {
        'letter': letter,
        'words': words.map((w) => w.toJson()).toList(),
      };
}

class WrongMeta {
  WrongMeta({
    this.wrongCount = 0,
    this.correctStreak = 0,
    this.lastWrongAt = 0,
    this.lastRightAt = 0,
  });

  final int wrongCount;
  final int correctStreak;
  final int lastWrongAt;
  final int lastRightAt;

  WrongMeta copyWith({
    int? wrongCount,
    int? correctStreak,
    int? lastWrongAt,
    int? lastRightAt,
  }) {
    return WrongMeta(
      wrongCount: wrongCount ?? this.wrongCount,
      correctStreak: correctStreak ?? this.correctStreak,
      lastWrongAt: lastWrongAt ?? this.lastWrongAt,
      lastRightAt: lastRightAt ?? this.lastRightAt,
    );
  }

  factory WrongMeta.fromJson(Map<String, dynamic> json) {
    return WrongMeta(
      wrongCount: WordItem._asInt(json['wrongCount']),
      correctStreak: WordItem._asInt(json['correctStreak']),
      lastWrongAt: WordItem._asInt(json['lastWrongAt']),
      lastRightAt: WordItem._asInt(json['lastRightAt']),
    );
  }

  Map<String, dynamic> toJson() => {
        'wrongCount': wrongCount,
        'correctStreak': correctStreak,
        'lastWrongAt': lastWrongAt,
        'lastRightAt': lastRightAt,
      };
}
