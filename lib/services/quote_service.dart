import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../utils/quotes.dart';

/// 各页顶部文案槽位（各自独立请求，互不影响）
abstract final class QuoteSlots {
  static const vocab = 'vocab';
  static const practice = 'practice';
  static const mine = 'mine';
}

/// 公开接口：一言 https://v1.hitokoto.cn （无需鉴权）
class QuoteService extends ChangeNotifier {
  QuoteService({this.maxLength = 15});

  final int maxLength;

  final Map<String, String> _texts = {
    QuoteSlots.vocab: fallbackQuotes[0],
    QuoteSlots.practice: fallbackQuotes[1],
    QuoteSlots.mine: fallbackQuotes[2],
  };

  bool _loading = false;

  bool get loading => _loading;

  /// 兼容旧调用；默认词库槽
  String get text => textOf(QuoteSlots.vocab);

  String textOf(String slot) =>
      _texts[slot] ?? dailyQuote(seed: slot.hashCode);

  /// 各页分类略作区分，降低撞车概率
  static List<String> _categoriesFor(String slot) {
    return switch (slot) {
      QuoteSlots.vocab => ['i'], // 诗词
      QuoteSlots.practice => ['k', 'd'], // 哲学 / 文学
      QuoteSlots.mine => ['d', 'e'], // 文学 / 原创
      _ => ['i', 'd', 'k'],
    };
  }

  Future<void> refresh(String slot, {int? maxLength}) async {
    _loading = true;
    final limit = maxLength ?? this.maxLength;
    const maxRetry = 3;
    try {
      for (var attempt = 0; attempt <= maxRetry; attempt++) {
        try {
          final raw = await fetchHitokoto(
            categories: _categoriesFor(slot),
            maxLength: limit,
          );
          if (raw != null && raw.isNotEmpty) {
            _texts[slot] = raw;
            return;
          }
        } catch (_) {
          if (attempt >= maxRetry) {
            _texts[slot] = dailyQuote(seed: slot.hashCode + attempt);
            return;
          }
        }
      }
      _texts[slot] = dailyQuote(seed: slot.hashCode);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() async {
    await Future.wait([
      refresh(QuoteSlots.vocab),
      refresh(QuoteSlots.practice),
      refresh(QuoteSlots.mine),
    ]);
  }

  /// 打卡成功等一次性励志文案（稍长）
  static Future<String> fetchMotivational({int maxLength = 40}) async {
    try {
      final raw = await fetchHitokoto(
        categories: const ['d', 'k', 'i', 'e'],
        maxLength: maxLength,
      );
      if (raw != null && raw.isNotEmpty) return raw;
    } catch (_) {}
    return dailyQuote(seed: DateTime.now().millisecond);
  }

  /// 公共一言接口
  static Future<String?> fetchHitokoto({
    List<String> categories = const ['i'],
    int maxLength = 30,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    // 多分类：?c=d&c=k —— Uri.queryParameters 只保留一个，需手拼
    final catQs =
        categories.map((c) => 'c=${Uri.encodeQueryComponent(c)}').join('&');
    final uri = Uri.parse(
      'https://v1.hitokoto.cn/?$catQs&max_length=$maxLength',
    );

    final res = await http.get(uri).timeout(timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final data = jsonDecode(res.body);
    final raw = data is Map ? '${data['hitokoto'] ?? ''}'.trim() : '';
    if (raw.isEmpty) return null;
    if (raw.runes.length > maxLength) return null;
    return raw;
  }
}
