import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/word.dart';
import '../providers/word_store.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/normalize.dart';
import '../widgets/center_toast.dart';
import '../widgets/check_in_dialog.dart';
import '../widgets/page_header.dart';
import '../widgets/speak_icon.dart';
import 'blocked_screen.dart';
import 'wrongbook_screen.dart';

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

  int _count = 10;
  bool _custom = false;
  bool _wrongOnly = false;
  bool _starting = false;

  List<WordItem> _list = [];
  /// 本轮初始抽词数（成绩分母；错词重练不另开一轮）
  int _baseCount = 0;
  int _index = 0;
  int _score = 0;
  String _phase = 'setup'; // setup | quiz | result
  bool _revealed = false;
  bool _correct = false;
  String _hint = '';
  /// 本轮当前遍次答错的词，扫完列表后接到队尾继续练
  final List<WordItem> _pendingRetry = [];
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
    setState(() {
      _phase = 'setup';
      _list = [];
      _baseCount = 0;
      _pendingRetry.clear();
      _hint = '';
      _answer.clear();
    });
  }

  Widget _buildHero(WordStore store) {
    // 一/二级统一用 PageHeader：同款标题区 + 右侧统计卡
    if (_phase == 'setup') {
      return PageHeader(
        badge: 'Practice',
        title: '抽记训练',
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
        title: '单词抽记',
        quoteSlot: QuoteSlots.practice,
        trailing: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            HeaderLinkChip(label: '结束', onTap: _exitToSetup),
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
      title: '本组成绩',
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

  Widget _buildSetup(BuildContext context, WordStore store) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Image.asset(
                    iconForTheme(context, 'word'),
                    width: 22,
                    height: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '本组词数',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final n in presets) ...[
                    Expanded(
                      child: _Chip(
                        label: '$n',
                        selected: !_custom && _count == n,
                        onTap: () => setState(() {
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
                      onTap: () => _openCustom(context, store),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '词库共 ${store.totalCount} 个词 · 今日已练 ${store.todayPracticedCount} 个',
                style: TextStyle(fontSize: 12, color: AppColors.text3(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ModeCard(
                title: '全部词库',
                desc: '覆盖优先抽记',
                icon: iconForTheme(context, 'book'),
                selected: !_wrongOnly,
                iconSize: 28, // ✅ 放大
                onTap: () => setState(() => _wrongOnly = false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ModeCard(
                title: '错词加强',
                desc: store.wrongCount > 0
                    ? '练错词本 ${store.wrongCount} 个'
                    : '重点巩固记忆',
                icon: iconForTheme(context, 'practice'),
                selected: _wrongOnly,
                iconSize: 28, // ✅ 放大
                disabled: store.wrongCount == 0,
                onTap: store.wrongCount == 0
                    ? null
                    : () => setState(() => _wrongOnly = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _GradientButton(
          label: _starting
              ? '准备中…'
              : (_wrongOnly ? '开始错词抽记' : '开始抽记'),
          icon: 'assets/icons/icon-practice-play.png',
          enabled: !_starting && store.ready,
          onTap: () => _start(store),
        ),
        if (store.wrongCount > 0) ...[
          const SizedBox(height: 10),
          _GlassButton(
            label: '打开错词本',
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const WrongbookScreen()),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildQuiz(BuildContext context) {
    final w = _current;
    if (w == null) return const SizedBox.shrink();
    // 仅随键盘：收起即退出专注；点输入框用 _enterFocusUi 先展开 dock
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    _syncFocusModeWithKeyboard(keyboardOpen);
    final focusMode = !_revealed && (keyboardOpen || _enterFocusUi);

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
                _buildDefaultQuizActions(context),
              ],
            ],
          ),
        ),
        // 答题中输入框固定挂在此槽；专注模式仅换外壳，TextField 不卸载
        if (!_revealed) _buildAnswerDock(context, focusMode: focusMode),
      ],
    );
  }

  Widget _buildQuizPromptCard(
    BuildContext context,
    WordItem w, {
    required bool focusMode,
  }) {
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
                  '看释义 · 写单词',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (w.pos.isNotEmpty) ...[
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
            w.meaning.isEmpty ? '（暂无释义）' : w.meaning,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: AppColors.text(context),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            w.phonetic.isEmpty ? '（暂无音标）' : w.phonetic,
            style: TextStyle(
              fontSize: 15,
              color: AppColors.primaryOf(context),
            ),
          ),
          if (_hint.isNotEmpty && !_revealed) ...[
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
          // 默认：卡片内放外观代理（点按后聚焦底部真实输入框）
          // 真实 TextField 始终挂在底部 dock，避免专注切换时卸载导致键盘收起
          if (!_revealed && !focusMode) ...[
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
                  empty ? '输入英文单词' : text,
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
            w.word,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: _correct ? AppColors.ok : AppColors.danger,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '你的作答：${_answer.text.trim().isEmpty ? '（空）' : _answer.text.trim()}',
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
          hintText: '输入英文单词',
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
                '本组正确',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '正确率 $_rate% · 错词入错题本（连对 $wrongClearStreak 次移出，屏蔽中 $wrongClearStreakBlocked 次）',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.text3(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _GradientButton(
          label: '再次抽记',
          icon: 'assets/icons/icon-practice-play.png',
          onTap: () => setState(() => _phase = 'setup'),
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
  Future<void> _openCustom(BuildContext context, WordStore store) async {
    // 上限按可抽词库（已排除屏蔽），避免 846 总词但实际只剩未屏蔽可练
    final pool = _wrongOnly ? store.wrongQuizPoolCount : store.quizPoolCount;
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
      // 抽词在服务端完成，强制排除有效屏蔽词
      final words = await store.pickQuiz(_count, wrongOnly: _wrongOnly);
      if (words.isEmpty) {
        if (!mounted) return;
        showCenterToast(
          context,
          message: _wrongOnly ? '错词本为空' : '词库为空',
        );
        return;
      }
      setState(() {
        _list = words;
        _baseCount = words.length;
        _index = 0;
        _score = 0;
        _pendingRetry.clear();
        _phase = 'quiz';
        _revealed = false;
        _hint = '';
        _answer.clear();
        _currentExample = null;
        _checkInPending = !store.isCheckedInToday;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // 进页不自动弹键盘，点输入框再弹
        _focus.unfocus();
        unawaited(_loadExampleForCurrent());
        unawaited(_autoSpeakCurrent());
      });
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

  /// 切题自动发音（失败不弹 Toast，避免打断答题）
  Future<void> _autoSpeakCurrent() async {
    final w = _current;
    if (w == null || _phase != 'quiz' || !mounted) return;
    final key = w.key;
    try {
      final api = context.read<ApiService>();
      await context.read<AudioService>().playWord(
            w.word,
            apiBase: api.base,
          );
    } catch (_) {
      // 自动播放静默失败；用户仍可点「发音」重试
    }
    if (!mounted || _current?.key != key) return;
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

  void _enqueueRetry(WordItem w) {
    if (_pendingRetry.any((e) => e.key == w.key)) return;
    _pendingRetry.add(w);
  }

  Future<void> _submit(BuildContext context) async {
    if (_revealed) return;
    final w = _current;
    if (w == null) return;
    if (_answer.text.trim().isEmpty) return;
    final store = context.read<WordStore>();
    final ok = normalizeAnswer(_answer.text) == normalizeAnswer(w.word);
    final firstPass = _index < _baseCount;
    HapticFeedback.lightImpact();
    _focus.unfocus();
    setState(() {
      _revealed = true;
      _correct = ok;
      _enterFocusUi = false;
      _keyboardWasOpen = false;
      // 首遍答对才计入本组正确分
      if (ok && firstPass) _score += 1;
      if (!ok) _enqueueRetry(w);
    });
    await store.bumpPractice(w.word);
    if (ok) {
      await store.recordCorrectOnWrong(w.word);
    } else {
      await store.recordWrong(w);
    }
  }

  Future<void> _markUnknown(BuildContext context) async {
    if (_revealed) return;
    final w = _current;
    if (w == null) return;
    final store = context.read<WordStore>();
    _focus.unfocus();
    setState(() {
      _revealed = true;
      _correct = false;
      _enterFocusUi = false;
      _keyboardWasOpen = false;
      _enqueueRetry(w);
    });
    await store.bumpPractice(w.word);
    await store.recordWrong(w);
  }

  Future<void> _blockCurrent(BuildContext context) async {
    final w = _current;
    if (w == null) return;
    final store = context.read<WordStore>();
    await showBlockWordDialog(context, word: w.word);
    if (!mounted) return;
    if (!store.isWordBlocked(w.word)) return;
    // 屏蔽：从待重练里去掉，再进入下一词 / 成绩
    _pendingRetry.removeWhere((e) => e.key == w.key);
    _advanceAfterAnswer();
  }

  /// 下一词；扫完本遍若有错词则接到队尾继续（仍属本轮）
  void _next() => _advanceAfterAnswer();

  /// 进入下一题：保持专注态并自动弹起键盘（不先收起）
  void _prepareNextWordInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadExampleForCurrent());
      unawaited(_autoSpeakCurrent());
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
        setState(() {
          _list = [..._list, ...retry];
          _pendingRetry.clear();
          _index += 1;
          _revealed = false;
          _correct = false;
          _hint = '';
          _answer.clear();
          _currentExample = null;
          _enterFocusUi = true;
          _keyboardWasOpen = false;
        });
        _prepareNextWordInput();
        return;
      }
      setState(() => _phase = 'result');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_maybeShowCheckInSuccess());
      });
      return;
    }
    setState(() {
      _index += 1;
      _revealed = false;
      _correct = false;
      _hint = '';
      _answer.clear();
      _currentExample = null;
      _enterFocusUi = true;
      _keyboardWasOpen = false;
    });
    _prepareNextWordInput();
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 34,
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
            fontSize: 12,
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
  });

  final String title;
  final String desc;
  final String icon;
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;
  final double iconSize; // ✅ 新增

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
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
                      width: iconSize,   // ✅ 用参数
                      height: iconSize,  // ✅ 用参数
                    ),
                    const Spacer(),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.text3(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.text(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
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
