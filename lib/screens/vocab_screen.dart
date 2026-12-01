import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/word.dart';
import '../providers/word_store.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/quotes.dart';
import '../widgets/add_success_dialog.dart';
import '../widgets/center_toast.dart';
import '../widgets/page_header.dart';
import '../widgets/word_detail_dialog.dart';
import 'settings_screen.dart';

class VocabScreen extends StatefulWidget {
  const VocabScreen({super.key});

  @override
  State<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends State<VocabScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _letterScroll = ScrollController();
  final _letterNavKey = GlobalKey();
  String _activeLetter = '';
  bool _heroCollapsed = false;
  bool _adding = false;
  /// 批量添加进度；null 表示未在批量中
  int? _batchDone;
  int? _batchTotal;

  static const _letterChipSize = 34.0;
  static const _letterGap = 8.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _letterScroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _onScroll() {
    final top = _scroll.offset;
    final next = top > 48 ? true : (top < 12 ? false : _heroCollapsed);
    if (next != _heroCollapsed) setState(() => _heroCollapsed = next);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<WordStore>();
    final cats = _activeLetter.isEmpty
        ? store.categories
        : store.categories.where((c) => c.letter == _activeLetter).toList();

    final dark = AppColors.isDark(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      ),
      // 背景由 HomeShell 的 bg / bg-dark 提供
      child: Stack(
        children: [
          Column(
            children: [
              _buildHeader(context, store),
              _buildToolbar(context, store),
              if (store.categories.isNotEmpty) _buildLetterNav(store),
              Expanded(
                child: !store.ready
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                    color: AppColors.primary,
                    backgroundColor: dark ? AppColors.darkSurface : Colors.white,
                    onRefresh: () async {
                      await Future.wait([
                        store.syncFromRemote(),
                        context.read<QuoteService>().refresh(QuoteSlots.vocab),
                      ]);
                    },
                    child: cats.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 80),
                              Center(
                                child: Text(
                                  _activeLetter.isEmpty
                                      ? '还没有单词'
                                      : '该字母下暂无单词',
                                  style: TextStyle(
                                    fontSize: 17,
                                    color: AppColors.text(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Center(
                                child: Text(
                                  _activeLetter.isEmpty
                                      ? '在上方输入框添加第一个单词'
                                      : '点击「全部」查看所有分类',
                                  style: TextStyle(
                                    color: AppColors.text3(context),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                            itemCount: cats.length,
                            itemBuilder: (context, i) => _CategoryBlock(
                              category: cats[i],
                              onDeleteWord: (w) => _confirmDelete(context, w),
                              onTapWord: (w) => _showWord(context, w),
                            ),
                          ),
                  ),
              ),
            ],
          ),
          if (_batchTotal != null && _batchDone != null)
            Positioned(
              right: 14,
              bottom: 14,
              child: _BatchProgressChip(
                done: _batchDone!,
                total: _batchTotal!,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WordStore store) {
    final top = MediaQuery.viewPaddingOf(context).top;
    final quote = context.watch<QuoteService>().textOf(QuoteSlots.vocab);
    final sub = '${todayLabel()} · $quote';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, top + (_heroCollapsed ? 6 : 10), 16, 10),
      child: _heroCollapsed
          ? Row(
              children: [
                Text(
                  '词汇表',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text(context),
                  ),
                ),
                const Spacer(),
                Text(
                  '${store.totalCount}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VOCABULARY',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '英语词汇表',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: AppColors.text(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.text3(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                HeaderStatsCard(
                  stats: [
                    PageHeaderStat('${store.totalCount}', '单词'),
                    PageHeaderStat('${store.categories.length}', '分类'),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildToolbar(BuildContext context, WordStore store) {
    final batching = _batchTotal != null;
    final busy = _adding || batching;
    final canAdd = _input.text.trim().isNotEmpty && !busy;
    final hasText = _input.text.isNotEmpty;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context).withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          _IconRound(
            asset: 'assets/icons/icon-settings.png',
            size: kAppInputHeight,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Container(
              height: kAppInputHeight,
              decoration: BoxDecoration(
                color: AppColors.isDark(context)
                    ? AppColors.darkCard
                    : const Color(0xFFFFF8F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasText
                      ? AppColors.primaryOf(context).withValues(alpha: 0.45)
                      : AppColors.border(context),
                ),
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _input,
                enabled: !busy,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _add(store),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppColors.text(context),
                  height: 1.2,
                ),
                cursorColor: AppColors.primaryOf(context),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '输入英文单词，回车添加',
                  hintStyle: TextStyle(
                    color: AppColors.text3(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                  ),
                  suffixIcon: hasText
                      ? IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: () {
                            _input.clear();
                            setState(() {});
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppColors.text3(context),
                          ),
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 5),
          _ActionPill(
            asset: canAdd
                ? 'assets/icons/icon-add.png'
                : 'assets/icons/icon-add-disabled.png',
            enabled: canAdd,
            primary: true,
            loading: _adding && !batching,
            onTap: canAdd ? () => _add(store) : null,
          ),
          const SizedBox(width: 4),
          _ActionPill(
            asset: 'assets/icons/icon-batch.png',
            enabled: !busy,
            onTap: busy ? null : () => _batchAdd(context, store),
          ),
        ],
      ),
    );
  }

  Widget _buildLetterNav(WordStore store) {
    final letters = ['', ...store.categories.map((c) => c.letter)];
    return SizedBox(
      key: _letterNavKey,
      height: 44,
      child: ListView.separated(
        controller: _letterScroll,
        primary: false,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: letters.length,
        separatorBuilder: (_, _) => const SizedBox(width: _letterGap),
        itemBuilder: (context, i) {
          final letter = letters[i];
          final label = letter.isEmpty ? '全部' : letter;
          final on = _activeLetter == letter;
          final isAll = letter.isEmpty;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _activeLetter = letter;
                _heroCollapsed = false;
                if (_scroll.hasClients) _scroll.jumpTo(0);
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _nudgeLetterNav(context, letter);
              });
            },
            child: Container(
              key: ValueKey('letter-chip-$letter'),
              width: isAll ? null : _letterChipSize,
              height: _letterChipSize,
              padding: isAll
                  ? const EdgeInsets.symmetric(horizontal: 14)
                  : EdgeInsets.zero,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on
                    ? AppColors.primaryOf(context)
                    : (AppColors.isDark(context)
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.white.withValues(alpha: 0.92)),
                shape: isAll ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: isAll ? BorderRadius.circular(999) : null,
                border: Border.all(
                  color: on
                      ? AppColors.primaryOf(context)
                      : AppColors.border(context),
                ),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.22),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isAll ? 12 : 13,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : AppColors.text2(context),
                    height: 1, // ← 关键：消除文字上下留白
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 点到可视区左右边缘时，向内挪约 2 个字母
  void _nudgeLetterNav(BuildContext chipContext, String letter) {
    try {
      if (!_letterScroll.hasClients) return;
      final navBox =
          _letterNavKey.currentContext?.findRenderObject() as RenderBox?;
      // itemBuilder 的 context 在 setState 后可能失效，用 key 再找一次
      Element? chipEl;
      void visitor(Element el) {
        if (chipEl != null) return;
        if (el.widget.key == ValueKey('letter-chip-$letter')) {
          chipEl = el;
          return;
        }
        el.visitChildren(visitor);
      }

      _letterNavKey.currentContext?.visitChildElements(visitor);
      final chipBox = (chipEl?.findRenderObject() ??
          chipContext.findRenderObject()) as RenderBox?;
      if (navBox == null ||
          chipBox == null ||
          !navBox.hasSize ||
          !chipBox.hasSize) {
        return;
      }

      final nav = navBox.localToGlobal(Offset.zero) & navBox.size;
      final chip = chipBox.localToGlobal(Offset.zero) & chipBox.size;
      final unit = _letterChipSize + _letterGap;
      final edge = unit * 0.85;
      final step = unit * 2;

      final rightGap = nav.right - chip.right;
      final leftGap = chip.left - nav.left;
      final offset = _letterScroll.offset;
      double? target;
      if (rightGap < edge) {
        target = offset + step;
      } else if (leftGap < edge) {
        target = (offset - step).clamp(0.0, double.infinity);
      }
      if (target == null) return;
      target = target.clamp(0.0, _letterScroll.position.maxScrollExtent);
      if ((target - offset).abs() < 1) return;
      _letterScroll.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  Future<void> _add(WordStore store) async {
    final word = _input.text.trim();
    if (word.isEmpty || _adding || _batchTotal != null) return;
    setState(() => _adding = true);
    try {
      await store.lookupAndAdd(word);
      _input.clear();
      if (mounted) {
        await showAddSuccessDialog(
          context,
          message: '已添加「$word」，释义后台获取中',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('添加失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _batchAdd(BuildContext context, WordStore store) async {
    final lines = await showDialog<List<String>>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (ctx) => const _BatchAddDialog(),
    );
    if (lines == null || lines.isEmpty || !context.mounted) return;
    setState(() {
      _batchDone = 0;
      _batchTotal = lines.length;
    });
    var n = 0;
    for (var i = 0; i < lines.length; i++) {
      try {
        await store.lookupAndAdd(lines[i]);
        n++;
      } catch (_) {}
      if (!mounted) return;
      setState(() => _batchDone = i + 1);
    }
    if (!mounted) return;
    setState(() {
      _batchDone = null;
      _batchTotal = null;
    });
    await showAddSuccessDialog(
      this.context,
      message: n == lines.length
          ? '已成功添加 $n 个单词'
          : '成功 $n 个，共尝试 ${lines.length} 个',
    );
  }

  Future<void> _confirmDelete(BuildContext context, String word) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final dark = AppColors.isDark(ctx);
        final primary = AppColors.primaryOf(ctx);
        return AlertDialog(
          backgroundColor: AppColors.surface(ctx),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          title: Text(
            '删除单词',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.text(ctx),
            ),
          ),
          content: Text(
            '确定删除「$word」？',
            style: TextStyle(fontSize: 14, color: AppColors.text2(ctx)),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : AppColors.lightChip,
                foregroundColor:
                    dark ? AppColors.darkText2 : AppColors.lightText2,
                minimumSize: const Size(64, 30),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消', style: TextStyle(fontSize: 13)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(64, 30),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除', style: TextStyle(fontSize: 13)),
            ),
          ],
        );
      },
    );
    if (ok == true && context.mounted) {
      await context.read<WordStore>().deleteWord(word);
    }
  }

  Future<void> _showWord(BuildContext context, WordItem w) async {
    final store = context.read<WordStore>();
    final updated = await showWordDetailDialog(context, word: w);
    if (updated == null || !mounted) return;
    try {
      await store.updateWord(updated);
      if (!mounted) return;
      showCenterToast(context, message: '已更新「${updated.word}」');
    } catch (e) {
      if (!mounted) return;
      showCenterToast(context, message: '保存失败: $e');
    }
  }
}

/// 轻量批量添加弹窗（对齐 UniApp，去掉臃肿 AlertDialog）
class _BatchAddDialog extends StatefulWidget {
  const _BatchAddDialog();

  @override
  State<_BatchAddDialog> createState() => _BatchAddDialogState();
}

class _BatchAddDialogState extends State<_BatchAddDialog> {
  final _controller = TextEditingController();

  List<String> get _parsed {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in _controller.text.split(RegExp(r'[\s,，、;；\n\r\t]+'))) {
      final w = raw.trim();
      if (w.isEmpty) continue;
      // 允许 etc. / e.g. / i.e. 等缩写
      if (!RegExp(r"^[a-zA-Z][a-zA-Z\-']*(?:\.[a-zA-Z\-']+)*\.?$").hasMatch(w)) {
        continue;
      }
      final key = w.toLowerCase();
      if (seen.add(key)) out.add(w);
    }
    return out;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = _parsed.length;
    return Dialog(
      backgroundColor: AppColors.surface(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '批量添加',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text(context),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              minLines: 4,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.text(context),
              ),
              cursorColor: AppColors.primaryOf(context),
              decoration: InputDecoration(
                hintText: '空格 / 逗号 / 换行分隔',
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
            if (count > 0) ...[
              const SizedBox(height: 8),
              Text(
                '将添加 $count 个',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.text2(context),
                        side: BorderSide(color: AppColors.border(context)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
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
                      onPressed: count == 0
                          ? null
                          : () => Navigator.pop(context, _parsed),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryOf(context),
                        disabledBackgroundColor:
                            AppColors.primaryOf(context).withValues(alpha: 0.35),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('添加'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _IconRound extends StatelessWidget {
  const _IconRound({
    required this.asset,
    this.onTap,
    this.size = 40,
  });

  final String asset;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.chip(context),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Image.asset(asset, width: size * 0.42, height: size * 0.42),
          ),
        ),
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.asset,
    this.onTap,
    this.enabled = true,
    this.primary = false,
    this.loading = false,
  });

  final String asset;
  final VoidCallback? onTap;
  final bool enabled;
  final bool primary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final active = loading || enabled;
    final bg = !active
        ? AppColors.chip(context).withValues(alpha: 0.55)
        : primary
            ? AppColors.primaryOf(context)
            : AppColors.chip(context);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: (!loading && enabled) ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: kAppInputHeight,
          height: kAppInputHeight,
          child: Center(
            child: loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: primary ? Colors.white : AppColors.primaryOf(context),
                    ),
                  )
                : Image.asset(
                    asset,
                    width: 20,
                    height: 20,
                    color: primary && enabled ? Colors.white : null,
                    colorBlendMode:
                        primary && enabled ? BlendMode.srcIn : null,
                  ),
          ),
        ),
      ),
    );
  }
}

/// 批量添加右下角进度浮窗
class _BatchProgressChip extends StatelessWidget {
  const _BatchProgressChip({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final progress = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    return Material(
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(16),
      color: dark ? AppColors.darkSurface : Colors.white,
      child: Container(
        width: 168,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.border(context).withValues(alpha: 0.85),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.primaryOf(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '正在添加',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text(context),
                    ),
                  ),
                ),
                Text(
                  '$done/$total',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: dark
                    ? const Color(0xFF3A342C)
                    : const Color(0xFFF0E4D8),
                color: AppColors.primaryOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBlock extends StatefulWidget {
  const _CategoryBlock({
    required this.category,
    required this.onDeleteWord,
    required this.onTapWord,
  });

  final LetterCategory category;
  final ValueChanged<String> onDeleteWord;
  final ValueChanged<WordItem> onTapWord;

  @override
  State<_CategoryBlock> createState() => _CategoryBlockState();
}

class _CategoryBlockState extends State<_CategoryBlock> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final radius = BorderRadius.circular(14);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: radius,
        border: Border.all(color: AppColors.border(context), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Column(
          children: [
            Material(
              color: AppColors.soft(context),
              child: InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      // 1. 首字母标签（渐变背景）
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), // 略微增加纵向 padding 补偿
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.primaryOf(context), AppColors.primary2],
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          category.letter,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            // 移除 height: 1，改用下方 strutStyle
                          ),
                          strutStyle: const StrutStyle(
                            fontSize: 12,
                            height: 0.8, // 保留正常行高，不贴底
                            leading: 0.5, // 上下均分留白，实现视觉居中
                            forceStrutHeight: true,
                          ),
                        ),
                      ),
                      SizedBox(width: 2,),
                      // 2. "X 个" 数量标签（chip 背景）
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.chip(context),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${category.words.length} 个',
                          style: TextStyle(
                            color: AppColors.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                          strutStyle: const StrutStyle(
                            fontSize: 11,
                            height: 1,
                            leading: 0.4,
                            forceStrutHeight: true,
                          ),
                        ),
                      ),
                      const Spacer(),
                      AnimatedRotation(
                        turns: _expanded ? 0 : -0.25,
                        duration: const Duration(milliseconds: 180),
                        child: Image.asset(
                          'assets/icons/icon-chevron-down.png',
                          width: 14,
                          height: 14,
                          color: AppColors.text3(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: Padding(
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final gap = 8.0;
                    final w = (constraints.maxWidth - gap) / 2;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final word in category.words)
                          SizedBox(
                            width: w,
                            child: _WordTile(
                              word: word,
                              onTap: () => widget.onTapWord(word),
                              onLongPress: () => widget.onDeleteWord(word.word),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              secondChild: const SizedBox(width: double.infinity),
              crossFadeState:
                  _expanded ? CrossFadeState.showFirst : CrossFadeState.showSecond,
              duration: const Duration(milliseconds: 200),
              sizeCurve: Curves.easeOutCubic,
            ),
          ],
        ),
      ),
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({
    required this.word,
    required this.onTap,
    required this.onLongPress,
  });

  final WordItem word;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final borderColor = AppColors.isDark(context)
        ? AppColors.darkBorder
        : AppColors.lightBorderSoft;
    return Material(
      color: AppColors.card(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      word.word,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        height: 1.2,
                        color: AppColors.text(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (word.pos.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.isDark(context)
                            ? const Color(0xFF4A453F)
                            : AppColors.lightPosBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        word.pos,
                        textAlign: TextAlign.center,
                        textHeightBehavior: const TextHeightBehavior(
                          applyHeightToFirstAscent: false,
                          applyHeightToLastDescent: false,
                        ),
                        strutStyle: const StrutStyle(
                          fontSize: 10,
                          height: 1,
                          forceStrutHeight: true,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                        style: TextStyle(
                          fontSize: 10,
                          height: 1,
                          color: AppColors.isDark(context)
                              ? const Color(0xFFD0C8BE)
                              : AppColors.lightPosText,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (word.phonetic.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  word.phonetic,
                  style: const TextStyle(fontSize: 12, color: AppColors.accent),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                word.meaning.isEmpty ? '—' : word.meaning,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppColors.text2(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
