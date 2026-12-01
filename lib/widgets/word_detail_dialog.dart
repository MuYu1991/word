import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/word.dart';
import '../providers/word_store.dart';
import '../screens/blocked_screen.dart';
import '../services/api_service.dart';
import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import 'center_toast.dart';
import 'speak_icon.dart';

/// UniApp 查看/编辑单词弹窗：取消 | 修改/保存
Future<WordItem?> showWordDetailDialog(
  BuildContext context, {
  required WordItem word,
}) {
  return showDialog<WordItem>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => _WordDetailDialog(word: word),
  );
}

class _WordDetailDialog extends StatefulWidget {
  const _WordDetailDialog({required this.word});

  final WordItem word;

  @override
  State<_WordDetailDialog> createState() => _WordDetailDialogState();
}

class _WordDetailDialogState extends State<_WordDetailDialog> {
  late bool _editing;
  late final TextEditingController _phonetic;
  late final TextEditingController _pos;
  late final TextEditingController _meaning;
  bool _examplesLoading = true;
  String? _examplesError;
  List<Map<String, dynamic>> _examples = const [];
  String _dictAudioUrl = '';

  @override
  void initState() {
    super.initState();
    _editing = false;
    _phonetic = TextEditingController(text: widget.word.phonetic);
    _pos = TextEditingController(text: widget.word.pos);
    _meaning = TextEditingController(text: widget.word.meaning);
    _loadExamples();
  }

  Future<void> _loadExamples() async {
    setState(() {
      _examplesLoading = true;
      _examplesError = null;
    });
    try {
      final api = context.read<ApiService>();
      final data = await api.fetchExamples(widget.word.word);
      if (!mounted) return;
      final list = (data?['examples'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => '${e['sentence'] ?? ''}'.trim().isNotEmpty)
          .toList();
      setState(() {
        _examples = list;
        _dictAudioUrl = '${data?['audioUrl'] ?? ''}'.trim();
        _examplesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _examplesError = '例句加载失败';
        _examplesLoading = false;
      });
    }
  }

  Future<void> _play(String url, {String playKey = ''}) async {
    try {
      await context.read<AudioService>().playUrl(url, playKey: playKey);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('发音播放失败')),
      );
    }
  }

  Future<void> _playExample(String sentence) async {
    final text = sentence.trim();
    if (text.isEmpty) return;
    try {
      final api = context.read<ApiService>();
      await context.read<AudioService>().playSentence(
            text,
            apiBase: api.base,
            playKey: AudioService.examplePlayKey(text),
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('例句播放失败')),
      );
    }
  }

  @override
  void dispose() {
    _phonetic.dispose();
    _pos.dispose();
    _meaning.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _editing ? '编辑单词' : '查看单词',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text(context),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.word.word,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text(context),
                ),
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_editing) ...[
                        _viewField(
                          context,
                          label: '音标',
                          value: widget.word.phonetic.isEmpty
                              ? '暂无音标'
                              : widget.word.phonetic,
                          accent: true,
                          trailing: InkWell(
                            onTap: () async {
                              if (_dictAudioUrl.isNotEmpty) {
                                await _play(
                                  _dictAudioUrl,
                                  playKey: widget.word.word,
                                );
                              } else {
                                try {
                                  await context
                                      .read<AudioService>()
                                      .playWord(widget.word.word);
                                } catch (_) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('发音播放失败')),
                                  );
                                }
                              }
                            },
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: SpeakIcon(
                                word: widget.word.word,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                        _viewField(
                          context,
                          label: '词性',
                          value: widget.word.pos.isEmpty
                              ? '暂无词性'
                              : widget.word.pos,
                        ),
                        _viewField(
                          context,
                          label: '释义',
                          value: widget.word.meaning.isEmpty
                              ? '暂无释义'
                              : widget.word.meaning,
                          tall: true,
                        ),
                        _examplesSection(context),
                      ] else ...[
                        _editField(context, '音标', _phonetic, hint: '/ˈæp.əl/'),
                        _editField(context, '词性', _pos, hint: 'n / v / adj'),
                        _editField(
                          context,
                          '释义',
                          _meaning,
                          hint: '中文释义',
                          maxLines: 4,
                        ),
                      ],
                      if (!_editing) ...[
                        const SizedBox(height: 4),
                        Builder(
                          builder: (context) {
                            final store = context.watch<WordStore>();
                            final blocked =
                                store.isWordBlocked(widget.word.word);
                            return OutlinedButton.icon(
                              onPressed: () async {
                                if (blocked) {
                                  await store.unblockWord(widget.word.word);
                                  if (!context.mounted) return;
                                  showCenterToast(
                                    context,
                                    message: '已解除屏蔽「${widget.word.word}」',
                                  );
                                  setState(() {});
                                  return;
                                }
                                await showBlockWordDialog(
                                  context,
                                  word: widget.word.word,
                                );
                                if (mounted) setState(() {});
                              },
                              icon: blocked
                                  ? Icon(
                                      Icons.lock_open_rounded,
                                      size: 18,
                                      color: AppColors.primaryOf(context),
                                    )
                                  : Image.asset(
                                      iconForTheme(context, 'pb'),
                                      width: 18,
                                      height: 18,
                                    ),
                              label: Text(blocked ? '解除屏蔽' : '屏蔽此词'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryOf(context),
                                side: BorderSide(
                                  color: AppColors.primary
                                      .withValues(alpha: 0.35),
                                ),
                                minimumSize: const Size(0, 40),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.text2(context),
                        side: BorderSide(color: AppColors.border(context)),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (!_editing) {
                          setState(() => _editing = true);
                          return;
                        }
                        Navigator.pop(
                          context,
                          widget.word.copyWith(
                            phonetic: _phonetic.text.trim(),
                            pos: _pos.text.trim(),
                            meaning: _meaning.text.trim(),
                            updatedAt: DateTime.now().millisecondsSinceEpoch,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryOf(context),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(_editing ? '保存' : '修改'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _examplesSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '例句',
            style: TextStyle(fontSize: 12, color: AppColors.text3(context)),
          ),
          const SizedBox(height: 6),
          if (_examplesLoading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primaryOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '加载例句…',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.text3(context),
                    ),
                  ),
                ],
              ),
            )
          else if (_examplesError != null)
            Text(
              _examplesError!,
              style: TextStyle(fontSize: 13, color: AppColors.text3(context)),
            )
          else if (_examples.isEmpty)
            Text(
              '暂无例句',
              style: TextStyle(fontSize: 13, color: AppColors.text3(context)),
            )
          else
            ..._examples.take(12).map((e) => _exampleTile(context, e)),
        ],
      ),
    );
  }

  Widget _exampleTile(BuildContext context, Map<String, dynamic> e) {
    final sentence = '${e['sentence'] ?? ''}'.trim();
    final translation = '${e['translation'] ?? ''}'.trim();
    final source = '${e['source'] ?? ''}';
    final sourceLabel = source == 'tatoeba'
        ? 'Tatoeba'
        : source == 'dictionary'
            ? '词典'
            : source;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppColors.soft(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sentence,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: AppColors.text(context),
                  ),
                ),
                if (translation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    translation,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.text2(context),
                    ),
                  ),
                ],
                if (sourceLabel.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    sourceLabel,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.text3(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (sentence.isNotEmpty)
            InkWell(
              onTap: () => _playExample(sentence),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: SpeakIcon(
                  word: AudioService.examplePlayKey(sentence),
                  size: 22,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _viewField(
    BuildContext context, {
    required String label,
    required String value,
    bool accent = false,
    bool tall = false,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(fontSize: 12, color: AppColors.text3(context)),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            constraints: tall ? const BoxConstraints(minHeight: 56) : null,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.soft(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: accent ? 15 : 14,
                height: 1.45,
                color: accent ? AppColors.accent : AppColors.text(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editField(
    BuildContext context,
    String label,
    TextEditingController controller, {
    String? hint,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: AppColors.text3(context)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            maxLines: maxLines,
            decoration: InputDecoration(
              hintText: hint,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
