import 'package:flutter_test/flutter_test.dart';
import 'package:word_flutter/services/quiz_picker.dart';
import 'package:word_flutter/models/word.dart';

void main() {
  test('pickQuizWords demotes recently drawn never word', () {
    final pool = [
      WordItem(word: 'god', practiceCount: 0, createdAt: 1),
      WordItem(word: 'about', practiceCount: 2, createdAt: 1),
      WordItem(word: 'book', practiceCount: 1, createdAt: 1),
    ];
    final first = pickQuizWords(
      pool: pool,
      count: 2,
      recentKeys: const [],
    );
    expect(first.first.word.toLowerCase(), 'god');

    final second = pickQuizWords(
      pool: pool,
      count: 2,
      recentKeys: const ['god'],
    );
    expect(second.first.word.toLowerCase(), isNot('god'));
  });
}
