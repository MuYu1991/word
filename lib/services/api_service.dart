import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const defaultBase = 'https://word.studycert.cn';
  static const _storageKey = 'word_api_base';

  /// 暂无登录：错词本 / 打卡固定记到 userId=1
  static const defaultUserId = 1;

  String _base = defaultBase;

  String get base => _base;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);
    if (saved != null && saved.trim().isNotEmpty) {
      _base = saved.trim().replaceAll(RegExp(r'/$'), '');
    }
  }

  Future<String> setBase(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final v = url.trim().replaceAll(RegExp(r'/$'), '');
    if (v.isEmpty) {
      await prefs.remove(_storageKey);
      _base = defaultBase;
      return _base;
    }
    await prefs.setString(_storageKey, v);
    _base = v;
    return _base;
  }

  Future<dynamic> _request(
    String path, {
    String method = 'GET',
    Object? body,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final uri = Uri.parse('$_base$path');
    final headers = {'Content-Type': 'application/json'};
    late http.Response res;
    if (method == 'GET') {
      res = await http.get(uri, headers: headers).timeout(timeout);
    } else if (method == 'POST') {
      res = await http
          .post(uri, headers: headers, body: body == null ? null : jsonEncode(body))
          .timeout(timeout);
    } else {
      throw Exception('Unsupported method $method');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      Object? parsedError;
      try {
        final err = jsonDecode(res.body);
        if (err is Map && err['error'] != null) {
          parsedError = err['error'];
        }
      } catch (_) {}
      if (parsedError != null) {
        throw Exception('$parsedError');
      }
      throw Exception('HTTP ${res.statusCode}');
    }
    if (res.body.isEmpty) return null;
    return jsonDecode(res.body);
  }

  Future<dynamic> fetchRemoteData() => _request('/api/data');

  Future<dynamic> saveRemoteData(Object payload) =>
      _request('/api/save', method: 'POST', body: payload);

  Future<Map<String, dynamic>> fetchWrongBook({
    int userId = defaultUserId,
  }) async {
    final data = await _request('/api/wrong?userId=$userId');
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'userId': userId, 'wrongWords': {}, 'wrongHistory': {}};
  }

  Future<dynamic> saveWrongBook({
    int userId = defaultUserId,
    required Map<String, dynamic> wrongWords,
    required Map<String, dynamic> wrongHistory,
  }) =>
      _request(
        '/api/wrong',
        method: 'POST',
        body: {
          'userId': userId,
          'wrongWords': wrongWords,
          'wrongHistory': wrongHistory,
        },
      );

  Future<Map<String, dynamic>> fetchCheckIns({
    int userId = defaultUserId,
  }) async {
    final data = await _request('/api/checkin?userId=$userId');
    if (data is Map) return Map<String, dynamic>.from(data);
    return {
      'userId': userId,
      'days': <String>[],
      'todayChecked': false,
      'streak': 0,
    };
  }

  Future<Map<String, dynamic>> markCheckIn({
    int userId = defaultUserId,
    String? day,
    int? checkedAt,
  }) async {
    final data = await _request(
      '/api/checkin',
      method: 'POST',
      body: {
        'userId': userId,
        if (day != null) 'day': day,
        if (checkedAt != null) 'checkedAt': checkedAt,
      },
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'ok': true, 'userId': userId, 'days': <String>[]};
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    final data = await _request(
      '/api/login',
      method: 'POST',
      body: {
        'username': username.trim(),
        'password': password,
      },
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    throw Exception('登录失败');
  }

  Future<Map<String, dynamic>> fetchUser({
    int userId = defaultUserId,
  }) async {
    final data = await _request('/api/user?userId=$userId');
    if (data is Map) return Map<String, dynamic>.from(data);
    return {
      'userId': userId,
      'nickname': 'MU',
      'avatar': 'assets/img/user.png',
    };
  }

  Future<Map<String, dynamic>> updateProfile({
    required int userId,
    String? username,
    String? nickname,
    String? avatar,
  }) async {
    final data = await _request(
      '/api/user',
      method: 'POST',
      body: {
        'userId': userId,
        if (username != null) 'username': username,
        if (nickname != null) 'nickname': nickname,
        if (avatar != null) 'avatar': avatar,
      },
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    throw Exception('保存资料失败');
  }

  /// 上传头像到服务器（跨端共用同一 URL）
  Future<Map<String, dynamic>> uploadAvatar({
    required int userId,
    required List<int> bytes,
    String mime = 'image/jpeg',
  }) async {
    final b64 = base64Encode(bytes);
    final data = await _request(
      '/api/user/avatar',
      method: 'POST',
      body: {
        'userId': userId,
        'imageBase64': b64,
        'mime': mime,
      },
      timeout: const Duration(seconds: 45),
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    throw Exception('上传头像失败');
  }

  /// 把库里的相对头像路径拼成可访问 URL（优先走 /api/user/avatar，不依赖静态 /upload）
  String resolveAvatarUrl(String avatar, {int? userId}) {
    var a = avatar.trim();
    if (a.isEmpty) return a;
    if (a.startsWith('http://') || a.startsWith('https://')) {
      // 若已是本站 /upload/avatars，仍改走 API，避免静态目录未挂载
      final uri = Uri.tryParse(a);
      if (uri != null &&
          (uri.path.contains('/upload/avatars/') ||
              uri.path.contains('/avatars/'))) {
        a = uri.path + (uri.hasQuery ? '?${uri.query}' : '');
      } else {
        return a;
      }
    }
    // 旧路径兼容
    if (a.startsWith('/avatars/')) a = '/upload$a';
    if (a.startsWith('avatars/')) a = '/upload/$a';
    if (a.startsWith('upload/avatars/')) a = '/$a';

    final pathOnly = a.split('?').first;
    final fileName = pathOnly.split('/').last;
    final idMatch = RegExp(r'^(\d+)\.(jpg|jpeg|png|webp)$', caseSensitive: false)
        .firstMatch(fileName);
    final id = idMatch?.group(1) ??
        (userId != null && userId > 0 ? '$userId' : '');
    if (id.isNotEmpty &&
        (pathOnly.contains('/avatars/') || pathOnly.contains('/upload/avatars/'))) {
      final q = Uri.splitQueryString(a.contains('?') ? a.split('?').last : '');
      final t = (q['t'] ?? '').trim();
      final tPart = t.isNotEmpty ? '&t=$t' : '';
      return '$_base/api/user/avatar?userId=$id$tPart';
    }
    if (a.startsWith('/')) return '$_base$a';
    return a;
  }

  Future<Map<String, dynamic>> changePassword({
    required int userId,
    required String oldPassword,
    required String newPassword,
  }) async {
    final data = await _request(
      '/api/user/password',
      method: 'POST',
      body: {
        'userId': userId,
        'oldPassword': oldPassword,
        'newPassword': newPassword,
      },
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    throw Exception('修改密码失败');
  }

  Future<Map<String, dynamic>> fetchBlockedWords({
    int userId = defaultUserId,
    bool includeExpired = false,
  }) async {
    final q = includeExpired ? '&all=1' : '';
    final data = await _request('/api/block?userId=$userId$q');
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'userId': userId, 'blocked': {}, 'activeCount': 0};
  }

  Future<Map<String, dynamic>> blockWord({
    int userId = defaultUserId,
    required String word,
    int days = 7,
  }) async {
    final data = await _request(
      '/api/block',
      method: 'POST',
      body: {'userId': userId, 'word': word, 'days': days, 'action': 'block'},
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'ok': true};
  }

  Future<Map<String, dynamic>> unblockWord({
    int userId = defaultUserId,
    required String word,
  }) async {
    final data = await _request(
      '/api/block',
      method: 'POST',
      body: {'userId': userId, 'word': word, 'action': 'unblock'},
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return {'ok': true};
  }

  Future<Map<String, dynamic>?> lookupWord(String word) async {
    final data = await _request(
      '/api/lookup?q=${Uri.encodeQueryComponent(word)}',
      timeout: const Duration(seconds: 45),
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  /// 仅入库 + 服务端异步富化（不等待三方翻译/词典）
  Future<Map<String, dynamic>?> addWordsRemote(
    List<String> words, {
    bool enqueue = true,
  }) async {
    final list = words.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (list.isEmpty) return null;
    final body = list.length == 1
        ? {'word': list.first, 'enqueue': enqueue}
        : {'words': list, 'enqueue': enqueue};
    final data = await _request(
      '/api/words',
      method: 'POST',
      body: body,
      timeout: const Duration(seconds: 30),
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  /// 服务端练习选题（权威排除屏蔽词）
  Future<Map<String, dynamic>?> pickQuizRemote({
    required int count,
    bool wrongOnly = false,
    List<String> recentKeys = const [],
    int userId = defaultUserId,
  }) async {
    final data = await _request(
      '/api/quiz',
      method: 'POST',
      body: {
        'userId': userId,
        'count': count,
        'wrongOnly': wrongOnly,
        'recentKeys': recentKeys,
      },
      timeout: const Duration(seconds: 30),
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  /// 服务端例句（Free Dictionary + Tatoeba，MySQL 缓存，10 天刷新）
  Future<Map<String, dynamic>?> fetchExamples(
    String word, {
    bool force = false,
  }) async {
    final q = Uri.encodeQueryComponent(word);
    final forceQ = force ? '&force=1' : '';
    final data = await _request(
      '/api/examples?q=$q$forceQ',
      timeout: const Duration(seconds: 45),
    );
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>?> fetchWordAudio(String word) async {
    final data = await _request('/api/audio?q=${Uri.encodeQueryComponent(word)}');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<bool> healthCheck() async {
    try {
      await _request('/api/health', timeout: const Duration(seconds: 8));
      return true;
    } catch (_) {
      return false;
    }
  }
}
