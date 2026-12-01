import 'package:flutter/material.dart';

import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../utils/quotes.dart';

/// 打卡弹窗：已打卡 / 未打卡
Future<void> showCheckInDialog(
  BuildContext context, {
  required bool checkedIn,
  int streakDays = 0,
  VoidCallback? onPrimary,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭打卡弹窗',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, anim, secondary) {
      return CheckInDialog(
        checkedIn: checkedIn,
        streakDays: streakDays,
        onPrimary: () {
          Navigator.of(ctx).pop();
          onPrimary?.call();
        },
        onClose: () => Navigator.of(ctx).pop(),
      );
    },
    transitionBuilder: (ctx, anim, secondary, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class CheckInDialog extends StatefulWidget {
  const CheckInDialog({
    super.key,
    required this.checkedIn,
    this.streakDays = 0,
    this.onPrimary,
    this.onClose,
  });

  final bool checkedIn;
  final int streakDays;
  final VoidCallback? onPrimary;
  final VoidCallback? onClose;

  @override
  State<CheckInDialog> createState() => _CheckInDialogState();
}

class _CheckInDialogState extends State<CheckInDialog> {
  late String _quote;

  @override
  void initState() {
    super.initState();
    _quote = dailyQuote(seed: 42);
    if (widget.checkedIn) {
      _loadQuote();
    }
  }

  Future<void> _loadQuote() async {
    final q = await QuoteService.fetchMotivational(maxLength: 40);
    if (!mounted) return;
    setState(() => _quote = q);
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final checkedIn = widget.checkedIn;
    final streakDays = widget.streakDays;
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 320,
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
          decoration: BoxDecoration(
            color: dark ? AppColors.darkSurface : Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
                blurRadius: 36,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onClose,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 22,
                    color: AppColors.text3(context),
                  ),
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -6),
                child: Image.asset(
                  checkedIn ? 'assets/check.png' : 'assets/no-check.png',
                  width: 168,
                  height: 168,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                checkedIn ? '打卡成功!' : '今日还未打卡',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.text(context),
                ),
              ),
              const SizedBox(height: 10),
              if (checkedIn)
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.4,
                      color: AppColors.text2(context),
                    ),
                    children: [
                      const TextSpan(text: '你已连续打卡 '),
                      TextSpan(
                        text: '$streakDays',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryOf(context),
                        ),
                      ),
                      const TextSpan(text: ' 天'),
                    ],
                  ),
                  textAlign: TextAlign.center,
                )
              else
                Text(
                  '每天坚持一点点，积累属于自己的词汇宝藏！',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: AppColors.text2(context),
                  ),
                ),
              if (checkedIn) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF3A2A1A)
                        : const Color(0xFFFFF1E6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    // 单行时与奖杯图标垂直居中；多行仍相对图标居中对齐
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/jiangbei.png',
                        width: 36,
                        height: 36,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _quote,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                            color: dark
                                ? const Color(0xFFE8D5C4)
                                : const Color(0xFF9A4A12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primaryOf(context),
                        AppColors.isDark(context)
                            ? AppColors.darkPrimary
                            : AppColors.primary2,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: widget.onPrimary ?? widget.onClose,
                      child: Center(
                        child: Text(
                          checkedIn ? '我知道了' : '立即去打卡',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
