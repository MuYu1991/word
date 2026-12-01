import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// 有道词典发音（与 UniApp `youdaoAudioUrl` 一致，type=2 美式）
String youdaoAudioUrl(String word, {int type = 2}) {
  final key = word.trim().toLowerCase();
  if (key.isEmpty) return '';
  return 'https://dict.youdao.com/dictvoice?audio=${Uri.encodeQueryComponent(key)}&type=$type';
}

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

/// 同源代理 `/api/tts`（与 test.html 一致，绕过网页 CORS/防盗链）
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

  Future<void> playWord(String word) async {
    final key = word.trim().toLowerCase();
    if (key.isEmpty) return;
    await playUrl(youdaoAudioUrl(key), playKey: key);
  }

  /// 播放任意音频链接（例句/词典音标等，不落本地文件）
  Future<void> playUrl(String url, {String playKey = ''}) async {
    final src = url.trim();
    if (src.isEmpty || !src.startsWith('http')) return;
    final key = (playKey.trim().isNotEmpty ? playKey.trim() : src).toLowerCase();
    try {
      await _player.stop();
      _playingWord = key;
      notifyListeners();
      await _player.play(UrlSource(src));
    } catch (_) {
      _playingWord = '';
      notifyListeners();
      rethrow;
    }
  }

  /// 例句 TTS：参考 test.html 的两项方案——先同源代理，失败再直连上游。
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

    final proxy = baiduTtsProxyUrl(apiBase, sentence, lan: lan, spd: spd);
    if (proxy.isNotEmpty) {
      // 加时间戳避免缓存坏响应（与 test.html 一致）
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

    final upstream = baiduTtsUpstreamUrl(sentence, lan: lan, spd: spd);
    if (upstream.isEmpty) return;
    await playUrl(upstream, playKey: key);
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
