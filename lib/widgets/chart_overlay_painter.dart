import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/candle.dart';
import '../models/chart_overlay.dart';

/// Per-layer toggles for the SMC / Quant overlay rendered on CandlestickChart.
class ChartOverlayLayerConfig {
  final bool showVolumeProfile;
  final bool showZones;
  final bool showStructures;
  final bool showLiquidity;
  final bool showProjection;
  final bool showAnnotation;

  const ChartOverlayLayerConfig({
    this.showVolumeProfile = true,
    this.showZones = true,
    this.showStructures = true,
    this.showLiquidity = true,
    this.showProjection = true,
    this.showAnnotation = true,
  });

  int get activeCount => [
        showVolumeProfile,
        showZones,
        showStructures,
        showLiquidity,
        showProjection,
        showAnnotation,
      ].where((e) => e).length;

  ChartOverlayLayerConfig copyWith({
    bool? showVolumeProfile,
    bool? showZones,
    bool? showStructures,
    bool? showLiquidity,
    bool? showProjection,
    bool? showAnnotation,
  }) =>
      ChartOverlayLayerConfig(
        showVolumeProfile: showVolumeProfile ?? this.showVolumeProfile,
        showZones: showZones ?? this.showZones,
        showStructures: showStructures ?? this.showStructures,
        showLiquidity: showLiquidity ?? this.showLiquidity,
        showProjection: showProjection ?? this.showProjection,
        showAnnotation: showAnnotation ?? this.showAnnotation,
      );
}

/// Efficient, clip-safe SMC overlay renderer shared by `_CandlePainter`
/// and standalone [ChartOverlayPainter].
class ChartOverlayRenderer {
  const ChartOverlayRenderer._();

  static const Color _pocGold = Color(0xFFF59E0B);
  static const Color _demandTeal = Color(0xFF10B981);
  static const Color _supplyRed = Color(0xFFEF4444);
  static const Color _liqBlue = Color(0xFF3B82F6);

  static void paint({
    required Canvas canvas,
    required Size size,
    required ChartOverlayBundle bundle,
    required ChartOverlayLayerConfig config,
    required List<Candle> candles,
    required int leftIndex,
    required int rightIndex,
    required double barW,
    required double chartW,
    required double topPad,
    required double bottomPad,
    required double lo,
    required double range,
    required double? livePrice,
    double? activeTp1,
    double? activeTp2,
    bool activeIsBuy = true,
  }) {
    if (bundle.isEmpty || candles.isEmpty || chartW <= 10 || range <= 0) return;

    final plotH = math.max(1.0, size.height - topPad - bottomPad);
    double py(double p) => topPad + plotH - ((p - lo) / range * plotH);
    double px(int i) => (i - leftIndex) * barW + barW / 2;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, topPad, chartW, plotH));

    if (config.showVolumeProfile) {
      _paintVolumeProfile(canvas, bundle.volumeProfile, chartW, topPad, plotH, py);
    }
    if (config.showZones) {
      _paintZones(canvas, bundle.zones, candles, chartW, px, py);
    }
    if (config.showStructures) {
      _paintStructures(canvas, bundle.structures, candles, chartW, topPad, plotH, px, py);
    }
    if (config.showLiquidity) {
      _paintLiquidity(
        canvas,
        bundle.liquidity,
        chartW,
        topPad,
        plotH,
        py,
        livePrice,
        bundle.trend,
        activeTp1,
        activeTp2,
        activeIsBuy,
      );
    }
    if (config.showProjection) {
      _paintProjection(
        canvas,
        bundle.projection,
        candles.length - 1,
        chartW,
        topPad,
        plotH,
        px,
        py,
      );
    }
    if (config.showAnnotation && bundle.annotations.isNotEmpty) {
      _paintQuantCard(canvas, bundle.annotations.first, chartW, topPad);
    }

    canvas.restore();
  }

  static int _indexForTs(List<Candle> candles, int ts) {
    if (ts <= 0 || candles.isEmpty) return 0;
    var lo = 0;
    var hi = candles.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (candles[mid].time < ts) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  static void _paintVolumeProfile(
    Canvas canvas,
    VolumeProfileData vp,
    double chartW,
    double topPad,
    double plotH,
    double Function(double) py,
  ) {
    if (vp.bins.isEmpty) return;
    double maxVol = 0;
    for (final b in vp.bins) {
      if (b.totalVol > maxVol) maxVol = b.totalVol;
    }
    if (maxVol <= 0) return;

    final maxW = chartW * 0.22;
    final binStep = vp.bins.length >= 2
        ? (vp.bins[1].price - vp.bins[0].price).abs()
        : 0.5;
    final buyPaint = Paint()..color = _demandTeal.withValues(alpha: 0.22);
    final sellPaint = Paint()..color = _supplyRed.withValues(alpha: 0.22);

    for (final b in vp.bins) {
      final yTop = py(b.price + binStep * 0.45);
      final yBot = py(b.price - binStep * 0.45);
      if (yBot < topPad || yTop > topPad + plotH) continue;
      final h = math.max(1.5, (yBot - yTop).abs());
      final bw = (b.buyVol / maxVol) * maxW;
      final sw = (b.sellVol / maxVol) * maxW;
      if (bw > 0.5) {
        canvas.drawRect(Rect.fromLTWH(0, yTop, bw, h), buyPaint);
      }
      if (sw > 0.5) {
        canvas.drawRect(Rect.fromLTWH(bw, yTop, sw, h), sellPaint);
      }
    }

    if (vp.vah > 0) {
      final y = py(vp.vah);
      if (y >= topPad && y <= topPad + plotH) {
        _drawDashedLine(
          canvas,
          Offset(0, y),
          Offset(chartW, y),
          _pocGold.withValues(alpha: 0.35),
          0.9,
          dash: 4,
          gap: 4,
        );
        _drawPill(canvas, 'VAH', Offset(4, y - 13), _pocGold.withValues(alpha: 0.18), _pocGold);
      }
    }
    if (vp.val > 0) {
      final y = py(vp.val);
      if (y >= topPad && y <= topPad + plotH) {
        _drawDashedLine(
          canvas,
          Offset(0, y),
          Offset(chartW, y),
          _pocGold.withValues(alpha: 0.35),
          0.9,
          dash: 4,
          gap: 4,
        );
        _drawPill(canvas, 'VAL', Offset(4, y + 2), _pocGold.withValues(alpha: 0.18), _pocGold);
      }
    }
    if (vp.poc > 0) {
      final y = py(vp.poc);
      if (y >= topPad && y <= topPad + plotH) {
        _drawDashedLine(
          canvas,
          Offset(0, y),
          Offset(chartW, y),
          _pocGold.withValues(alpha: 0.90),
          1.3,
          dash: 6,
          gap: 3,
        );
        final txt = 'POC ${vp.poc.toStringAsFixed(2)}';
        final w = _measureTextWidth(txt, 9.5);
        _drawPill(
          canvas,
          txt,
          Offset(math.max(4, chartW - w - 12), y - 7),
          const Color(0xCC2C2109),
          _pocGold,
          border: _pocGold.withValues(alpha: 0.7),
        );
      }
    }
  }

  static void _paintZones(
    Canvas canvas,
    List<SmcZone> zones,
    List<Candle> candles,
    double chartW,
    double Function(int) px,
    double Function(double) py,
  ) {
    for (final z in zones) {
      if (z.high <= z.low) continue;
      final startIdx = _indexForTs(candles, z.startTs);
      final x1 = px(startIdx).clamp(0.0, chartW - 8.0);
      final y1 = py(z.high);
      final y2 = py(z.low);
      final rect = Rect.fromLTRB(x1, math.min(y1, y2), chartW, math.max(y1, y2));

      Color base;
      if (z.type == 'SUPPLY') {
        base = _supplyRed;
      } else if (z.type == 'DEMAND') {
        base = _demandTeal;
      } else {
        base = z.direction == 'bear' ? _pocGold : _liqBlue;
      }

      final fill = Paint()..color = base.withValues(alpha: z.mitigated ? 0.08 : 0.14);
      final stroke = Paint()
        ..color = base.withValues(alpha: z.mitigated ? 0.28 : 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;
      canvas.drawRect(rect, fill);
      if (z.type == 'FVG') {
        _drawDashedLine(canvas, Offset(rect.left, rect.top), Offset(rect.right, rect.top), base.withValues(alpha: 0.45), 0.9);
        _drawDashedLine(canvas, Offset(rect.left, rect.bottom), Offset(rect.right, rect.bottom), base.withValues(alpha: 0.45), 0.9);
      } else {
        canvas.drawRect(rect, stroke);
      }

      final label = z.label.isNotEmpty ? z.label : z.type;
      final lw = _measureTextWidth(label, 9.5);
      _drawPill(
        canvas,
        label,
        Offset(math.max(rect.left + 4, chartW - lw - 12), rect.top + 3),
        base.withValues(alpha: 0.22),
        base,
      );
    }
  }

  static void _paintStructures(
    Canvas canvas,
    List<MarketStructureItem> items,
    List<Candle> candles,
    double chartW,
    double topPad,
    double plotH,
    double Function(int) px,
    double Function(double) py,
  ) {
    final dotPaint = Paint();
    for (final s in items) {
      final y = py(s.price);
      if (y < topPad || y > topPad + plotH) continue;
      final color = s.isBull ? _demandTeal : _supplyRed;
      final isSwing = s.type == 'HH' || s.type == 'HL' || s.type == 'LH' || s.type == 'LL';

      if (isSwing) {
        final idx = _indexForTs(candles, s.startTs);
        final x = px(idx);
        if (x < -10 || x > chartW + 10) continue;
        dotPaint.color = color;
        canvas.drawCircle(Offset(x, y), 2.5, dotPaint);
        final above = s.type == 'HH' || s.type == 'LH';
        final lw = _measureTextWidth(s.label, 9.0);
        _drawPill(
          canvas,
          s.label,
          Offset((x - lw * 0.5 - 4).clamp(2.0, chartW - lw - 10), above ? y - 16 : y + 4),
          color.withValues(alpha: 0.16),
          color,
          fontSize: 9.0,
        );
      } else if (s.type == 'SUPPORT' || s.type == 'RESISTANCE') {
        final x1 = px(_indexForTs(candles, s.startTs)).clamp(0.0, chartW);
        _drawDashedLine(canvas, Offset(x1, y), Offset(chartW, y), color.withValues(alpha: 0.5), 0.9, dash: 2, gap: 3);
      } else {
        // BOS / CHoCH
        final x1 = px(_indexForTs(candles, s.startTs)).clamp(0.0, chartW);
        final x2 = px(_indexForTs(candles, s.endTs)).clamp(x1 + 14.0, chartW);
        _drawDashedLine(canvas, Offset(x1, y), Offset(x2, y), color.withValues(alpha: 0.85), 1.2, dash: 4, gap: 3);
        final lw = _measureTextWidth(s.label, 9.0);
        _drawPill(
          canvas,
          s.label,
          Offset(((x1 + x2) * 0.5 - lw * 0.5 - 4).clamp(2.0, chartW - lw - 10), s.isBull ? y - 15 : y + 3),
          kSurface.withValues(alpha: 0.9),
          color,
          border: color.withValues(alpha: 0.65),
          fontSize: 9.0,
        );
      }
    }
  }

  static void _paintLiquidity(
    Canvas canvas,
    List<LiquidityItem> items,
    double chartW,
    double topPad,
    double plotH,
    double Function(double) py,
    double? livePrice,
    String trend,
    double? activeTp1,
    double? activeTp2,
    bool activeIsBuy,
  ) {
    var targetHitShown = false;
    for (final item in items) {
      final y = py(item.price);
      if (y < topPad || y > topPad + plotH) continue;
      _drawDashedLine(
        canvas,
        Offset(0, y),
        Offset(chartW, y),
        _liqBlue.withValues(alpha: 0.65),
        1.0,
        dash: 5,
        gap: 4,
      );
      final shortTag = item.isBuySide ? 'BSL ${item.price.toStringAsFixed(2)}' : 'SSL ${item.price.toStringAsFixed(2)}';
      final w = _measureTextWidth(shortTag, 9.5);
      _drawPill(
        canvas,
        shortTag,
        Offset(math.max(4, chartW - w - 12), item.isBuySide ? y - 14 : y + 2),
        _liqBlue.withValues(alpha: 0.16),
        _liqBlue,
        border: _liqBlue.withValues(alpha: 0.45),
      );

      if (!targetHitShown && livePrice != null && livePrice > 0) {
        final hitLiq = (item.isBuySide && trend == 'bull' && livePrice >= item.price) ||
            (!item.isBuySide && trend == 'bear' && livePrice <= item.price);
        if (hitLiq) {
          targetHitShown = true;
          _drawPill(
            canvas,
            'Target hit',
            Offset(math.max(4, chartW - 68), y - 7),
            _demandTeal.withValues(alpha: 0.92),
            Colors.white,
          );
        }
      }
    }

    if (!targetHitShown && livePrice != null && livePrice > 0) {
      final target = activeTp2 ?? activeTp1;
      if (target != null && target > 0) {
        final hit = activeIsBuy ? livePrice >= target : livePrice <= target;
        if (hit) {
          final y = py(target).clamp(topPad + 8, topPad + plotH - 18);
          _drawPill(
            canvas,
            'Target hit',
            Offset(math.max(4, chartW - 68), y),
            _demandTeal.withValues(alpha: 0.92),
            Colors.white,
          );
        }
      }
    }
  }

  static void _paintProjection(
    Canvas canvas,
    List<ProjectionPoint> points,
    int lastIdx,
    double chartW,
    double topPad,
    double plotH,
    double Function(int) px,
    double Function(double) py,
  ) {
    if (points.length < 2) return;
    final startX = px(lastIdx).clamp(0.0, chartW - 24.0);
    final maxBar = points.map((p) => p.barOffset).fold<int>(1, math.max);
    final availRight = math.max(18.0, chartW - startX - 8.0);

    final pts = <Offset>[];
    for (final p in points) {
      final rawX = px(lastIdx + p.barOffset);
      final x = rawX <= chartW - 6
          ? rawX
          : startX + (p.barOffset / maxBar) * availRight;
      final y = py(p.price).clamp(topPad + 4.0, topPad + plotH - 4.0);
      pts.add(Offset(x.clamp(2.0, chartW - 4.0), y));
    }

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    canvas.drawPath(path, linePaint);

    final nodeFill = Paint()..color = kSurface;
    for (var i = 0; i < pts.length; i++) {
      final pt = pts[i];
      if (i > 0 && i < pts.length - 1) {
        canvas.drawCircle(pt, 3.0, nodeFill);
        canvas.drawCircle(pt, 3.0, linePaint);
      }
      final lbl = points[i].label;
      if (lbl.isNotEmpty && i > 0) {
        final w = _measureTextWidth(lbl, 9.0);
        _drawPill(
          canvas,
          lbl,
          Offset((pt.dx - w * 0.5 - 3).clamp(2.0, chartW - w - 10), (pt.dy - 17).clamp(topPad + 2, topPad + plotH - 16)),
          kSurface.withValues(alpha: 0.88),
          Colors.white,
          border: Colors.white.withValues(alpha: 0.35),
          fontSize: 9.0,
        );
      }
    }

    // Arrowhead at end
    final a = pts[pts.length - 2];
    final b = pts.last;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len > 4) {
      final ux = dx / len;
      final uy = dy / len;
      const head = 6.5;
      final p1 = Offset(b.dx - ux * head - uy * (head * 0.55), b.dy - uy * head + ux * (head * 0.55));
      final p2 = Offset(b.dx - ux * head + uy * (head * 0.55), b.dy - uy * head - ux * (head * 0.55));
      final arrow = Path()
        ..moveTo(b.dx, b.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();
      canvas.drawPath(arrow, Paint()..color = Colors.white.withValues(alpha: 0.92));
    }
  }

  static void _paintQuantCard(
    Canvas canvas,
    QuantAnnotationItem ann,
    double chartW,
    double topPad,
  ) {
    final maxCardW = math.min(220.0, chartW * 0.68);
    if (maxCardW < 110) return;

    final titleTp = TextPainter(
      text: TextSpan(
        text: ann.title.isEmpty ? 'Quant' : ann.title,
        style: const TextStyle(
          color: _liqBlue,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: maxCardW - 22);

    final bodyTp = TextPainter(
      text: TextSpan(
        text: ann.text,
        style: const TextStyle(
          color: kTextPrimary,
          fontSize: 9.5,
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 3,
      ellipsis: '\u2026',
    )..layout(maxWidth: maxCardW - 14);

    final cardW = math.max(titleTp.width + 26, bodyTp.width + 14).clamp(110.0, maxCardW);
    final cardH = titleTp.height + bodyTp.height + 14;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(6, topPad + 6, cardW, cardH),
      const Radius.circular(8),
    );

    canvas.drawRRect(rect, Paint()..color = kSurface.withValues(alpha: 0.90));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = _liqBlue.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawCircle(Offset(14, topPad + 11 + titleTp.height * 0.5), 3.0, Paint()..color = _liqBlue);
    titleTp.paint(canvas, Offset(21, topPad + 11));
    bodyTp.paint(canvas, Offset(13, topPad + 13 + titleTp.height));
  }

  static void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    double strokeWidth, {
    double dash = 5,
    double gap = 4,
  }) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist <= 0) return;
    final ux = dx / dist;
    final uy = dy / dist;
    final p = Paint()
      ..color = color
      ..strokeWidth = strokeWidth;
    var cur = 0.0;
    while (cur < dist) {
      final segEnd = math.min(dist, cur + dash);
      canvas.drawLine(
        Offset(start.dx + ux * cur, start.dy + uy * cur),
        Offset(start.dx + ux * segEnd, start.dy + uy * segEnd),
        p,
      );
      cur += dash + gap;
    }
  }

  static double _measureTextWidth(String text, double fontSize) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  static void _drawPill(
    Canvas canvas,
    String text,
    Offset topLeft,
    Color bg,
    Color fg, {
    Color? border,
    double fontSize = 9.5,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: fg,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(topLeft.dx, topLeft.dy, tp.width + 8, tp.height + 5),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, Paint()..color = bg);
    if (border != null) {
      canvas.drawRRect(
        rect,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
    tp.paint(canvas, Offset(topLeft.dx + 4, topLeft.dy + 2.5));
  }
}

/// Optional standalone CustomPainter wrapper for widget composition/testing.
class ChartOverlayPainter extends CustomPainter {
  final ChartOverlayBundle bundle;
  final ChartOverlayLayerConfig config;
  final List<Candle> candles;
  final int leftIndex;
  final int rightIndex;
  final double barW;
  final double chartW;
  final double topPad;
  final double bottomPad;
  final double lo;
  final double range;
  final double? livePrice;

  const ChartOverlayPainter({
    required this.bundle,
    required this.config,
    required this.candles,
    required this.leftIndex,
    required this.rightIndex,
    required this.barW,
    required this.chartW,
    required this.topPad,
    required this.bottomPad,
    required this.lo,
    required this.range,
    this.livePrice,
  });

  @override
  void paint(Canvas canvas, Size size) {
    ChartOverlayRenderer.paint(
      canvas: canvas,
      size: size,
      bundle: bundle,
      config: config,
      candles: candles,
      leftIndex: leftIndex,
      rightIndex: rightIndex,
      barW: barW,
      chartW: chartW,
      topPad: topPad,
      bottomPad: bottomPad,
      lo: lo,
      range: range,
      livePrice: livePrice,
    );
  }

  @override
  bool shouldRepaint(covariant ChartOverlayPainter old) =>
      old.bundle != bundle ||
      old.config != config ||
      old.candles.length != candles.length ||
      old.leftIndex != leftIndex ||
      old.rightIndex != rightIndex ||
      old.lo != lo ||
      old.range != range ||
      old.livePrice != livePrice;
}