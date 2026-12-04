import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// 百度翻译 gettts 上游（非官方；app 内可直连）
String baiduTtsUpstreamUrl(
  String text, {
  String lan = 'uk',
  int spd = 3,
}) {
  final t = text.trim();
  if (t.isEmpty) return '';
  return Uri.https('fanyi.baidu.com', '/gettts', {
    'lan': lan,
    'text': t,
    'spd': '$spd',
  }).toString();
}

/// 同源代理 `/api/tts`（单词 / 例句统一走这套）
String baiduTtsProxyUrl(
  String apiBase,
  String text, {
  String lan = 'uk',
  int spd = 3,
}) {
  final t = text.trim();
  final base = apiBase.trim().replaceAll(RegExp(r'/$'), '');
  if (t.isEmpty || base.isEmpty) return '';
  final u = Uri.parse('$base/api/tts').replace(queryParameters: {
    'text': t,
    'lan': lan,
    'spd': '$spd',
  });
  return u.toString();
}

class AudioService extends ChangeNotifier {
  AudioService() {
    _player = AudioPlayer();
    _player.setReleaseMode(ReleaseMode.stop);
    _player.onPlayerComplete.listen((_) {
      _playingWord = '';
      notifyListeners();
    });
    _player.onPlayerStateChanged.listen((state) {
      if (state == PlayerState.stopped || state == PlayerState.completed) {
        if (_playingWord.isNotEmpty) {
          _playingWord = '';
          notifyListeners();
        }
      }
    });
  }

  late final AudioPlayer _player;
  String _playingWord = '';

  String get playingWord => _playingWord;

  bool isPlaying(String word) {
    final key = word.trim().toLowerCase();
    return key.isNotEmpty && _playingWord == key;
  }

  /// 例句播放动画用的统一 key（与 SpeakIcon.word 对齐）
  static String examplePlayKey(String sentence) =>
      'ex:${sentence.trim().toLowerCase()}';

  Future<Uint8List> _downloadAudio(String url) async {
    final res = await http
        .get(
          Uri.parse(url),
          headers: const {
            'Accept': 'audio/mpeg,audio/*,*/*;q=0.8',
            'User-Agent': 'Mozilla/5.0 WordApp/1.0',
          },
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final bytes = res.bodyBytes;
    if (bytes.length < 64) {
      throw Exception('音频为空');
    }
    // 排除 JSON / HTML 错误页
    final head = String.fromCharCodes(
      bytes.take(24),
    ).trimLeft().toLowerCase();
    if (head.startsWith('{') ||
        head.startsWith('<') ||
        head.startsWith('[')) {
      throw Exception('非音频响应');
    }
    return bytes;
  }

  /// 播放任意音频链接：先下载再 BytesSource（比 UrlSource 更稳）
  Future<void> playUrl(String url, {String playKey = ''}) async {
    final src = url.trim();
    if (src.isEmpty || !src.startsWith('http')) return;
    final key =
        (playKey.trim().isNotEmpty ? playKey.trim() : src).toLowerCase();
    try {
      await _player.stop();
      _playingWord = key;
      notifyListeners();
      try {
        final bytes = await _downloadAudio(src);
        await _player.play(BytesSource(bytes, mimeType: 'audio/mpeg'));
      } catch (_) {
        // 回退直链播放
        await _player.play(UrlSource(src));
      }
    } catch (_) {
      _playingWord = '';
      notifyListeners();
      rethrow;
    }
  }

  /// 百度 TTS：先同源代理，失败再直连上游（单词/例句共用）
  Future<void> playBaiduTts(
    String text, {
    String apiBase = '',
    String lan = 'uk',
    int spd = 3,
    String playKey = '',
  }) async {
    final content = text.trim();
    if (content.isEmpty) return;
    final key = playKey.trim().isNotEmpty
        ? playKey.trim().toLowerCase()
        : content.toLowerCase();

    final proxy = baiduTtsProxyUrl(apiBase, content, lan: lan, spd: spd);
    if (proxy.isNotEmpty) {
      final bust = DateTime.now().millisecondsSinceEpoch;
      final playUrlProxy =
          proxy.contains('?') ? '$proxy&_=$bust' : '$proxy?_=$bust';
      try {
        await playUrl(playUrlProxy, playKey: key);
        return;
      } catch (_) {
        // fall through to upstream
      }
    }

    final upstream = baiduTtsUpstreamUrl(content, lan: lan, spd: spd);
    if (upstream.isEmpty) return;
    await playUrl(upstream, playKey: key);
  }

  /// 单词发音：与例句同一套百度 TTS
  Future<void> playWord(
    String word, {
    String apiBase = '',
    String lan = 'uk',
    int spd = 3,
  }) async {
    final key = word.trim().toLowerCase();
    if (key.isEmpty) return;
    await playBaiduTts(
      key,
      apiBase: apiBase,
      lan: lan,
      spd: spd,
      playKey: key,
    );
  }

  /// 例句 TTS：与单词同一套百度 TTS
  Future<void> playSentence(
    String text, {
    String apiBase = '',
    String lan = 'uk',
    int spd = 3,
    String playKey = '',
  }) async {
    final sentence = text.trim();
    if (sentence.isEmpty) return;
    final key = playKey.trim().isNotEmpty
        ? playKey.trim().toLowerCase()
        : examplePlayKey(sentence);
    await playBaiduTts(
      sentence,
      apiBase: apiBase,
      lan: lan,
      spd: spd,
      playKey: key,
    );
  }

  Future<void> stop() async {
    _playingWord = '';
    notifyListeners();
    try {
      await _player.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _playingWord = '';
    _player.dispose();
    super.dispose();
  }
}
