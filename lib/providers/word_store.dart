import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/word.dart';
import '../services/api_service.dart';
import '../services/avatar_service.dart';
import '../services/quiz_picker.dart';
import '../utils/normalize.dart';

const _dataKey = 'word_categories_v1';
const _wrongKey = 'word_wrong_book_v1';
const _wrongHistoryKey = 'word_wrong_history_v1';
const _quizRecentKey = 'word_quiz_recent_v1';
const _dailyStatsKey = 'word_daily_stats_v1';
const _deletedKey = 'word_deleted_v1';
const _checkInSuccessShownKey = 'word_checkin_success_shown_v1';
const _checkInRemindShownKey = 'word_checkin_remind_shown_v1';
const _authSessionKey = 'word_auth_session_v1';
const _practiceRoundKey = 'word_practice_round_v1';
/// 错词本：连续答对这么多次才移出 
const wrongClearStreak = 5;

/// 已在屏蔽词中的错词：连对次数更少即可移出（便于清错词本）
const wrongClearStreakBlocked = 2;

/// 高频错词：累计打错次数阈值（与网页 practiceWrongHotMin 一致）
const wrongHotMin = 3;

class WordStore extends ChangeNotifier {
  WordStore(this.api);

  final ApiService api;

  /// 当前登录用户；未登录为 0
  int userId = 0;

  /// 兼容旧调用名：错词本 / 打卡 / 屏蔽所用 userId
  int get wrongUserId => userId;

  bool get loggedIn => userId > 0 && (authToken?.isNotEmpty ?? false);

  List<LetterCategory> categories = [];
  Map<String, WrongMeta> wrongMap = {};
  Map<String, Map<String, dynamic>> wrongHistory = {};
  Map<String, dynamic> dailyStats = {};
  Map<String, int> deletedMap = {};
  List<String> quizRecent = [];
  /// 服务器打卡日，不落本地
  final Set<String> checkInDays = {};
  /// 屏蔽词：word -> {days, blockedAt, unblockAt, active}
  Map<String, Map<String, dynamic>> blockedMap = {};
  Map<String, dynamic> user = {
    'userId': 0,
    'nickname': '',
    'avatar': 'assets/img/user.png',
  };
  String? authToken;
  String _checkInSuccessShownDay = '';
  String _checkInRemindShownDay = '';
  bool ready = false;
  /// 打卡日至少同步过一次（成功或失败），提醒弹窗需等此标志
  bool checkInsReady = false;
  bool syncing = false;
  bool _wrongPushing = false;
  bool _wrongDirty = false;
  bool _checkInPushing = false;
  /// 本轮练习次数/日统计有本地变更，待回合结束再 save
  bool _practicePersistDirty = false;
  /// 本轮需要补打卡（回合结束再请求）
  bool _practiceNeedCheckIn = false;
  String? lastError;

  List<WordItem> get allWords => [
        for (final c in categories) ...c.words,
      ];

  int get totalCount => allWords.length;

  int get wrongCount => wrongMap.length;

  int get blockedActiveCount =>
      blockedMap.values.where((m) => m['active'] == true).length;

  int get blockedExpiredCount {
    final now = DateTime.now().millisecondsSinceEpoch;
    return blockedMap.values.where((m) {
      final u = (m['unblockAt'] as num?)?.toInt() ?? 0;
      return u > 0 && u <= now;
    }).length;
  }

  /// 练习可用词数（排除当前有效屏蔽）
  int get quizPoolCount =>
      allWords.where((w) => !isWordBlocked(w.word)).length;

  /// 错词练习可用数（含屏蔽中的错词，便于清错词本）
  int get wrongQuizPoolCount => wrongMap.keys
      .where((k) => findWord(k) != null)
      .length;

  /// 高频错词可练数（错次 ≥ [wrongHotMin]）
  int get wrongHotQuizPoolCount => wrongMap.entries
      .where((e) => e.value.wrongCount >= wrongHotMin && findWord(e.key) != null)
      .length;

  int get hotWrongCount =>
      wrongMap.values.where((m) => m.wrongCount >= wrongHotMin).length;

  bool isWrongHot(String word) {
    final m = wrongMap[word.trim().toLowerCase()];
    if (m == null) return false;
    return m.wrongCount >= wrongHotMin;
  }

  /// 当前词在错词本中的展示状态（练习页 tag）
  ({int wrongCount, bool hot})? wrongMetaFor(String word) {
    final m = wrongMap[word.trim().toLowerCase()];
    if (m == null || m.wrongCount <= 0) return null;
    return (wrongCount: m.wrongCount, hot: m.wrongCount >= wrongHotMin);
  }

  /// 该错词移出所需连对次数（屏蔽中为 [wrongClearStreakBlocked]）
  int wrongClearNeed(String word) =>
      isWordBlocked(word) ? wrongClearStreakBlocked : wrongClearStreak;

  String get nickname => '${user['nickname'] ?? 'MU'}';

  String get avatarKey {
    final a = '${user['avatar'] ?? ''}'.trim();
    return a.isEmpty ? 'assets/img/user.png' : a;
  }

  String get avatarAsset {
    final a = avatarKey;
    if (a.startsWith('assets/')) return a;
    return 'assets/img/user.png';
  }

  Future<void> init() async {
    await api.load();
    final prefs = await SharedPreferences.getInstance();
    await _restoreSession(prefs);
    final local = prefs.getString(_dataKey);
    if (local != null && local.isNotEmpty) {
      categories = normalizeCategories(jsonDecode(local));
    } else {
      final seed = await rootBundle.loadString('assets/seed-data.json');
      categories = normalizeCategories(jsonDecode(seed));
      await _persistCategories(prefs);
    }
    // 旧版本地错词仅作迁移缓存，正式数据以服务器为准
    wrongMap = normalizeWrongMap(_decodeMap(prefs.getString(_wrongKey)));
    wrongHistory = _decodeWrongHistory(prefs.getString(_wrongHistoryKey));
    dailyStats = Map<String, dynamic>.from(
      _decodeMap(prefs.getString(_dailyStatsKey)) ?? {},
    );
    deletedMap = _decodeIntMap(prefs.getString(_deletedKey));
    quizRecent = _decodeStringList(prefs.getString(_quizRecentKey));
    _checkInSuccessShownDay = prefs.getString(_checkInSuccessShownKey) ?? '';
    _checkInRemindShownDay = prefs.getString(_checkInRemindShownKey) ?? '';
    ready = true;
    notifyListeners();
    // 已登录再后台拉远端，不阻塞首屏
    if (loggedIn) {
      syncFromRemote();
    }
  }

  Future<void> _restoreSession(SharedPreferences prefs) async {
    final raw = prefs.getString(_authSessionKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return;
      final uid = (map['userId'] as num?)?.toInt() ?? 0;
      final token = '${map['token'] ?? ''}'.trim();
      if (uid <= 0 || token.isEmpty) return;
      userId = uid;
      authToken = token;
      final u = map['user'];
      if (u is Map) {
        user = Map<String, dynamic>.from(u);
        user['userId'] = uid;
      } else {
        user = {
          'userId': uid,
          'nickname': 'MU',
          'avatar': 'assets/img/user.png',
        };
      }
    } catch (_) {
      await prefs.remove(_authSessionKey);
    }
  }

  Future<void> _persistSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (!loggedIn) {
      await prefs.remove(_authSessionKey);
      return;
    }
    await prefs.setString(
      _authSessionKey,
      jsonEncode({
        'userId': userId,
        'token': authToken,
        'user': user,
      }),
    );
  }

  Future<void> syncFromRemote() async {
    if (!loggedIn) return;
    if (syncing) return;
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      final remote = await api.fetchRemoteData();
      final unwrapped = unwrapPayload(remote);
      // 词表成员以服务器为准：网页增删后下拉/回前台即可更新总数
      categories = _applyRemoteCategories(categories, unwrapped.categories);
      for (final c in unwrapped.categories) {
        for (final w in c.words) {
          deletedMap.remove(w.key);
        }
      }
      dailyStats = _mergeDailyStats(dailyStats, unwrapped.dailyStats);
      final prefs = await SharedPreferences.getInstance();
      await _persistCategories(prefs);
      await prefs.setString(_dailyStatsKey, jsonEncode(dailyStats));
      await prefs.setString(_quizRecentKey, jsonEncode(quizRecent));
      await prefs.setString(_deletedKey, jsonEncode(deletedMap));

      try {
        await _syncWrongBookFromServer(migrateLocal: true);
      } catch (e) {
        // 错词同步失败不阻断词库刷新
        lastError = '$e';
      }
      try {
        await _syncCheckInsFromServer();
      } catch (e) {
        lastError = '$e';
      }
      try {
        await _syncBlockedFromServer();
      } catch (e) {
        lastError = '$e';
      }
      try {
        final u = await api.fetchUser(userId: wrongUserId);
        if ((u['userId'] as num?)?.toInt() == wrongUserId) {
          user = Map<String, dynamic>.from(u);
          user['userId'] = wrongUserId;
          await _persistSession();
        }
      } catch (_) {}
    } catch (e) {
      lastError = '$e';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final res = await api.login(username: username, password: password);
    final u = res['user'];
    if (u is! Map) {
      throw Exception('登录返回异常');
    }
    final uid = (u['userId'] as num?)?.toInt() ?? 0;
    final token = '${res['token'] ?? ''}'.trim();
    if (uid <= 0 || token.isEmpty) {
      throw Exception('登录失败');
    }
    userId = uid;
    authToken = token;
    user = Map<String, dynamic>.from(u);
    user['userId'] = uid;
    await _persistSession();
    notifyListeners();
    // 登录后拉远端
    unawaited(syncFromRemote());
  }

  Future<void> logout() async {
    userId = 0;
    authToken = null;
    user = {
      'userId': 0,
      'nickname': '',
      'avatar': 'assets/img/user.png',
    };
    checkInDays.clear();
    blockedMap = {};
    checkInsReady = false;
    await _persistSession();
    notifyListeners();
  }

  String get username => '${user['username'] ?? ''}';

  Future<void> updateProfile({
    String? username,
    String? nickname,
    String? avatar,
  }) async {
    if (!loggedIn) throw Exception('未登录');
    final res = await api.updateProfile(
      userId: userId,
      username: username,
      nickname: nickname,
      avatar: avatar,
    );
    final u = res['user'];
    if (u is Map) {
      user = Map<String, dynamic>.from(u);
      user['userId'] = userId;
    }
    await _persistSession();
    notifyListeners();
  }

  /// 相册选图并上传到服务器（安卓 / iOS 同一 URL）。
  /// 返回 true 表示已更新；false 表示用户取消选图。
  Future<bool> uploadAvatarFromGallery() async {
    if (!loggedIn) throw Exception('未登录');
    final avatar = await AvatarService.pickAndUpload(
      userId: userId,
      api: api,
    );
    if (avatar == null) return false;
    // 合并服务端返回，确保带 ?t= 缓存戳
    user = {
      ...user,
      'avatar': avatar,
      'userId': userId,
    };
    await _persistSession();
    notifyListeners();
    return true;
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    if (!loggedIn) throw Exception('未登录');
    await api.changePassword(
      userId: userId,
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
  }

  Future<void> _syncBlockedFromServer() async {
    final remote =
        await api.fetchBlockedWords(userId: wrongUserId, includeExpired: true);
    final raw = remote['blocked'];
    final out = <String, Map<String, dynamic>>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is! Map) return;
        final key = '$k'.trim().toLowerCase();
        if (key.isEmpty) return;
        final m = Map<String, dynamic>.from(v);
        final unblockAt = (m['unblockAt'] as num?)?.toInt() ?? 0;
        final active = unblockAt <= 0 || unblockAt > now;
        out[key] = {
          'word': key,
          'days': (m['days'] as num?)?.toInt() ?? 7,
          'blockedAt': (m['blockedAt'] as num?)?.toInt() ?? 0,
          'unblockAt': unblockAt,
          'active': active,
        };
      });
    }
    blockedMap = out;
  }

  bool isWordBlocked(String word) {
    final key = word.trim().toLowerCase();
    final m = blockedMap[key];
    if (m == null) return false;
    if (m['active'] == true) return true;
    final unblockAt = (m['unblockAt'] as num?)?.toInt() ?? 0;
    return unblockAt > DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> blockWord(String word, {int days = 7}) async {
    final key = word.trim().toLowerCase();
    if (key.isEmpty) return;
    final remote = await api.blockWord(
      userId: wrongUserId,
      word: key,
      days: days,
    );
    await _applyBlockedPayload(remote);
    notifyListeners();
  }

  Future<void> unblockWord(String word) async {
    final key = word.trim().toLowerCase();
    if (key.isEmpty) return;
    final remote = await api.unblockWord(userId: wrongUserId, word: key);
    await _applyBlockedPayload(remote);
    notifyListeners();
  }

  Future<void> _applyBlockedPayload(Map<String, dynamic> remote) async {
    final raw = remote['blocked'];
    if (raw is Map) {
      await _syncBlockedFromServer();
      return;
    }
    // 兜底再拉一次
    await _syncBlockedFromServer();
  }

  Future<void> _syncCheckInsFromServer() async {
    try {
      final remote = await api.fetchCheckIns(userId: wrongUserId);
      final days = <String>{};
      final raw = remote['days'];
      if (raw is List) {
        for (final d in raw) {
          final day = '$d'.trim();
          if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) days.add(day);
        }
      }
      // 服务端 todayChecked 与本地 dayKey 一致时再补一天，避免临界时差漏判
      final today = dayKey();
      if (remote['todayChecked'] == true) {
        days.add(today);
      }
      checkInDays
        ..clear()
        ..addAll(days);
    } finally {
      if (!checkInsReady) {
        checkInsReady = true;
        notifyListeners();
      }
    }
  }

  /// 打开/回前台提醒前调用：确保打卡状态已从服务器刷新
  Future<void> refreshCheckInsForRemind() async {
    try {
      await _syncCheckInsFromServer();
    } catch (_) {
      if (!checkInsReady) {
        checkInsReady = true;
        notifyListeners();
      }
    }
  }

  Future<void> saveToRemote({bool reconcile = true}) async {
    try {
      if (reconcile) {
        try {
          await _reconcileWithRemoteBeforePush();
        } catch (_) {}
      }
      // upsert + removeKeys：避免旧快照整表覆盖冲掉网页批量入库的新词
      await api.saveRemoteData({
        'categories': _omitDeleted(categories).map((c) => c.toJson()).toList(),
        'dailyStats': dailyStats,
        'replace': true,
        'removeKeys': deletedMap.keys.toList(),
      });
    } catch (e) {
      lastError = '$e';
      notifyListeners();
      rethrow;
    }
  }

  /// 推送前对账：吃掉网页增删；仅保留本机刚加、远端还没有的词
  Future<void> _reconcileWithRemoteBeforePush() async {
    final remote = await api.fetchRemoteData();
    final unwrapped = unwrapPayload(remote);
    final localSnap = [
      for (final c in categories) ...c.words,
    ];
    final localMap = {for (final w in localSnap) w.key: w};
    categories = _applyRemoteCategories(categories, unwrapped.categories);
    final appliedKeys = <String>{
      for (final c in categories)
        for (final w in c.words) w.key,
    };
    final now = DateTime.now().millisecondsSinceEpoch;
    final recentExtra = <WordItem>[];
    for (final w in localSnap) {
      if (appliedKeys.contains(w.key)) continue;
      if (deletedMap.containsKey(w.key)) continue;
      final age = now - (w.createdAt > 0 ? w.createdAt : w.updatedAt);
      // 5 分钟内新建的，视为 App 端待同步新词
      if (age >= 0 && age < 5 * 60 * 1000) {
        recentExtra.add(localMap[w.key]!);
      }
    }
    if (recentExtra.isNotEmpty) {
      categories = _groupByLetter([
        for (final c in categories) ...c.words,
        ...recentExtra,
      ]);
    }
    for (final c in unwrapped.categories) {
      for (final w in c.words) {
        deletedMap.remove(w.key);
      }
    }
    dailyStats = _mergeDailyStats(dailyStats, unwrapped.dailyStats);
    final prefs = await SharedPreferences.getInstance();
    await _persistCategories(prefs);
    await prefs.setString(_dailyStatsKey, jsonEncode(dailyStats));
    await prefs.setString(_deletedKey, jsonEncode(deletedMap));
    notifyListeners();
  }

  Future<void> _syncWrongBookFromServer({bool migrateLocal = false}) async {
    final remote = await api.fetchWrongBook(userId: wrongUserId);
    final remoteWrong = normalizeWrongMap(remote['wrongWords']);
    final remoteHist = _normalizeWrongHistoryMap(remote['wrongHistory']);

    final prefs = await SharedPreferences.getInstance();
    final localRaw = prefs.getString(_wrongKey);
    final localHistRaw = prefs.getString(_wrongHistoryKey);
    final hasLegacyLocal =
        (localRaw != null && localRaw.isNotEmpty) ||
        (localHistRaw != null && localHistRaw.isNotEmpty);

    if (migrateLocal && hasLegacyLocal) {
      final localWrong = normalizeWrongMap(_decodeMap(localRaw));
      final localHist = _decodeWrongHistory(localHistRaw);
      wrongMap = _mergeWrong(localWrong, remoteWrong);
      wrongHistory = _mergeWrongHistory(localHist, remoteHist);
      await _pushWrongBook();
    } else {
      wrongMap = remoteWrong;
      wrongHistory = remoteHist;
      if (hasLegacyLocal) await _clearLocalWrongPrefs();
    }
  }

  Future<void> _pushWrongBook() async {
    _wrongDirty = true;
    if (_wrongPushing) return;
    _wrongPushing = true;
    try {
      while (_wrongDirty) {
        _wrongDirty = false;
        await api.saveWrongBook(
          userId: wrongUserId,
          wrongWords: wrongMap.map((k, v) => MapEntry(k, v.toJson())),
          wrongHistory: <String, dynamic>{
            for (final e in wrongHistory.entries)
              e.key: Map<String, dynamic>.from(e.value),
          },
        );
      }
      await _clearLocalWrongPrefs();
    } catch (e) {
      _wrongDirty = true;
      lastError = '$e';
      notifyListeners();
      rethrow;
    } finally {
      _wrongPushing = false;
    }
  }

  /// 开练词单写入本地暂存（对齐网页 sessionStorage）
  Future<void> cachePracticeRoundWords(
    List<WordItem> words, {
    String mode = 'spell',
    bool wrongOnly = false,
    bool hotOnly = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _practiceRoundKey,
        jsonEncode({
          'at': DateTime.now().millisecondsSinceEpoch,
          'mode': mode,
          'wrongOnly': wrongOnly,
          'hotOnly': hotOnly,
          'words': words.map((w) => w.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> clearPracticeRoundCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_practiceRoundKey);
    } catch (_) {}
  }

  /// 回合结束统一入库：打卡 + 错词本 + 词库练习次数（对齐网页）
  Future<void> flushPracticeRoundPersist() async {
    final needCheckIn = _practiceNeedCheckIn;
    final needWrong = _wrongDirty;
    final needSave = _practicePersistDirty;
    if (!needCheckIn && !needWrong && !needSave) {
      await clearPracticeRoundCache();
      return;
    }
    _practiceNeedCheckIn = false;
    _practicePersistDirty = false;
    try {
      if (needCheckIn) {
        try {
          await markCheckInIfNeeded();
        } catch (_) {}
      }
      if (needWrong) {
        await _pushWrongBook();
      }
      if (needSave) {
        final prefs = await SharedPreferences.getInstance();
        await _persistCategories(prefs);
        await prefs.setString(_dailyStatsKey, jsonEncode(dailyStats));
        try {
          await saveToRemote();
        } catch (_) {}
      }
      await clearPracticeRoundCache();
    } catch (e) {
      if (needWrong) _wrongDirty = true;
      if (needSave) _practicePersistDirty = true;
      if (needCheckIn && !isCheckedInToday) _practiceNeedCheckIn = true;
      lastError = '$e';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _clearLocalWrongPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_wrongKey);
    await prefs.remove(_wrongHistoryKey);
  }

  Future<WordItem?> lookupAndAdd(String raw) async {
    final word = raw.trim();
    if (word.isEmpty) return null;
    // 去重不区分大小写；展示保留用户输入大小写（如 China）
    final existing = findWord(word);
    if (existing != null) return existing;

    // 仅入库：三方释义/例句由服务端异步队列补齐，添加不再阻塞
    Map<String, dynamic>? remoteRow;
    try {
      final remote = await api.addWordsRemote([word], enqueue: true);
      final created = remote?['created'];
      final existed = remote?['existed'];
      if (created is List && created.isNotEmpty && created.first is Map) {
        remoteRow = Map<String, dynamic>.from(created.first as Map);
      } else if (existed is List && existed.isNotEmpty && existed.first is Map) {
        remoteRow = Map<String, dynamic>.from(existed.first as Map);
      }
    } catch (_) {}

    final now = DateTime.now().millisecondsSinceEpoch;
    int asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? 0;
    }

    final display = '${remoteRow?['word'] ?? word}'.trim();
    final item = WordItem(
      word: display.isEmpty ? word : display,
      phonetic: '${remoteRow?['phonetic'] ?? ''}',
      pos: '${remoteRow?['pos'] ?? ''}',
      meaning: '${remoteRow?['meaning'] ?? remoteRow?['definition'] ?? ''}',
      audio: '${remoteRow?['audio'] ?? ''}',
      practiceCount: asInt(remoteRow?['practiceCount']),
      createdAt: asInt(remoteRow?['createdAt']) > 0
          ? asInt(remoteRow?['createdAt'])
          : now,
      updatedAt: asInt(remoteRow?['updatedAt']) > 0
          ? asInt(remoteRow?['updatedAt'])
          : now,
    );
    // 已走 /api/words 入库，勿再 replace 整表，避免覆盖异步富化结果
    await addWord(item, syncRemote: false);
    return item;
  }

  Future<void> addWord(WordItem item, {bool syncRemote = true}) async {
    final letter = item.word.isEmpty
        ? '#'
        : item.word[0].toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '#');
    final key = item.key;
    var found = false;
    var isNew = true; // 词库里原先没有才算今日新增
    for (final cat in categories) {
      if (cat.words.any((w) => w.key == key)) {
        isNew = false;
        break;
      }
    }
    categories = categories.map((cat) {
      if (cat.letter != letter) {
        final idx = cat.words.indexWhere((w) => w.key == key);
        if (idx >= 0) {
          found = true;
          final words = [...cat.words];
          // 保留首次创建时间，避免「今日新增」按 createdAt 对不上
          final prev = words[idx];
          words[idx] = item.copyWith(
            createdAt: prev.createdAt > 0 ? prev.createdAt : item.createdAt,
            practiceCount: prev.practiceCount,
          );
          return cat.copyWith(words: words);
        }
        return cat;
      }
      found = true;
      final words = [...cat.words];
      final idx = words.indexWhere((w) => w.key == key);
      if (idx >= 0) {
        final prev = words[idx];
        words[idx] = item.copyWith(
          createdAt: prev.createdAt > 0 ? prev.createdAt : item.createdAt,
          practiceCount: prev.practiceCount,
        );
      } else {
        words.add(item);
      }
      words.sort((a, b) => a.word.toLowerCase().compareTo(b.word.toLowerCase()));
      return cat.copyWith(words: words);
    }).toList();

    if (!found) {
      categories = [
        ...categories,
        LetterCategory(letter: letter == '#' ? 'A' : letter, words: [item]),
      ];
      categories = normalizeCategories(categories.map((c) => c.toJson()).toList());
    }

    if (isNew) {
      deletedMap.remove(key);
      _bumpDailyAdded(item);
    }
    final prefs = await SharedPreferences.getInstance();
    // 必须连同 dailyStats 落盘，否则「今日新增」刷新/重启后丢失
    await _persistAll(prefs);
    await prefs.setString(_deletedKey, jsonEncode(deletedMap));
    notifyListeners();
    if (!syncRemote) return;
    try {
      await saveToRemote();
    } catch (_) {}
  }

  Future<void> updateWord(WordItem item) async {
    final key = item.key;
    final now = DateTime.now().millisecondsSinceEpoch;
    var found = false;
    categories = categories.map((cat) {
      return cat.copyWith(
        words: cat.words.map((w) {
          if (w.key != key) return w;
          found = true;
          return w.copyWith(
            phonetic: item.phonetic,
            pos: item.pos,
            meaning: item.meaning,
            audio: item.audio.isNotEmpty ? item.audio : w.audio,
            updatedAt: now,
            createdAt: w.createdAt > 0 ? w.createdAt : now,
          );
        }).toList(),
      );
    }).toList();
    if (!found) {
      throw StateError('未找到单词「${item.word}」');
    }
    final prefs = await SharedPreferences.getInstance();
    await _persistCategories(prefs);
    notifyListeners();
    // 先落本地再推远端；对账已按 updatedAt 保留本地编辑
    try {
      await saveToRemote();
    } catch (_) {}
  }

  Future<void> deleteWord(String word) async {
    final key = word.trim().toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    deletedMap[key] = now;
    categories = categories
        .map(
          (cat) => cat.copyWith(
            words: cat.words.where((w) => w.key != key).toList(),
          ),
        )
        .where((cat) => cat.words.isNotEmpty)
        .toList();
    wrongMap.remove(key);
    final prefs = await SharedPreferences.getInstance();
    await _persistCategories(prefs);
    await prefs.setString(_dailyStatsKey, jsonEncode(dailyStats));
    await prefs.setString(_deletedKey, jsonEncode(deletedMap));
    notifyListeners();
    try {
      // 删除后不先对账，避免远端旧数据把词合回来
      await saveToRemote(reconcile: false);
    } catch (_) {}
    try {
      await _pushWrongBook();
    } catch (_) {}
  }

  WordItem? findWord(String word) {
    final key = word.trim().toLowerCase();
    for (final w in allWords) {
      if (w.key == key) return w;
    }
    return null;
  }

  /// 服务端练习选题。普通模式排除屏蔽词；错词模式保留屏蔽中的错词以便清本。
  /// [hotOnly] 仅抽高频错词（错次 ≥ [wrongHotMin]），走本地池（与网页一致）。
  Future<List<WordItem>> pickQuiz(
    int count, {
    bool wrongOnly = false,
    bool hotOnly = false,
  }) async {
    if (wrongOnly && hotOnly) {
      return _pickHotWrongQuiz(count);
    }
    try {
      final remote = await api.pickQuizRemote(
        count: count,
        wrongOnly: wrongOnly,
        recentKeys: quizRecent,
        userId: wrongUserId,
      );
      final list = (remote?['words'] as List? ?? [])
          .whereType<Map>()
          .map((e) => WordItem.fromJson(Map<String, dynamic>.from(e)))
          .where((w) => w.word.trim().isNotEmpty)
          .toList();
      // 普通模式再滤屏蔽；错词模式保留屏蔽错词
      final filtered = wrongOnly
          ? list
          : list
              .where((w) => !isWordBlocked(w.word))
              .toList(growable: false);
      final recentRaw = remote?['recentKeys'];
      if (recentRaw is List) {
        quizRecent = recentRaw
            .map((e) => '$e'.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toList();
      } else {
        quizRecent = rememberQuizWords(filtered, quizRecent);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_quizRecentKey, jsonEncode(quizRecent));
      return filtered;
    } catch (_) {
      return _pickQuizLocal(count, wrongOnly: wrongOnly);
    }
  }

  /// 仅高频错词：按错次降序取本地池
  List<WordItem> _pickHotWrongQuiz(int count) {
    final entries = wrongMap.entries
        .where((e) => e.value.wrongCount >= wrongHotMin)
        .toList()
      ..sort((a, b) {
        final c = b.value.wrongCount.compareTo(a.value.wrongCount);
        if (c != 0) return c;
        return b.value.lastWrongAt.compareTo(a.value.lastWrongAt);
      });
    final selected = <WordItem>[];
    for (final e in entries) {
      if (selected.length >= count) break;
      final w = findWord(e.key);
      if (w != null) selected.add(w);
    }
    quizRecent = rememberQuizWords(selected, quizRecent);
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString(_quizRecentKey, jsonEncode(quizRecent));
    });
    return selected;
  }

  List<WordItem> _pickQuizLocal(int count, {bool wrongOnly = false}) {
    // 错词加强：词库全量作底再按错词本筛，含屏蔽词
    final pool = wrongOnly
        ? List<WordItem>.from(allWords)
        : allWords
            .where((w) => !isWordBlocked(w.word))
            .toList(growable: false);
    final selected = pickQuizWords(
      pool: pool,
      count: count,
      recentKeys: quizRecent,
      wrongMap: wrongMap,
      wrongOnly: wrongOnly,
    );
    quizRecent = rememberQuizWords(selected, quizRecent);
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString(_quizRecentKey, jsonEncode(quizRecent));
    });
    return selected;
  }

  /// 本地累加练习次数 / 日统计；不打接口，回合结束再 save + 打卡
  void bumpPractice(String word, {int delta = 1}) {
    final key = word.trim().toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    var found = false;
    categories = categories.map((cat) {
      return cat.copyWith(
        words: cat.words.map((w) {
          if (w.key != key) return w;
          found = true;
          return w.copyWith(
            practiceCount: (w.practiceCount + delta).clamp(0, 1 << 30),
            updatedAt: now,
          );
        }).toList(),
      );
    }).toList();
    _bumpDailyPractice(key);
    if (found) _practicePersistDirty = true;
    if (!isCheckedInToday) _practiceNeedCheckIn = true;
    notifyListeners();
  }

  /// 本地记错；回合结束再推错词本
  void recordWrong(WordItem word) {
    final key = word.key;
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = wrongMap[key];
    wrongMap[key] = WrongMeta(
      wrongCount: (prev?.wrongCount ?? 0) + 1,
      correctStreak: 0,
      lastWrongAt: now,
      lastRightAt: prev?.lastRightAt ?? 0,
    );
    final day = dayKey();
    final dayMap = Map<String, dynamic>.from(wrongHistory[day] ?? {});
    final prevDay = dayMap[key];
    final prevCount = prevDay is Map ? (prevDay['wrongCount'] as num?)?.toInt() ?? 0 : 0;
    dayMap[key] = {
      'word': word.word,
      'phonetic': word.phonetic,
      'meaning': word.meaning,
      'pos': word.pos,
      'wrongCount': prevCount + 1,
      'at': now,
    };
    wrongHistory[day] = dayMap;
    _wrongDirty = true;
    notifyListeners();
  }

  /// 本地记对 / 连对清本；回合结束再推错词本
  void recordCorrectOnWrong(String word) {
    final key = word.trim().toLowerCase();
    final prev = wrongMap[key];
    if (prev == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final streak = prev.correctStreak + 1;
    final need = wrongClearNeed(key);
    if (streak >= need) {
      wrongMap.remove(key);
    } else {
      wrongMap[key] = prev.copyWith(
        correctStreak: streak,
        lastRightAt: now,
      );
    }
    _wrongDirty = true;
    notifyListeners();
  }

  /// UniApp / 服务端日统计里练习词表字段为 `words`（兼容旧 `practicedWords`）
  Map<String, dynamic> _dayPracticeMap(Map? stat) {
    if (stat == null) return {};
    final raw = stat['words'] ?? stat['practicedWords'] ?? stat['practiceWords'];
    if (raw is! Map) return {};
    return Map<String, dynamic>.from(raw);
  }

  List<WordItem> todayPracticeRank() {
    final day = dayKey();
    final stat = dailyStats[day];
    if (stat is! Map) return [];
    final practiced = _dayPracticeMap(stat);
    final entries = <({String key, int count})>[];
    practiced.forEach((k, v) {
      final c = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
      if (c > 0) entries.add((key: k.toString().toLowerCase(), count: c));
    });
    entries.sort((a, b) => b.count.compareTo(a.count));
    return entries.map((e) {
      final w = findWord(e.key);
      return (w ?? WordItem(word: e.key)).copyWith(practiceCount: e.count);
    }).toList();
  }

  int get todayPracticedCount {
    final day = dayKey();
    final stat = dailyStats[day];
    if (stat is! Map) return 0;
    final practiced = _dayPracticeMap(stat);
    if (practiced.isNotEmpty) return practiced.length;
    final p = stat['practiced'];
    if (p is num) return p.toInt();
    return int.tryParse('$p') ?? 0;
  }

  /// 以服务器打卡表为准（userId=1）
  bool get isCheckedInToday => checkInDays.contains(dayKey());

  bool get shouldShowCheckInSuccess {
    return isCheckedInToday && _checkInSuccessShownDay != dayKey();
  }

  /// 当天未打卡则提示（每次打开 App / 回前台都可弹，不限当天一次）
  bool get shouldShowCheckInRemind => !isCheckedInToday;

  /// 连续打卡天数（含今天；若今天未打卡则从昨天往前算）
  int get checkInStreak {
    var cursor = DateTime.now();
    if (!checkInDays.contains(dayKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!checkInDays.contains(dayKey(cursor))) return 0;
    }
    var streak = 0;
    while (checkInDays.contains(dayKey(cursor))) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// 练习触发：当天未打卡则写入服务器
  Future<void> markCheckInIfNeeded() async {
    final day = dayKey();
    if (checkInDays.contains(day)) return;
    if (_checkInPushing) return;
    _checkInPushing = true;
    // 乐观更新，弹窗可立刻判定已打卡
    checkInDays.add(day);
    notifyListeners();
    try {
      final remote = await api.markCheckIn(
        userId: wrongUserId,
        day: day,
        checkedAt: DateTime.now().millisecondsSinceEpoch,
      );
      final days = remote['days'];
      if (days is List) {
        checkInDays
          ..clear()
          ..addAll(
            days.map((d) => '$d'.trim()).where(
                  (d) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d),
                ),
          );
      } else {
        checkInDays.add(day);
      }
      notifyListeners();
    } catch (e) {
      // 失败保留乐观日，下次 sync 会纠正
      lastError = '$e';
      notifyListeners();
      rethrow;
    } finally {
      _checkInPushing = false;
    }
  }

  Future<void> markCheckInSuccessShown() async {
    final day = dayKey();
    if (_checkInSuccessShownDay == day) return;
    _checkInSuccessShownDay = day;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_checkInSuccessShownKey, day);
  }

  Future<void> markCheckInRemindShown() async {
    final day = dayKey();
    if (_checkInRemindShownDay == day) return;
    _checkInRemindShownDay = day;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_checkInRemindShownKey, day);
  }

  List<WordItem> todayAddedWords() {
    return wordsAddedOnDay(dayKey());
  }

  /// 对齐 UniApp getHistoryDayList
  List<({String day, int added, int practiced})> historyDayList() {
    final fromCreated = <String, int>{};
    for (final w in allWords) {
      if (w.createdAt <= 0) continue;
      final k = dayKey(w.createdAt);
      fromCreated[k] = (fromCreated[k] ?? 0) + 1;
    }
    final days = {...fromCreated.keys, ...dailyStats.keys};
    final out = <({String day, int added, int practiced})>[];
    for (final day in days) {
      final added = wordsAddedOnDay(day).length;
      final practiced = () {
        final stat = dailyStats[day];
        if (stat is! Map) return 0;
        final words = _dayPracticeMap(stat);
        if (words.isNotEmpty) return words.length;
        final p = stat['practiced'];
        if (p is num) return p.toInt();
        return int.tryParse('$p') ?? 0;
      }();
      if (added <= 0 && practiced <= 0) continue;
      out.add((day: day, added: added, practiced: practiced));
    }
    out.sort((a, b) => b.day.compareTo(a.day));
    return out;
  }

  /// 对齐 UniApp wordsAddedOnDay：快照 + 按 createdAt 归入当日
  List<WordItem> wordsAddedOnDay(String day) {
    final map = <String, WordItem>{};
    final stat = dailyStats[day];
    if (stat is Map) {
      final added = stat['addedWords'];
      if (added is Map) {
        added.forEach((k, v) {
          if (v is! Map) return;
          final m = Map<String, dynamic>.from(v);
          final key = '${m['word'] ?? k}'.trim().toLowerCase();
          if (key.isEmpty) return;
          map[key] = WordItem(
            word: '${m['word'] ?? key}',
            phonetic: '${m['phonetic'] ?? ''}',
            pos: '${m['pos'] ?? ''}',
            meaning: '${m['meaning'] ?? ''}',
            createdAt: m['at'] is num ? (m['at'] as num).toInt() : 0,
          );
        });
      }
    }
    for (final w in allWords) {
      if (w.createdAt <= 0) continue;
      if (dayKey(w.createdAt) != day) continue;
      final prev = map[w.key];
      map[w.key] = WordItem(
        word: w.word,
        phonetic: w.phonetic.isNotEmpty ? w.phonetic : (prev?.phonetic ?? ''),
        pos: w.pos.isNotEmpty ? w.pos : (prev?.pos ?? ''),
        meaning: w.meaning.isNotEmpty ? w.meaning : (prev?.meaning ?? ''),
        createdAt: w.createdAt > 0 ? w.createdAt : (prev?.createdAt ?? 0),
        practiceCount: w.practiceCount,
      );
    }
    final list = map.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  List<MapEntry<String, List<Map<String, dynamic>>>> wrongDays() {
    final days = wrongHistory.keys.toList()..sort((a, b) => b.compareTo(a));
    return days.map((d) {
      final words = (wrongHistory[d] ?? {})
          .entries
          .map((e) => Map<String, dynamic>.from(e.value as Map))
          .toList()
        ..sort((a, b) {
          final ca = (a['wrongCount'] as num?)?.toInt() ?? 0;
          final cb = (b['wrongCount'] as num?)?.toInt() ?? 0;
          return cb.compareTo(ca);
        });
      return MapEntry(d, words);
    }).toList();
  }

  void _bumpDailyAdded(WordItem item) {
    final day = dayKey();
    final stat = Map<String, dynamic>.from(
      (dailyStats[day] is Map) ? dailyStats[day] as Map : {},
    );
    final added = Map<String, dynamic>.from(
      (stat['addedWords'] is Map) ? stat['addedWords'] as Map : {},
    );
    final fresh = !added.containsKey(item.key);
    added[item.key] = {
      'word': item.word,
      'phonetic': item.phonetic,
      'meaning': item.meaning,
      'pos': item.pos,
      'at': item.createdAt,
    };
    stat['addedWords'] = added;
    final addedCount = (stat['added'] is num) ? (stat['added'] as num).toInt() : 0;
    if (fresh) stat['added'] = addedCount + 1;
    stat['added'] = [
      (stat['added'] is num) ? (stat['added'] as num).toInt() : 0,
      added.length,
    ].reduce((a, b) => a > b ? a : b);
    dailyStats[day] = stat;
  }

  void _bumpDailyPractice(String key) {
    final day = dayKey();
    final stat = Map<String, dynamic>.from(
      (dailyStats[day] is Map) ? dailyStats[day] as Map : {},
    );
    // 与 UniApp 对齐：主字段 words（兼容旧 practicedWords）
    final practiced = _dayPracticeMap(stat);
    final prev = practiced[key];
    practiced[key] = (prev is num ? prev.toInt() : int.tryParse('$prev') ?? 0) + 1;
    stat['words'] = practiced;
    stat.remove('practicedWords');
    final practicedSum = practiced.values.fold<int>(0, (s, v) {
      if (v is num) return s + v.toInt();
      return s + (int.tryParse('$v') ?? 0);
    });
    final prevPracticed =
        (stat['practiced'] is num) ? (stat['practiced'] as num).toInt() : 0;
    stat['practiced'] = prevPracticed + 1;
    if (practicedSum > (stat['practiced'] as num).toInt()) {
      stat['practiced'] = practicedSum;
    }
    dailyStats[day] = stat;
  }

  Map<String, WrongMeta> _mergeWrong(
    Map<String, WrongMeta> local,
    Map<String, WrongMeta> remote,
  ) {
    final out = Map<String, WrongMeta>.from(local);
    remote.forEach((k, r) {
      final l = out[k];
      if (l == null) {
        out[k] = r;
        return;
      }
      out[k] = WrongMeta(
        wrongCount: l.wrongCount > r.wrongCount ? l.wrongCount : r.wrongCount,
        // 连对取较小值，避免合并后虚高把词提前移出
        correctStreak: l.correctStreak < r.correctStreak
            ? l.correctStreak
            : r.correctStreak,
        lastWrongAt: l.lastWrongAt > r.lastWrongAt ? l.lastWrongAt : r.lastWrongAt,
        lastRightAt: l.lastRightAt > r.lastRightAt ? l.lastRightAt : r.lastRightAt,
      );
    });
    return out;
  }

  Map<String, Map<String, dynamic>> _normalizeWrongHistoryMap(dynamic raw) {
    final out = <String, Map<String, dynamic>>{};
    if (raw is! Map) return out;
    raw.forEach((day, words) {
      if (words is! Map) return;
      out['$day'] = Map<String, dynamic>.from(words);
    });
    return out;
  }

  Map<String, Map<String, dynamic>> _mergeWrongHistory(
    Map<String, Map<String, dynamic>> local,
    Map<String, Map<String, dynamic>> remote,
  ) {
    final out = <String, Map<String, dynamic>>{
      for (final e in local.entries) e.key: Map<String, dynamic>.from(e.value),
    };
    remote.forEach((day, words) {
      final dayMap = Map<String, dynamic>.from(out[day] ?? {});
      words.forEach((key, raw) {
        final next = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
        final prev = dayMap[key];
        if (prev is! Map) {
          dayMap[key] = next;
          return;
        }
        final p = Map<String, dynamic>.from(prev);
        final prevCount = (p['wrongCount'] as num?)?.toInt() ?? 0;
        final nextCount = (next['wrongCount'] as num?)?.toInt() ?? 0;
        final prevAt = (p['at'] as num?)?.toInt() ?? 0;
        final nextAt = (next['at'] as num?)?.toInt() ?? 0;
        dayMap[key] = {
          'word': '${next['word'] ?? p['word'] ?? key}',
          'phonetic': '${next['phonetic'] ?? p['phonetic'] ?? ''}',
          'meaning': '${next['meaning'] ?? p['meaning'] ?? ''}',
          'pos': '${next['pos'] ?? p['pos'] ?? ''}',
          'wrongCount': prevCount > nextCount ? prevCount : nextCount,
          'at': prevAt > nextAt ? prevAt : nextAt,
        };
      });
      out[day] = dayMap;
    });
    return out;
  }

  /// 对齐 UniApp mergeDailyStats：按天合并 words / addedWords
  Map<String, dynamic> _mergeDailyStats(
    Map<String, dynamic> local,
    Map<String, dynamic> remote,
  ) {
    final out = Map<String, dynamic>.from(local);
    remote.forEach((day, raw) {
      if (raw is! Map) return;
      final y = Map<String, dynamic>.from(raw);
      final x = out[day] is Map
          ? Map<String, dynamic>.from(out[day] as Map)
          : <String, dynamic>{};

      final words = _dayPracticeMap(x);
      _dayPracticeMap(y).forEach((k, v) {
        final a = words[k] is num ? (words[k] as num).toInt() : int.tryParse('${words[k]}') ?? 0;
        final b = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
        words[k] = a > b ? a : b;
      });

      final addedWords = Map<String, dynamic>.from(
        (x['addedWords'] is Map) ? x['addedWords'] as Map : {},
      );
      final yAdded = y['addedWords'];
      if (yAdded is Map) {
        yAdded.forEach((k, v) {
          if (v is! Map) return;
          final next = Map<String, dynamic>.from(v);
          final prev = addedWords[k];
          if (prev is! Map) {
            addedWords[k] = next;
            return;
          }
          final pa = Map<String, dynamic>.from(prev);
          addedWords[k] = {
            'word': '${next['word'] ?? pa['word'] ?? k}',
            'phonetic': '${next['phonetic'] ?? pa['phonetic'] ?? ''}',
            'meaning': '${next['meaning'] ?? pa['meaning'] ?? ''}',
            'pos': '${next['pos'] ?? pa['pos'] ?? ''}',
            'at': [
              (pa['at'] is num) ? (pa['at'] as num).toInt() : 0,
              (next['at'] is num) ? (next['at'] as num).toInt() : 0,
            ].reduce((a, b) => a > b ? a : b),
          };
        });
      }

      final practicedFromWords = words.values.fold<int>(0, (s, v) {
        if (v is num) return s + v.toInt();
        return s + (int.tryParse('$v') ?? 0);
      });
      final xa = (x['added'] is num) ? (x['added'] as num).toInt() : 0;
      final ya = (y['added'] is num) ? (y['added'] as num).toInt() : 0;
      final xp = (x['practiced'] is num) ? (x['practiced'] as num).toInt() : 0;
      final yp = (y['practiced'] is num) ? (y['practiced'] as num).toInt() : 0;

      out[day] = {
        'added': [xa, ya, addedWords.length].reduce((a, b) => a > b ? a : b),
        'practiced': [xp, yp, practicedFromWords].reduce((a, b) => a > b ? a : b),
        'words': words,
        'addedWords': addedWords,
      };
    });
    return out;
  }

  /// 远端词表为准去掉服务器已删的词；同词按 updatedAt 取较新内容
  List<LetterCategory> _applyRemoteCategories(
    List<LetterCategory> local,
    List<LetterCategory> remote,
  ) {
    final localMap = <String, WordItem>{
      for (final c in local)
        for (final w in c.words) w.key: w,
    };
    final merged = <WordItem>[];
    for (final c in remote) {
      for (final w in c.words) {
        final prev = localMap[w.key];
        if (prev == null) {
          merged.add(w);
          continue;
        }
        // 本地编辑后 updatedAt 更新：必须优先生效，否则会被远端旧释义盖掉
        merged.add(_mergeWordPreferNewer(prev, w));
      }
    }
    return _groupByLetter(merged);
  }

  /// 内容字段按 updatedAt 取较新一侧（对齐服务端 merge_word_lists）
  WordItem _mergeWordPreferNewer(WordItem a, WordItem b) {
    final preferA = a.updatedAt >= b.updatedAt;
    final base = preferA ? a : b;
    final other = preferA ? b : a;
    return WordItem(
      word: base.word.isNotEmpty ? base.word : other.word,
      phonetic: base.phonetic,
      pos: base.pos,
      meaning: base.meaning,
      audio: base.audio.isNotEmpty ? base.audio : other.audio,
      practiceCount: a.practiceCount > b.practiceCount
          ? a.practiceCount
          : b.practiceCount,
      createdAt: _earlierNonZero(a.createdAt, b.createdAt),
      updatedAt: a.updatedAt > b.updatedAt ? a.updatedAt : b.updatedAt,
    );
  }

  List<LetterCategory> _omitDeleted(List<LetterCategory> cats) {
    if (deletedMap.isEmpty) return cats;
    return _groupByLetter([
      for (final c in cats)
        for (final w in c.words)
          if (!deletedMap.containsKey(w.key)) w,
    ]);
  }

  List<LetterCategory> _mergeCategories(
    List<LetterCategory> local,
    List<LetterCategory> remote,
  ) {
    final map = <String, WordItem>{};
    for (final w in [
      for (final c in local) ...c.words,
      for (final c in remote) ...c.words,
    ]) {
      final prev = map[w.key];
      if (prev == null) {
        map[w.key] = w;
        continue;
      }
      map[w.key] = _mergeWordPreferNewer(prev, w);
    }
    return _groupByLetter(map.values.toList());
  }

  List<LetterCategory> _groupByLetter(List<WordItem> words) {
    final byLetter = <String, List<WordItem>>{};
    for (final w in words) {
      final letter = w.word.isEmpty
          ? '#'
          : w.word[0].toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '#');
      byLetter.putIfAbsent(letter == '#' ? 'A' : letter, () => []).add(w);
    }
    return normalizeCategories(
      byLetter.entries
          .map(
            (e) => {
              'letter': e.key,
              'words': e.value.map((w) => w.toJson()).toList(),
            },
          )
          .toList(),
    );
  }

  int _earlierNonZero(int a, int b) {
    if (a > 0 && b > 0) return a < b ? a : b;
    return a > 0 ? a : b;
  }

  Future<void> _persistCategories(SharedPreferences prefs) async {
    await prefs.setString(
      _dataKey,
      jsonEncode(categories.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> _persistAll(SharedPreferences prefs) async {
    await _persistCategories(prefs);
    await prefs.setString(_dailyStatsKey, jsonEncode(dailyStats));
    await prefs.setString(_quizRecentKey, jsonEncode(quizRecent));
    // 错词本只存服务器，不再写本地
  }

  Map<String, dynamic>? _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final v = jsonDecode(raw);
      if (v is Map) return Map<String, dynamic>.from(v);
    } catch (_) {}
    return null;
  }

  Map<String, int> _decodeIntMap(String? raw) {
    final src = _decodeMap(raw);
    if (src == null) return {};
    final out = <String, int>{};
    src.forEach((k, v) {
      final key = k.trim().toLowerCase();
      if (key.isEmpty) return;
      final n = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
      if (n > 0) out[key] = n;
    });
    return out;
  }

  List<String> _decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final v = jsonDecode(raw);
      if (v is List) return v.map((e) => '$e'.toLowerCase()).toList();
    } catch (_) {}
    return [];
  }

  Map<String, Map<String, dynamic>> _decodeWrongHistory(String? raw) {
    final out = <String, Map<String, dynamic>>{};
    final map = _decodeMap(raw);
    if (map == null) return out;
    map.forEach((day, words) {
      if (words is! Map) return;
      out[day] = Map<String, dynamic>.from(words);
    });
    return out;
  }
}
