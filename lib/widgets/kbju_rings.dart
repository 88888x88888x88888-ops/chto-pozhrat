import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class MacroRingTile extends StatelessWidget {
  final String label;
  final double current;
  final double target;
  final String unit;
  final Color color;

  const MacroRingTile({
    super.key,
    required this.label,
    required this.current,
    required this.target,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pct = target <= 0 ? 0.0 : (current / target).clamp(0.0, 1.4);
    final over = target > 0 && current > target * 1.05;
    final drawColor = over ? AppColors.rose : color;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x0DFFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: CustomPaint(
              painter: _RingPainter(
                progress: pct.clamp(0.0, 1.0),
                color: drawColor,
              ),
              child: Center(
                child: Text(
                  '${(pct * 100).round()}%',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: drawColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${current.round()} / ${target.round()} $unit',
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      color: AppColors.textTitle,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _RingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;
    final bgPaint = Paint()
      ..color = const Color(0x1FFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class WeightTrendChart extends StatelessWidget {
  final List<({String dateIso, double weightKg})> points;
  final double? targetKg;

  const WeightTrendChart({
    super.key,
    required this.points,
    this.targetKg,
  });

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return const SizedBox(
        height: 110,
        child: Center(
          child: Text(
            '—',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ),
      );
    }
    return SizedBox(
      height: 130,
      width: double.infinity,
      child: CustomPaint(
        painter: _WeightChartPainter(points: points, targetKg: targetKg),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  final List<({String dateIso, double weightKg})> points;
  final double? targetKg;

  _WeightChartPainter({required this.points, this.targetKg});

  @override
  void paint(Canvas canvas, Size size) {
    final vals = [
      ...points.map((p) => p.weightKg),
      if (targetKg != null && targetKg! > 0) targetKg!,
    ];
    var minV = vals.reduce(math.min) - 1.5;
    var maxV = vals.reduce(math.max) + 1.5;
    if ((maxV - minV).abs() < 2) {
      minV -= 1;
      maxV += 1;
    }

    const leftPad = 36.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 20.0;
    final w = math.max(10.0, size.width - leftPad - rightPad);
    final h = math.max(10.0, size.height - topPad - bottomPad);

    double yFor(double v) =>
        topPad + h * (1.0 - ((v - minV) / (maxV - minV)));

    final gridPaint = Paint()
      ..color = const Color(0x16FFFFFF)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = topPad + h * (i / 2.0);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + w, y), gridPaint);
    }

    if (targetKg != null && targetKg! > 0) {
      final ty = yFor(targetKg!);
      final targetPaint = Paint()
        ..color = AppColors.emerald.withValues(alpha: 0.55)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(leftPad, ty), Offset(leftPad + w, ty), targetPaint);
    }

    final linePaint = Paint()
      ..color = AppColors.cyan
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final offsets = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? leftPad + w / 2
          : leftPad + w * (i / (points.length - 1));
      final y = yFor(points[i].weightKg);
      offsets.add(Offset(x, y));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (offsets.length >= 2) {
      canvas.drawPath(path, linePaint);
    }

    final dotPaint = Paint()..color = AppColors.cyan;
    for (final pt in offsets) {
      canvas.drawCircle(pt, 3.6, dotPaint);
    }

    final tp = TextPainter(textDirection: TextDirection.ltr);
    void drawLbl(String text, Offset pos, Color color) {
      tp.text = TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 10.5),
      );
      tp.layout();
      tp.paint(canvas, pos);
    }

    drawLbl(maxV.toStringAsFixed(1), const Offset(0, topPad - 6), AppColors.textMuted);
    drawLbl(minV.toStringAsFixed(1), Offset(0, topPad + h - 6), AppColors.textMuted);
    if (points.isNotEmpty) {
      drawLbl(points.first.dateIso.substring(5), Offset(leftPad, topPad + h + 4), AppColors.textMuted);
      if (points.length > 1) {
        drawLbl(points.last.dateIso.substring(5), Offset(leftPad + w - 28, topPad + h + 4), AppColors.textMuted);
      }
    }
  }

  @override
  bool shouldRepaint(_WeightChartPainter old) =>
      old.points != points || old.targetKg != targetKg;
}
