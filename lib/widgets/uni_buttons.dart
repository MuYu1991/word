import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.ghost = false,
    this.warn = false,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool ghost;
  final bool warn;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bg = ghost
        ? AppColors.surface(context)
        : warn
            ? AppColors.warn
            : AppColors.primaryOf(context);
    final fg = ghost ? AppColors.text(context) : Colors.white;

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: ghost
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border(context)),
                  )
                : null,
            child: Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SplitActionRow extends StatelessWidget {
  const SplitActionRow({
    super.key,
    required this.leftLabel,
    required this.rightLabel,
    this.onLeft,
    this.onRight,
    this.leftEnabled = true,
    this.rightIcon,
    this.rightActive = false,
  });

  final String leftLabel;
  final String rightLabel;
  final VoidCallback? onLeft;
  final VoidCallback? onRight;
  final bool leftEnabled;
  final Widget? rightIcon;
  final bool rightActive;

  static const _radius = 12.0;
  static const _borderW = 1.5;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.primaryOf(context);
    final innerR = _radius - _borderW;

    return SizedBox(
      height: 42,
      child: CustomPaint(
        painter: _SplitBorderPainter(
          color: p,
          radius: _radius,
          strokeWidth: _borderW,
        ),
        child: Padding(
          padding: const EdgeInsets.all(_borderW),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(innerR),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Material(
                    color: p,
                    child: InkWell(
                      onTap: leftEnabled ? onLeft : null,
                      child: Opacity(
                        opacity: leftEnabled ? 1 : 0.45,
                        child: Center(
                          child: Text(
                            leftLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(width: _borderW, color: p),
                Expanded(
                  child: Material(
                    color: rightActive
                        ? AppColors.chip(context)
                        : AppColors.surface(context),
                    child: InkWell(
                      onTap: onRight,
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (rightIcon != null) ...[
                              rightIcon!,
                              const SizedBox(width: 6),
                            ],
                            Text(
                              rightLabel,
                              style: TextStyle(
                                color: p,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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

/// 外框单独绘制，避免 clip 吃掉右侧圆角描边
class _SplitBorderPainter extends CustomPainter {
  _SplitBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..isAntiAlias = true;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SplitBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
