import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/word.dart';
import '../providers/word_store.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/normalize.dart';
import '../utils/practice_types.dart';
import '../widgets/center_toast.dart';
import '../widgets/check_in_dialog.dart';
import '../widgets/page_header.dart';
import '../widgets/speak_icon.dart';
import 'blocked_screen.dart';

Widget _streakChip(BuildContext context, WordStore store) {
  final streak = store.checkInStreak;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        showCheckInDialog(
          context,
          checkedIn: store.isCheckedInToday,
          streakDays: streak > 0 ? streak : 0,
          onPrimary: store.isCheckedInToday
              ? null
              : () {
                  // 未打卡时点「立即去打卡」留在本页即可
                },
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.isDark(context)
              ? AppColors.darkChip
              : const Color(0xFFFFF1E6),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              size: 14,
              color: AppColors.primaryOf(context),
            ),
            const SizedBox(width: 3),
            Text(
              '$streak',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryOf(context),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key});

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  static const presets = [10, 30, 50, 100];
  static const _prefTypeMode = 'word_practice_type_mode';
  static const _prefShowPhonetic = 'word_practice_show_phonetic';

  int _count = 10;
  bool _custom = false;
  bool _wrongOnly = false;
  /// 错词加强下仅练高频（错次 ≥ wrongHotMin）
  bool _wrongHotOnly = false;
  bool _starting = false;
  /// spell | listen | en2zh | zh2en（与网页一致）
  String _typeMode = 'spell';
  /// 拼写题音标：默认隐藏
  bool _showPhonetic = false;

  List<WordItem> _list = [];
  /// 与 [_list] 对齐的题型
  List<String> _qTypes = [];
  /// 本轮初始抽词数（成绩分母；错词重练不另开一轮）
  int _baseCount = 0;
  int _index = 0;
  int _score = 0;
  String _phase = 'setup'; // setup | quiz | result
  bool _revealed = false;
  bool _correct = false;
  String _hint = '';
  String _selectedChoice = '';
  List<String> _choices = [];
  final Map<String, ({int ok, int bad})> _byType = {
    'spell': (ok: 0, bad: 0),
    'listen': (ok: 0, bad: 0),
    'en2zh': (ok: 0, bad: 0),
    'zh2en': (ok: 0, bad: 0),
  };
  List<String> _sessionTypes = const [];
  /// 本轮当前遍次答错的词，扫完列表后接到队尾继续练
  final List<WordItem> _pendingRetry = [];
  final List<String> _pendingRetryTypes = [];
  /// 本组开始时当天尚未打卡 → 练完后弹「打卡成功」
  bool _checkInPending = false;
  /// 当前词随机例句（服务端拉取，会话内按词缓存）
  final Map<String, Map<String, String>?> _exampleCache = {};
  Map<String, String>? _currentExample;
  bool _exampleLoading = false;
  final _answer = TextEditingController();
  final _focus = FocusNode();
  /// 底部 dock 内唯一 TextField，切换专注模式不卸载
  final _answerFieldKey = GlobalKey();
  /// 点输入框后立刻进专注 UI；键盘完全收起后清掉
  bool _enterFocusUi = false;
  bool _keyboardWasOpen = false;

  String get _currentQType {
    if (_index < 0 || _index >= _qTypes.length) return 'spell';
    return _qTypes[_index];
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadPracticePrefs());
  }

  Future<void> _loadPracticePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mode = (prefs.getString(_prefTypeMode) ?? '').trim();
      final show = prefs.getString(_prefShowPhonetic) == '1';
      if (!mounted) return;
      setState(() {
        if (mode == 'spell' ||
            mode == 'listen' ||
            mode == 'en2zh' ||
            mode == 'zh2en') {
          _typeMode = mode;
        } else if (mode == 'all') {
          _typeMode = 'spell';
        } else if (mode == 'choice') {
          _typeMode = 'en2zh';
        }
        _showPhonetic = show;
      });
    } catch (_) {}
  }

  Future<void> _persistTypeMode(String mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefTypeMode, mode);
    } catch (_) {}
  }

  Future<void> _persistShowPhonetic(bool show) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefShowPhonetic, show ? '1' : '0');
    } catch (_) {}
  }

  @override
  void dispose() {
    _answer.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _openFocusMode() {
    if (_revealed) return;
    setState(() => _enterFocusUi = true);
    _focus.requestFocus();
  }

  void _syncFocusModeWithKeyboard(bool keyboardOpen) {
    if (_keyboardWasOpen && !keyboardOpen && _enterFocusUi) {
      _enterFocusUi = false;
      if (_focus.hasFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _focus.unfocus();
        });
      }
    }
    _keyboardWasOpen = keyboardOpen;
  }

  WordItem? get _current =>
      _list.isEmpty || _index >= _list.length ? null : _list[_index];

  int get _rate =>
      _baseCount == 0 ? 0 : ((_score * 100) / _baseCount).round();

  bool get _atListEnd => _index + 1 >= _list.length;

  bool get _canFinishRound => _atListEnd && _pendingRetry.isEmpty;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    return Column(
      children: [
        _buildHero(store),
        Expanded(
          child: _phase == 'setup'
              ? _buildSetup(context, store)
              : _phase == 'quiz'
                  ? _buildQuiz(context)
                  : _buildResult(context),
        ),
      ],
    );
  }

  void _exitToSetup() {
    final wasQuiz = _phase == 'quiz';
    setState(() {
      _phase = 'setup';
      _list = [];
      _qTypes = [];
      _sessionTypes = const [];
      _baseCount = 0;
      _pendingRetry.clear();
      _pendingRetryTypes.clear();
      _hint = '';
      _selectedChoice = '';
      _choices = [];
      _answer.clear();
      _byType
        ..clear()
        ..addAll({
          'spell': (ok: 0, bad: 0),
          'listen': (ok: 0, bad: 0),
          'en2zh': (ok: 0, bad: 0),
          'zh2en': (ok: 0, bad: 0),
        });
    });
    // 中途结束：后台落库，不挡回设置页
    if (wasQuiz) {
      unawaited(context.read<WordStore>().flushPracticeRoundPersist());
    }
  }

  Widget _buildHero(WordStore store) {
    // 一/二级统一用 PageHeader：同款标题区 + 右侧统计卡
    if (_phase == 'setup') {
      return PageHeader(
        badge: 'Practice',
        title: '练习',
        quoteSlot: QuoteSlots.practice,
        titleTrailing: _streakChip(context, store),
        stats: [
          PageHeaderStat('${store.todayPracticedCount}', '今日'),
          PageHeaderStat('${store.wrongCount}', '错词'),
        ],
      );
    }
    if (_phase == 'quiz') {
      return PageHeader(
        badge: 'Practice',
        title: '单词练习',
        quoteSlot: QuoteSlots.practice,
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeaderLinkChip(label: '屏蔽词', onTap: _openBlockedScreen),
                const SizedBox(width: 6),
                HeaderLinkChip(label: '结束', onTap: _exitToSetup),
              ],
            ),
            const SizedBox(height: 8),
            HeaderStatsCard(
              stats: [
                PageHeaderStat('${_index + 1}', '当前'),
                PageHeaderStat('$_baseCount', '本组'),
              ],
            ),
          ],
        ),
      );
    }
    return PageHeader(
      badge: 'Practice',
      title: '本轮完成',
      subtitle: _sessionTypeLabel,
      quoteSlot: QuoteSlots.practice,
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          HeaderLinkChip(label: '再练', onTap: _exitToSetup),
          const SizedBox(height: 8),
          HeaderStatsCard(
            stats: [
              PageHeaderStat('$_score', '正确'),
              PageHeaderStat('$_rate%', '正确率'),
            ],
          ),
        ],
      ),
    );
  }

  int _poolMax(WordStore store) {
    if (!_wrongOnly) return store.quizPoolCount;
    if (_wrongHotOnly) return store.wrongHotQuizPoolCount;
    return store.wrongQuizPoolCount;
  }

  void _setWrongScope({required bool hotOnly}) {
    final store = context.read<WordStore>();
    var nextHot = hotOnly;
    if (nextHot && store.hotWrongCount <= 0) {
      nextHot = false;
      showCenterToast(context, message: '暂无高频错词');
    }
    setState(() {
      _wrongOnly = true;
      _wrongHotOnly = nextHot;
      final pool = _poolMax(store);
      if (_count > pool && pool > 0) _count = pool;
    });
  }

  Widget _buildSetup(BuildContext context, WordStore store) {
    final pool = _poolMax(store);
    final canStart = !_starting && store.ready && pool > 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      children: [
        Row(
          children: [
            Expanded(
              child: _ModeCard(
                title: '全部词库',
                desc: '排除有效屏蔽词',
                icon: iconForTheme(context, 'book'),
                selected: !_wrongOnly,
                iconSize: 20,
                compact: true,
                onTap: () => setState(() {
                  _wrongOnly = false;
                  _wrongHotOnly = false;
                }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ModeCard(
                title: '错词加强',
                desc: store.wrongCount > 0
                    ? '练错词本 ${store.wrongCount} 个'
                    : '重点巩固记忆',
                icon: iconForTheme(context, 'practice'),
                selected: _wrongOnly,
                iconSize: 20,
                compact: true,
                disabled: store.wrongCount == 0,
                onTap: store.wrongCount == 0
                    ? null
                    : () => _setWrongScope(hotOnly: false),
              ),
            ),
          ],
        ),
        if (_wrongOnly) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Chip(
                  label: '全部错词',
                  selected: !_wrongHotOnly,
                  onTap: () => _setWrongScope(hotOnly: false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Chip(
                  label: store.hotWrongCount > 0
                      ? '仅高频 (${store.hotWrongCount})'
                      : '仅高频',
                  selected: _wrongHotOnly,
                  onTap: store.hotWrongCount <= 0
                      ? null
                      : () => _setWrongScope(hotOnly: true),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        _GlassCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Image.asset(
                    iconForTheme(context, 'word'),
                    width: 18,
                    height: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '题量',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text(context),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _wrongOnly && _wrongHotOnly
                        ? '上限 $pool（高频错词）'
                        : (_wrongOnly
                            ? '上限 $pool（错词本）'
                            : '上限 $pool（${store.totalCount} − 屏蔽 ${store.blockedActiveCount}）'),
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.text3(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final n in presets) ...[
                    Expanded(
                      child: _Chip(
                        label: '$n',
                        selected: !_custom && _count == n,
                        onTap: n > pool
                            ? null
                            : () => setState(() {
                                  _custom = false;
                                  _count = n;
                                }),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    flex: 2,
                    child: _Chip(
                      label: _custom ? '自定义 $_count' : '自定义',
                      selected: _custom,
                      onTap: pool <= 0
                          ? null
                          : () => _openCustom(context, store),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '词库 ${store.totalCount} · 今日已练 ${store.todayPracticedCount}',
                style: TextStyle(fontSize: 11, color: AppColors.text3(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '选择题型开始',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.text(context),
          ),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < kPracticeTypeModes.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TypeStartCard(
                  icon: _practiceTypeIcon(context, kPracticeTypeModes[i].id),
                  title: kPracticeTypeModes[i].title,
                  desc: _starting && _typeMode == kPracticeTypeModes[i].id
                      ? '准备中…'
                      : kPracticeTypeModes[i].desc,
                  enabled: canStart,
                  onTap: () =>
                      _startWithType(store, kPracticeTypeModes[i].id),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TypeStartCard(
                  icon: _practiceTypeIcon(
                      context, kPracticeTypeModes[i + 1].id),
                  title: kPracticeTypeModes[i + 1].title,
                  desc: _starting &&
                          _typeMode == kPracticeTypeModes[i + 1].id
                      ? '准备中…'
                      : kPracticeTypeModes[i + 1].desc,
                  enabled: canStart,
                  onTap: () =>
                      _startWithType(store, kPracticeTypeModes[i + 1].id),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// 题型图标：浅色 write/listen/en-zh/zh-en；深色用 *-black
  String _practiceTypeIcon(BuildContext context, String typeId) {
    final name = switch (typeId) {
      'listen' => 'listen',
      'en2zh' => 'en-zh',
      'zh2en' => 'zh-en',
      _ => 'write',
    };
    final suffix = AppColors.isDark(context) ? '-black' : '';
    return 'assets/icons/$name$suffix.png';
  }

  Widget _buildQuiz(BuildContext context) {
    final w = _current;
    if (w == null) return const SizedBox.shrink();
    final qType = _currentQType;
    final isSpellLike = practiceIsSpellLike(qType);
    // 仅拼写类随键盘专注；点输入框用 _enterFocusUi 先展开 dock
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (isSpellLike) _syncFocusModeWithKeyboard(keyboardOpen);
    final focusMode =
        !_revealed && isSpellLike && (keyboardOpen || _enterFocusUi);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, focusMode ? 12 : 24),
            children: [
              _buildQuizPromptCard(context, w, focusMode: focusMode),
              if (_revealed) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _GlassButton(
                        label: '屏蔽此词',
                        icon: iconForTheme(context, 'pb'),
                        height: 48,
                        onTap: () => _blockCurrent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _GradientButton(
                        label: _canFinishRound
                            ? '查看成绩'
                            : (_atListEnd && _pendingRetry.isNotEmpty
                                ? '继续错词'
                                : '下一词'),
                        icon: 'assets/icons/icon-practice-play.png',
                        height: 48,
                        onTap: _next,
                      ),
                    ),
                  ],
                ),
              ] else if (!focusMode) ...[
                const SizedBox(height: 12),
                if (isSpellLike)
                  _buildDefaultQuizActions(context)
                else
                  _buildChoiceQuizActions(context),
              ],
            ],
          ),
        ),
        // 仅拼写/听写挂输入 dock；选择题点选项即提交
        if (!_revealed && isSpellLike)
          _buildAnswerDock(context, focusMode: focusMode),
      ],
    );
  }

  Widget _buildQuizPromptCard(
    BuildContext context,
    WordItem w, {
    required bool focusMode,
  }) {
    final qType = _currentQType;
    final isChoice = practiceIsChoice(qType);
    final isSpell = qType == 'spell';
    final isListen = qType == 'listen';
    final showPhonetic = w.phonetic.trim().isNotEmpty &&
        (isSpell
            ? (_showPhonetic || _revealed)
            : (qType == 'en2zh' || (isListen && _revealed)));
    final wrongMeta = context.watch<WordStore>().wrongMetaFor(w.word);
    final showPhoneticRow = (isSpell && w.phonetic.trim().isNotEmpty) ||
        showPhonetic ||
        wrongMeta != null;

    String promptText;
    if (isListen) {
      promptText = _revealed
          ? (w.meaning.isEmpty ? '（暂无释义）' : w.meaning)
          : '听发音，输入英文拼写';
    } else if (qType == 'en2zh') {
      promptText = w.word;
    } else {
      promptText = w.meaning.isEmpty ? '（暂无释义）' : w.meaning;
    }

    return _GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  practiceQTypeLabel(qType),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (w.pos.isNotEmpty && !isListen) ...[
                const Spacer(),
                Text(
                  w.pos,
                  style: TextStyle(color: AppColors.text3(context)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Text(
            promptText,
            style: TextStyle(
              fontSize: qType == 'en2zh' ? 26 : 16,
              fontWeight: FontWeight.w700,
              height: 1.4,
              color: AppColors.text(context),
            ),
          ),
          if (showPhoneticRow) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (isSpell && w.phonetic.trim().isNotEmpty) ...[
                  TextButton(
                    onPressed: () {
                      setState(() => _showPhonetic = !_showPhonetic);
                      unawaited(_persistShowPhonetic(_showPhonetic));
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryOf(context),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _showPhonetic ? '隐藏音标' : '显示音标',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (showPhonetic) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        w.phonetic,
                        style: TextStyle(
                          fontSize: 15,
                          color: AppColors.text3(context),
                        ),
                      ),
                    ),
                  ],
                ] else if (showPhonetic) ...[
                  Flexible(
                    child: Text(
                      w.phonetic,
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                  ),
                ] else
                  const Spacer(),
                if (wrongMeta != null) ...[
                  const SizedBox(width: 8),
                  _PracticeWrongTag(hot: wrongMeta.hot),
                ],
              ],
            ),
          ],
          if (_hint.isNotEmpty && !_revealed && practiceIsSpellLike(qType)) ...[
            const SizedBox(height: 8),
            Text(
              '提示：$_hint',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_exampleLoading || _currentExample != null) ...[
            const SizedBox(height: 14),
            _buildExampleBlock(context, w),
          ],
          if (!_revealed && isChoice) ...[
            const SizedBox(height: 16),
            ..._choices.map(
              (opt) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _GlassButton(
                  label: opt,
                  height: 48,
                  onTap: () => _selectChoice(context, opt),
                ),
              ),
            ),
          ],
          // 拼写/听写：卡片内代理输入（点按后聚焦底部真实输入框）
          if (!_revealed && !focusMode && practiceIsSpellLike(qType)) ...[
            const SizedBox(height: 18),
            _buildAnswerProxy(context),
          ],
          if (_revealed) ...[
            const SizedBox(height: 18),
            _buildRevealResult(context, w),
          ],
        ],
      ),
    );
  }

  /// 底部输入槽：树结构固定；默认 heightFactor=0 不占位，专注模式展开贴键盘
  Widget _buildAnswerDock(BuildContext context, {required bool focusMode}) {
    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: focusMode ? 1.0 : 0.0,
        child: Material(
          color: AppColors.isDark(context)
              ? const Color(0xFF1A1A1A).withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.94),
          elevation: focusMode ? 8 : 0,
          shadowColor: Colors.black.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildAnswerField(context, compact: true),
                const SizedBox(height: 8),
                _buildFocusQuizActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 默认模式卡片内的输入外观，点击后聚焦 dock 里的真实 TextField
  Widget _buildAnswerProxy(BuildContext context) {
    final text = _answer.text;
    final empty = text.isEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openFocusMode,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: kAppInputHeight,
          decoration: BoxDecoration(
            color: AppColors.isDark(context)
                ? Colors.black.withValues(alpha: 0.28)
                : const Color(0xFFFFF8F2),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 6),
                child: Image.asset(
                  iconForTheme(context, 'bi'),
                  width: 18,
                  height: 18,
                ),
              ),
              Expanded(
                child: Text(
                  empty
                      ? (_currentQType == 'listen' ? '听写英文拼写' : '输入英文拼写')
                      : text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: empty ? 15 : 16,
                    fontWeight: empty ? FontWeight.w400 : FontWeight.w600,
                    color: empty
                        ? AppColors.text3(context)
                        : AppColors.text(context),
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRevealResult(BuildContext context, WordItem w) {
    final qType = _currentQType;
    final expect = qType == 'en2zh'
        ? (w.meaning.trim().isEmpty ? w.word : w.meaning.trim())
        : w.word;
    final yours = practiceIsChoice(qType)
        ? (_selectedChoice.trim().isEmpty ? '（空）' : _selectedChoice.trim())
        : (_answer.text.trim().isEmpty ? '（空）' : _answer.text.trim());
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _correct ? AppColors.okSoft : AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            _correct ? '正确' : '再记一次',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _correct ? AppColors.ok : AppColors.danger,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            expect,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: _correct ? AppColors.ok : AppColors.danger,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '你的作答：$yours',
            style: TextStyle(color: AppColors.text2(context)),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerField(BuildContext context, {required bool compact}) {
    final h = compact ? 38.0 : kAppInputHeight;
    final radius = compact ? 12.0 : 14.0;
    return SizedBox(
      height: h,
      child: TextField(
        key: _answerFieldKey,
        controller: _answer,
        focusNode: _focus,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(context),
        style: TextStyle(
          fontSize: compact ? 15 : 16,
          fontWeight: FontWeight.w600,
          color: AppColors.text(context),
          height: compact ? 1.15 : 1.2,
        ),
        cursorColor: AppColors.primaryOf(context),
        decoration: InputDecoration(
          isDense: compact,
          hintText: _currentQType == 'listen' ? '听写英文拼写' : '输入英文拼写',
          hintStyle: TextStyle(
            color: AppColors.text3(context),
            fontSize: compact ? 14 : 15,
          ),
          prefixIcon: Padding(
            padding: EdgeInsets.only(
              left: compact ? 10 : 12,
              right: compact ? 4 : 6,
            ),
            child: Image.asset(
              iconForTheme(context, 'bi'),
              width: compact ? 16 : 18,
              height: compact ? 16 : 18,
            ),
          ),
          prefixIconConstraints: BoxConstraints(
            minWidth: compact ? 32 : 36,
            minHeight: compact ? 16 : 18,
          ),
          contentPadding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 8 : 12,
          ),
          filled: true,
          fillColor: AppColors.isDark(context)
              ? Colors.black.withValues(alpha: 0.28)
              : const Color(0xFFFFF8F2),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: BorderSide(
              color: AppColors.primary.withValues(alpha: 0.35),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radius),
            borderSide: BorderSide(
              color: AppColors.primaryOf(context),
              width: 1.4,
            ),
          ),
        ),
      ),
    );
  }

  /// 默认模式：最初布局 — 提示/发音/屏蔽 + 提交/不会
  Widget _buildDefaultQuizActions(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _GlassButton(
                label: '提示',
                icon: iconForTheme(context, 'ts'),
                onTap: _showHint,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Builder(
                builder: (context) {
                  final word = _current?.word ?? '';
                  return _GlassButton(
                    label: '发音',
                    iconWidget: SpeakIcon(word: word, size: 22),
                    onTap: () => _speak(context),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GlassButton(
                label: '屏蔽',
                icon: iconForTheme(context, 'pb'),
                onTap: () => _blockCurrent(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _GradientButton(
                label: '提交',
                icon: 'assets/icons/icon-practice-submit.png',
                enabled: _answer.text.trim().isNotEmpty,
                onTap: () => _submit(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _GradientButton(
                label: '不会',
                icon: 'assets/icons/icon-practice-frown.png',
                warn: true,
                onTap: () => _markUnknown(context),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 选择题：发音 / 屏蔽 / 不会（点选项即提交）
  Widget _buildChoiceQuizActions(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Builder(
                builder: (context) {
                  final word = _current?.word ?? '';
                  return _GlassButton(
                    label: '发音',
                    iconWidget: SpeakIcon(word: word, size: 22),
                    onTap: () => _speak(context),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GlassButton(
                label: '屏蔽',
                icon: iconForTheme(context, 'pb'),
                onTap: () => _blockCurrent(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GradientButton(
                label: '不会',
                icon: 'assets/icons/icon-practice-frown.png',
                warn: true,
                onTap: () => _markUnknown(context),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 专注模式：提示 / 发音 / 提交
  Widget _buildFocusQuizActions(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _GlassButton(
            label: '提示',
            icon: iconForTheme(context, 'ts'),
            height: 40,
            onTap: _showHint,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Builder(
            builder: (context) {
              final word = _current?.word ?? '';
              return _GlassButton(
                label: '发音',
                iconWidget: SpeakIcon(word: word, size: 18),
                height: 40,
                onTap: () => _speak(context),
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _GradientButton(
            label: '提交',
            icon: 'assets/icons/icon-practice-submit.png',
            height: 40,
            enabled: _answer.text.trim().isNotEmpty,
            onTap: () => _submit(context),
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final typeStats = _sessionTypeStats;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            children: [
              Container(
                width: 132,
                height: 132,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryOf(context),
                    width: 6,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '$_score',
                          style: TextStyle(
                            fontSize: 42,
                            fontWeight: FontWeight.w800,
                            height: 1,
                            color: AppColors.primaryOf(context),
                          ),
                        ),
                        Text(
                          ' / $_baseCount',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1,
                            color: AppColors.text3(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '本轮完成 · $_sessionTypeLabel',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '正确率 $_rate%',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text3(context)),
              ),
              if (typeStats.length > 1) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final t in typeStats)
                      Container(
                        width: 140,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.isDark(context)
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFFFF8F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _glassBorder(context)),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${t.ok}/${t.total}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryOf(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.label,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.text3(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        _GradientButton(
          label: '再次练习',
          icon: 'assets/icons/icon-practice-play.png',
          onTap: _exitToSetup,
        ),
      ],
    );
  }

  void _showHint() {
    final w = _current;
    if (w == null || _revealed) return;
    final word = w.word;
    if (word.isEmpty) return;
    final nextLen = (_hint.length + 1).clamp(1, word.length);
    setState(() => _hint = word.substring(0, nextLen));
  }
  Future<void> _openBlockedScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const BlockedScreen()),
    );
  }

  Future<void> _openCustom(BuildContext context, WordStore store) async {
    // 上限按可抽词库（已排除屏蔽），避免 846 总词但实际只剩未屏蔽可练
    final pool = _poolMax(store);
    final max = pool.clamp(1, 9999);
    final controller = TextEditingController(text: '$_count');
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface(context),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: StatefulBuilder(
          builder: (ctx, setDialogState) {
            final n = int.tryParse(controller.text.trim()) ?? 0;
            final valid = n >= 1 && n <= max;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 标题
                  Text(
                    '自定义词数',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // 输入框
                  TextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: AppColors.text(context),
                    ),
                    cursorColor: AppColors.primaryOf(context),
                    decoration: InputDecoration(
                      hintText: '1–$max',
                      hintStyle: TextStyle(
                        color: AppColors.text3(context),
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: AppColors.isDark(context)
                          ? AppColors.darkCard
                          : const Color(0xFFFFF8F2),
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppColors.border(context)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: AppColors.border(context)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: AppColors.primaryOf(context),
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),
                  // 校验提示
                  if (controller.text.isNotEmpty && !valid) ...[
                    const SizedBox(height: 8),
                    Text(
                      '请输入 1 到 $max 之间的数字',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  // 按钮栏
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.text2(context),
                              side: BorderSide(color: AppColors.border(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('取消'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: valid ? () => Navigator.pop(ctx, true) : null,
                            child: const Text('确定'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    if (ok != true) return;
    final n = int.tryParse(controller.text.trim()) ?? 0;
    if (n < 1 || n > max) return;
    setState(() {
      _custom = true;
      _count = n;
    });
  }

  Future<void> _start(WordStore store) async {
    setState(() => _starting = true);
    try {
      if (_wrongOnly && _wrongHotOnly && store.hotWrongCount <= 0) {
        if (!mounted) return;
        showCenterToast(context, message: '暂无高频错词');
        return;
      }
      // 抽词在服务端完成，强制排除有效屏蔽词；仅高频走本地池
      final words = await store.pickQuiz(
        _count,
        wrongOnly: _wrongOnly,
        hotOnly: _wrongOnly && _wrongHotOnly,
      );
      if (words.isEmpty) {
        if (!mounted) return;
        showCenterToast(
          context,
          message: _wrongOnly
              ? (_wrongHotOnly ? '暂无高频错词' : '错词本为空')
              : '词库为空',
        );
        return;
      }
      final types = assignPracticeQuestionTypes(
        count: words.length,
        mode: _typeMode,
        hasMeaning: words.map((w) => w.meaning.trim().isNotEmpty).toList(),
        hasWord: words.map((w) => w.word.trim().isNotEmpty).toList(),
      );
      setState(() {
        _list = words;
        _qTypes = types;
        _sessionTypes = practiceTypesForMode(_typeMode);
        _byType
          ..clear()
          ..addAll({
            'spell': (ok: 0, bad: 0),
            'listen': (ok: 0, bad: 0),
            'en2zh': (ok: 0, bad: 0),
            'zh2en': (ok: 0, bad: 0),
          });
        _baseCount = words.length;
        _index = 0;
        _score = 0;
        _pendingRetry.clear();
        _pendingRetryTypes.clear();
        _phase = 'quiz';
        _revealed = false;
        _hint = '';
        _selectedChoice = '';
        _choices = [];
        _answer.clear();
        _currentExample = null;
        _checkInPending = !store.isCheckedInToday;
      });
      // 整轮词单本地暂存，答题只走内存，结束再入库
      unawaited(store.cachePracticeRoundWords(
        words,
        mode: _typeMode,
        wrongOnly: _wrongOnly,
        hotOnly: _wrongOnly && _wrongHotOnly,
      ));
      _focus.unfocus();
      _prepareCurrentQuestion();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Widget _buildExampleBlock(BuildContext context, WordItem w) {
    if (_exampleLoading && _currentExample == null) {
      return Text(
        '例句加载中…',
        style: TextStyle(fontSize: 12, color: AppColors.text3(context)),
      );
    }
    final ex = _currentExample;
    if (ex == null) return const SizedBox.shrink();
    final raw = (ex['sentence'] ?? '').trim();
    if (raw.isEmpty) return const SizedBox.shrink();
    final sentence = _revealed ? raw : _maskTargetWord(raw, w.word);
    final translation = (ex['translation'] ?? '').trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.isDark(context)
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFFFF8F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '例句',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryOf(context),
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => _speakExample(raw),
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SpeakIcon(
                    word: AudioService.examplePlayKey(raw),
                    size: 22,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            sentence,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.text(context),
            ),
          ),
          if (translation.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              translation,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.text2(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _speakExample(String sentence) async {
    final text = sentence.trim();
    if (text.isEmpty || !mounted) return;
    try {
      final api = context.read<ApiService>();
      await context.read<AudioService>().playSentence(
            text,
            apiBase: api.base,
            playKey: AudioService.examplePlayKey(text),
          );
    } catch (_) {
      if (!mounted) return;
      showCenterToast(context, message: '例句播放失败');
    }
  }

  String _maskTargetWord(String sentence, String word) {
    final key = word.trim();
    if (key.isEmpty) return sentence;
    return sentence.replaceAllMapped(
      RegExp(RegExp.escape(key), caseSensitive: false),
      (_) => '____',
    );
  }

  Future<void> _loadExampleForCurrent() async {
    final w = _current;
    if (w == null || !mounted) return;
    final key = w.key;
    if (_exampleCache.containsKey(key)) {
      setState(() {
        _currentExample = _exampleCache[key];
        _exampleLoading = false;
      });
      return;
    }
    setState(() {
      _exampleLoading = true;
      _currentExample = null;
    });
    try {
      final data = await context.read<ApiService>().fetchExamples(w.word);
      if (!mounted || _current?.key != key) return;
      Map<String, String>? picked;
      final random = data?['randomExample'];
      if (random is Map) {
        final sentence = '${random['sentence'] ?? ''}'.trim();
        if (sentence.isNotEmpty) {
          picked = {
            'sentence': sentence,
            'translation': '${random['translation'] ?? ''}'.trim(),
            'source': '${random['source'] ?? ''}'.trim(),
          };
        }
      }
      if (picked == null) {
        final list = (data?['examples'] as List? ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => '${e['sentence'] ?? ''}'.trim().isNotEmpty)
            .toList();
        if (list.isNotEmpty) {
          list.shuffle();
          final e = list.first;
          picked = {
            'sentence': '${e['sentence'] ?? ''}'.trim(),
            'translation': '${e['translation'] ?? ''}'.trim(),
            'source': '${e['source'] ?? ''}'.trim(),
          };
        }
      }
      _exampleCache[key] = picked;
      if (!mounted || _current?.key != key) return;
      setState(() {
        _currentExample = picked;
        _exampleLoading = false;
      });
    } catch (_) {
      _exampleCache[key] = null;
      if (!mounted || _current?.key != key) return;
      setState(() {
        _currentExample = null;
        _exampleLoading = false;
      });
    }
  }

  /// 拼写 / 听写切题自动发音（失败不弹 Toast；与网页一致）
  Future<void> _autoSpeakCurrent() async {
    final w = _current;
    if (w == null || _phase != 'quiz' || !mounted) return;
    if (!practiceIsSpellLike(_currentQType)) return;
    final word = w.word.trim();
    if (word.isEmpty) return;
    final key = w.key;
    final qType = _currentQType;
    try {
      final api = context.read<ApiService>();
      await context.read<AudioService>().playWord(
            word,
            apiBase: api.base,
          );
    } catch (_) {
      // 自动播放静默失败；用户仍可点「发音」重试
    }
    if (!mounted || _current?.key != key || _currentQType != qType) return;
  }

  void _scheduleAutoSpeak() {
    final w = _current;
    final qType = _currentQType;
    if (w == null || !practiceIsSpellLike(qType)) return;
    final key = w.key;
    Future<void>.delayed(const Duration(milliseconds: 320), () {
      if (!mounted || _phase != 'quiz' || _revealed) return;
      if (_current?.key != key || _currentQType != qType) return;
      unawaited(_autoSpeakCurrent());
    });
  }

  Future<void> _speak(BuildContext context) async {
    final w = _current;
    if (w == null) return;
    try {
      final api = context.read<ApiService>();
      await context.read<AudioService>().playWord(
            w.word,
            apiBase: api.base,
          );
    } catch (_) {
      if (!mounted) return;
      showCenterToast(context, message: '发音播放失败');
    }
  }

  void _enqueueRetry(WordItem w, String qType) {
    if (_pendingRetry.any((e) => e.key == w.key)) return;
    _pendingRetry.add(w);
    _pendingRetryTypes.add(qType);
  }

  void _noteByType(bool ok, String qType) {
    final cur = _byType[qType] ?? (ok: 0, bad: 0);
    _byType[qType] = ok
        ? (ok: cur.ok + 1, bad: cur.bad)
        : (ok: cur.ok, bad: cur.bad + 1);
  }

  List<({String id, String label, int ok, int total})> get _sessionTypeStats {
    final labels = <String, String>{
      for (final id in ['spell', 'listen', 'en2zh', 'zh2en'])
        id: practiceQTypeLabel(id),
    };
    final preferred = _sessionTypes.isNotEmpty
        ? _sessionTypes
        : practiceTypesForMode(_typeMode);
    return preferred
        .map((id) {
          final cell = _byType[id] ?? (ok: 0, bad: 0);
          final total = cell.ok + cell.bad;
          return (
            id: id,
            label: labels[id] ?? id,
            ok: cell.ok,
            total: total,
          );
        })
        .where((t) => t.total > 0)
        .toList();
  }

  String get _sessionTypeLabel {
    final stats = _sessionTypeStats;
    if (stats.isEmpty) return practiceModeLabel(_typeMode);
    if (stats.length == 1) return stats.first.label;
    return stats.map((t) => t.label).join(' · ');
  }

  List<String> _buildChoices(WordItem current, String qType) {
    if (!practiceIsChoice(qType)) return const [];
    final store = context.read<WordStore>();
    final key = normalizeAnswer(current.word);
    final fromRound = _list.where((w) {
      final k = normalizeAnswer(w.word);
      if (k.isEmpty || k == key) return false;
      if (qType == 'en2zh') return w.meaning.trim().isNotEmpty;
      return w.word.trim().isNotEmpty;
    }).toList();
    final fromAll = store.allWords.where((w) {
      final k = normalizeAnswer(w.word);
      if (k.isEmpty || k == key) return false;
      if (qType == 'en2zh') return w.meaning.trim().isNotEmpty;
      return w.word.trim().isNotEmpty;
    }).toList();
    final pool = [...fromRound, ...fromAll]..shuffle();
    final seen = <String>{};
    final distractors = <WordItem>[];
    for (final w in pool) {
      final k = normalizeAnswer(w.word);
      if (k.isEmpty || seen.contains(k)) continue;
      seen.add(k);
      distractors.add(w);
      if (distractors.length >= 3) break;
    }
    final correct = qType == 'en2zh'
        ? current.meaning.trim()
        : current.word.trim();
    final options = distractors
        .map((w) =>
            qType == 'en2zh' ? w.meaning.trim() : w.word.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final uniq = <String>[];
    final seenOpt = <String>{};
    for (final opt in [correct, ...options]) {
      final k = opt.toLowerCase();
      if (opt.isEmpty || seenOpt.contains(k)) continue;
      seenOpt.add(k);
      uniq.add(opt);
      if (uniq.length >= 4) break;
    }
    uniq.shuffle();
    return uniq;
  }

  void _prepareCurrentQuestion() {
    if (!mounted) return;
    final w = _current;
    final qType = _currentQType;
    final choices = w == null ? <String>[] : _buildChoices(w, qType);
    setState(() {
      _selectedChoice = '';
      _choices = choices;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadExampleForCurrent());
      _scheduleAutoSpeak();
    });
  }

  Future<void> _startWithType(WordStore store, String mode) async {
    if (_starting) return;
    setState(() => _typeMode = mode);
    unawaited(_persistTypeMode(mode));
    await _start(store);
  }

  void _submit(BuildContext context) {
    if (_revealed) return;
    final w = _current;
    if (w == null) return;
    final qType = _currentQType;
    final store = context.read<WordStore>();
    late final bool ok;
    if (practiceIsChoice(qType)) {
      final selected = _selectedChoice.trim();
      if (selected.isEmpty) return;
      final expect = qType == 'en2zh' ? w.meaning.trim() : w.word.trim();
      ok = normalizeAnswer(selected) == normalizeAnswer(expect);
    } else {
      if (_answer.text.trim().isEmpty) return;
      ok = normalizeAnswer(_answer.text) == normalizeAnswer(w.word);
    }
    final firstPass = _index < _baseCount;
    HapticFeedback.lightImpact();
    _focus.unfocus();
    setState(() {
      _revealed = true;
      _correct = ok;
      _enterFocusUi = false;
      _keyboardWasOpen = false;
      if (ok && firstPass) _score += 1;
      _noteByType(ok, qType);
      if (!ok) _enqueueRetry(w, qType);
    });
    // 仅改本地；打卡 / 错词本 / 词库次数在回合结束统一入库
    store.bumpPractice(w.word);
    if (ok) {
      store.recordCorrectOnWrong(w.word);
    } else {
      store.recordWrong(w);
    }
  }

  void _selectChoice(BuildContext context, String opt) {
    if (_revealed || !practiceIsChoice(_currentQType)) return;
    setState(() => _selectedChoice = opt);
    _submit(context);
  }

  void _markUnknown(BuildContext context) {
    if (_revealed) return;
    final w = _current;
    if (w == null) return;
    final qType = _currentQType;
    final store = context.read<WordStore>();
    _focus.unfocus();
    setState(() {
      _revealed = true;
      _correct = false;
      _enterFocusUi = false;
      _keyboardWasOpen = false;
      _noteByType(false, qType);
      _enqueueRetry(w, qType);
    });
    store.bumpPractice(w.word);
    store.recordWrong(w);
  }

  Future<void> _blockCurrent(BuildContext context) async {
    final w = _current;
    if (w == null) return;
    final store = context.read<WordStore>();
    await showBlockWordDialog(context, word: w.word);
    if (!mounted) return;
    if (!store.isWordBlocked(w.word)) return;
    // 屏蔽：从待重练里去掉，再进入下一词 / 成绩
    final ri = _pendingRetry.indexWhere((e) => e.key == w.key);
    if (ri >= 0) {
      _pendingRetry.removeAt(ri);
      if (ri < _pendingRetryTypes.length) _pendingRetryTypes.removeAt(ri);
    }
    _advanceAfterAnswer();
  }

  /// 下一词；扫完本遍若有错词则接到队尾继续（仍属本轮）
  void _next() => _advanceAfterAnswer();

  /// 进入下一题：保持专注态并自动弹起键盘（不先收起）
  void _prepareNextWordInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      // 输入框刚挂回树上时再抢一次焦点，避免偶发弹不出键盘
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_revealed) _focus.requestFocus();
      });
    });
  }

  void _advanceAfterAnswer() {
    if (_atListEnd) {
      if (_pendingRetry.isNotEmpty) {
        final retry = List<WordItem>.from(_pendingRetry);
        final retryTypes = List<String>.from(_pendingRetryTypes);
        setState(() {
          _list = [..._list, ...retry];
          _qTypes = [..._qTypes, ...retryTypes];
          _pendingRetry.clear();
          _pendingRetryTypes.clear();
          _index += 1;
          _revealed = false;
          _correct = false;
          _hint = '';
          _selectedChoice = '';
          _choices = [];
          _answer.clear();
          _currentExample = null;
          _enterFocusUi = practiceIsSpellLike(_currentQType);
          _keyboardWasOpen = false;
        });
        _prepareCurrentQuestion();
        if (practiceIsSpellLike(_currentQType)) {
          _prepareNextWordInput();
        }
        return;
      }
      setState(() => _phase = 'result');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_finishPracticeRound());
      });
      return;
    }
    setState(() {
      _index += 1;
      _revealed = false;
      _correct = false;
      _hint = '';
      _selectedChoice = '';
      _choices = [];
      _answer.clear();
      _currentExample = null;
      _enterFocusUi = practiceIsSpellLike(_currentQType);
      _keyboardWasOpen = false;
    });
    _prepareCurrentQuestion();
    if (practiceIsSpellLike(_currentQType)) {
      _prepareNextWordInput();
    }
  }

  /// 回合结束：统一入库后再弹打卡成功
  Future<void> _finishPracticeRound() async {
    if (!mounted) return;
    final store = context.read<WordStore>();
    try {
      await store.flushPracticeRoundPersist();
    } catch (_) {}
    if (!mounted) return;
    await _maybeShowCheckInSuccess();
  }

  Future<void> _maybeShowCheckInSuccess() async {
    if (!_checkInPending || !mounted) return;
    final store = context.read<WordStore>();
    if (!store.isCheckedInToday) return;
    if (!store.shouldShowCheckInSuccess) return;
    _checkInPending = false;
    await store.markCheckInSuccessShown();
    if (!mounted) return;
    await showCheckInDialog(
      context,
      checkedIn: true,
      streakDays: store.checkInStreak,
    );
  }
}

Color _glassFill(BuildContext context) => AppColors.isDark(context)
    ? Colors.white.withValues(alpha: 0.08)
    : Colors.white.withValues(alpha: 0.72);

Color _glassBorder(BuildContext context) => AppColors.isDark(context)
    ? Colors.white.withValues(alpha: 0.14)
    : AppColors.border(context);

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: _glassFill(context),
            border: Border.all(color: _glassBorder(context)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({
    required this.label,
    this.icon,
    this.iconWidget,
    this.onTap,
    this.height = 48,
  });

  final String label;
  final String? icon;
  final Widget? iconWidget;
  final VoidCallback? onTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height >= 48 ? 14 : 12);
    final splash = AppColors.primary.withValues(alpha: 0.14);
    final highlight = AppColors.primary.withValues(alpha: 0.07);
    final iconSize = height >= 48 ? 18.0 : 16.0;
    return Material(
      color: _glassFill(context),
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: splash,
        highlightColor: highlight,
        child: Container(
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: _glassBorder(context)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (iconWidget != null)
                  iconWidget!
                else if (icon != null)
                  Image.asset(
                    icon!,
                    width: iconSize,
                    height: iconSize,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.circle,
                      size: 14,
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                if (icon != null || iconWidget != null)
                  const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: height >= 48 ? 14 : 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.label,
    this.icon,
    this.onTap,
    this.enabled = true,
    this.warn = false,
    this.height = 52,
  });

  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final bool enabled;
  final bool warn;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = warn
        ? const [Color(0xFFF59E0B), Color(0xFFE85D04)]
        : [
            AppColors.primary2,
            AppColors.primaryOf(context),
            const Color(0xFFE85D04),
          ];
    const shape = StadiumBorder();
    final iconSize = height >= 52 ? 22.0 : 18.0;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: shape,
          splashFactory: InkRipple.splashFactory,
          child: Ink(
            height: height,
            decoration: ShapeDecoration(
              shape: shape,
              gradient: LinearGradient(colors: colors),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Image.asset(
                    icon!,
                    width: iconSize,
                    height: iconSize,
                    color: Colors.white,
                    colorBlendMode: BlendMode.srcIn,
                  ),
                  SizedBox(width: height >= 52 ? 8 : 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: height >= 52 ? 16 : 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryOf(context)
                : (AppColors.isDark(context)
                    ? Colors.white.withValues(alpha: 0.06)
                    : AppColors.chip(context)),
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _glassBorder(context)),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.text2(context),
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _PracticeWrongTag extends StatelessWidget {
  const _PracticeWrongTag({required this.hot});

  final bool hot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: hot
            ? AppColors.primaryOf(context)
            : AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        hot ? '高频错词' : '错词',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          height: 1.2,
          color: hot ? Colors.white : const Color(0xFF9A3412),
        ),
      ),
    );
  }
}

/// 点题型直接开练（与网页四宫格一致）
class _TypeStartCard extends StatelessWidget {
  const _TypeStartCard({
    required this.icon,
    required this.title,
    required this.desc,
    required this.enabled,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String desc;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            height: 64,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: _glassFill(context),
              border: Border.all(color: _glassBorder(context)),
            ),
            child: Row(
              children: [
                Image.asset(
                  icon,
                  width: 28,
                  height: 28,
                  filterQuality: FilterQuality.medium,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          height: 1.2,
                          color: AppColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        desc,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.25,
                          color: AppColors.text3(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.desc,
    required this.icon,
    required this.selected,
    this.disabled = false,
    this.onTap,
    this.iconSize = 22,
    this.compact = false,
  });

  final String title;
  final String desc;
  final String icon;
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;
  final double iconSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pad = compact
        ? const EdgeInsets.fromLTRB(10, 10, 8, 10)
        : const EdgeInsets.fromLTRB(14, 14, 12, 14);
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(compact ? 12 : 16),
          child: Ink(
            padding: pad,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(compact ? 12 : 16),
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.14)
                  : _glassFill(context),
              border: Border.all(
                color: selected
                    ? AppColors.primaryOf(context)
                    : _glassBorder(context),
                width: selected ? 1.4 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Image.asset(
                      icon,
                      width: iconSize,
                      height: iconSize,
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: compact ? 16 : 18,
                      color: AppColors.text3(context),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 12),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: compact ? 13.5 : 15,
                    color: AppColors.text(context),
                  ),
                ),
                SizedBox(height: compact ? 2 : 4),
                Text(
                  desc,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    color: AppColors.text3(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
