import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/audio_service.dart';
import '../theme/app_theme.dart'; // ✅ 确保导入 AppColors

class SpeakIcon extends StatefulWidget {
  const SpeakIcon({
    super.key,
    required this.word,
    this.size = 22,
  });

  final String word;
  final double size;

  static List<String> framesFor(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final suffix = isDark ? '-dark' : '';
    return [
      'assets/icons/icon-speaker-1$suffix.png',
      'assets/icons/icon-speaker-2$suffix.png',
      'assets/icons/icon-speaker-3$suffix.png',
    ];
  }

  @override
  State<SpeakIcon> createState() => _SpeakIconState();
}

class _SpeakIconState extends State<SpeakIcon> {
  int _frame = 0;
  Timer? _timer;
  AudioService? _audio;
  late List<String> _frames;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _frames = SpeakIcon.framesFor(context); // ✅ 主题切换时自动更新
    final audio = context.read<AudioService>();
    if (!identical(_audio, audio)) {
      _audio?.removeListener(_onAudio);
      _audio = audio;
      _audio!.addListener(_onAudio);
      _syncAnim();
    }
  }

  @override
  void didUpdateWidget(covariant SpeakIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word != widget.word) _syncAnim();
  }

  @override
  void dispose() {
    _audio?.removeListener(_onAudio);
    _timer?.cancel();
    super.dispose();
  }

  void _onAudio() {
    if (!mounted) return;
    _syncAnim();
  }

  void _syncAnim() {
    final playing = _audio?.isPlaying(widget.word) ?? false;
    if (playing) {
      _timer ??= Timer.periodic(const Duration(milliseconds: 220), (_) {
        if (!mounted) return;
        setState(() => _frame = (_frame + 1) % _frames.length);
      });
    } else {
      _timer?.cancel();
      _timer = null;
      if (_frame != 0 && mounted) setState(() => _frame = 0);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final playing = context.watch<AudioService>().isPlaying(widget.word);
    final asset = playing ? _frames[_frame % _frames.length] : _frames.first;
    return Image.asset(asset, width: widget.size, height: widget.size);
  }
}