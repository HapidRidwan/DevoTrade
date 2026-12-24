import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' as g;
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/alert_signal.dart';
import '../models/candle.dart';
import '../models/chart_overlay.dart';
import 'chart_overlay_painter.dart';
import '../models/chart_drawing.dart';
import '../models/trade_plan.dart';
import 'shimmer.dart';

/// Shared mutable interpolation state read directly by [_CandlePainter] so
/// 60 FPS tick animations repaint ONLY the canvas layer (zero widget rebuilds).
class _LiveCandleState {
  int bucketTime = 0;
  double fromClose = 0;
  double toClose = 0;
  double fromHigh = 0;
  double toHigh = 0;
  double fromLow = 0;
  double toLow = 0;
  double open = 0;
  bool ready = false;

  double closeAt(double t) => ready ? ui.lerpDouble(fromClose, toClose, t)! : 0;
  double highAt(double t) => ready ? ui.lerpDouble(fromHigh, toHigh, t)! : 0;
  double lowAt(double t) => ready ? ui.lerpDouble(fromLow, toLow, t)! : 0;
}

class _AxisBadge {
  static const double defaultHeight = 15.0;
  final String text;
  final Color bgColor;
  final Color textColor;
  final double desiredY;
  double get height => defaultHeight;
  double y;

  _AxisBadge({
    required this.text,
    required this.bgColor,
    required this.textColor,
    required this.desiredY,
  }) : y = desiredY;
}

/// Interactive candlestick chart, fully custom-painted (no WebView).
/// Uses smooth 60 FPS interpolation on the forming candle, live price line,
/// pulse dot, candle-close countdown badge, smart auto-scale, stale signal
/// dimming, and anti-collision right-axis badges.
class CandlestickChart extends StatefulWidget {
  final List<Candle> candles;
  final List<double?> ema20;
  final List<double?> ema50;
  final TradePlan? signal;
  final AlertSignal? overlay;
  final double? livePrice;
  final List<double> supports;
  final List<double> resistances;
  final List<ChartDrawing> drawings;
  final double? pivotHigh;
  final double? pivotLow;
  final double? pivot;
  final bool fitSignal;
  final String tf;
  final int tfSec;
  final Widget? placeholder;

  // Overlay toggles
  final bool showEma;
  final bool showSRL;
  final bool showPivot;
  final bool showSmcOverlay;
  final ChartOverlayBundle? overlayBundle;
  final ChartOverlayLayerConfig overlayConfig;

  // Manual drawing tool
  final String? toolMode;
  final void Function(Offset pos)? onToolTap;
  final ValueChanged<String?>? onToolModeChanged;

  const CandlestickChart({
    super.key,
    required this.candles,
    required this.ema20,
    required this.ema50,
    this.signal,
    this.overlay,
    this.livePrice,
    this.supports = const [],
    this.resistances = const [],
    this.drawings = const [],
    this.pivotHigh,
    this.pivotLow,
    this.pivot,
    this.fitSignal = false,
    this.tf = '1m',
    this.tfSec = 60,
    this.placeholder,
    this.showEma = true,
    this.showSRL = true,
    this.showPivot = true,
    this.showSmcOverlay = true,
    this.overlayBundle,
    this.overlayConfig = const ChartOverlayLayerConfig(),
    this.toolMode,
    this.onToolTap,
    this.onToolModeChanged,
  });

  @override
  State<CandlestickChart> createState() => _CandlestickChartState();
}

class _CandlestickChartState extends State<CandlestickChart>
    with TickerProviderStateMixin {
  static const double _rightPad = 76.0;

  double _visible = 60;
  double _endOffset = 0;
  int _crossIndex = -1;
  bool _showCross = false;
  double _lastPanX = 0;
  double _startVisible = 60;
  double _lastScale = 1;
  bool _pinching = false;
  double _barW = 8.0;

  final _LiveCandleState _live = _LiveCandleState();
  late final AnimationController _candleAnim;
  late final CurvedAnimation _candleCurve;
  late final AnimationController _pulseAnim;
  late final ValueNotifier<int> _clockTick;
  late final Listenable _repaintSignal;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _candleAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
    _candleCurve = CurvedAnimation(
      parent: _candleAnim,
      curve: Curves.easeOutCubic,
    );
    _pulseAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _clockTick = ValueNotifier<int>(
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
    );
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _clockTick.value = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    });
    _repaintSignal = Listenable.merge([_candleAnim, _pulseAnim, _clockTick]);

    _syncLiveCandle(animate: false);
  }

  @override
  void didUpdateWidget(covariant CandlestickChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tfChanged = oldWidget.tf != widget.tf;
    if (tfChanged) {
      _endOffset = 0;
      _showCross = false;
      _crossIndex = -1;
    }
    _syncLiveCandle(animate: !tfChanged);
  }

  void _syncLiveCandle({required bool animate}) {
    if (widget.candles.isEmpty) {
      _live.ready = false;
      return;
    }
    final last = widget.candles.last;
    final targetClose = widget.livePrice ?? last.close;
    final targetHigh = math.max(last.high, targetClose);
    final targetLow = math.min(last.low, targetClose);

    if (!_live.ready || !animate) {
      _live
        ..ready = true
        ..bucketTime = last.time
        ..open = last.open
        ..fromClose = targetClose
        ..toClose = targetClose
        ..fromHigh = targetHigh
        ..toHigh = targetHigh
        ..fromLow = targetLow
        ..toLow = targetLow;
      _candleAnim.value = 1.0;
      return;
    }

    if (last.time != _live.bucketTime) {
      // New candle bucket: animate smoothly outward from open price.
      _live
        ..bucketTime = last.time
        ..open = last.open
        ..fromClose = last.open
        ..toClose = targetClose
        ..fromHigh = last.open
        ..toHigh = targetHigh
        ..fromLow = last.open
        ..toLow = targetLow;
      _candleAnim.forward(from: 0.0);
      return;
    }

    final changed = (targetClose - _live.toClose).abs() > 1e-6 ||
        (targetHigh - _live.toHigh).abs() > 1e-6 ||
        (targetLow - _live.toLow).abs() > 1e-6;
    if (!changed) return;

    final t = _candleCurve.value;
    _live
      ..open = last.open
      ..fromClose = _live.closeAt(t)
      ..toClose = targetClose
      ..fromHigh = _live.highAt(t)
      ..toHigh = targetHigh
      ..fromLow = _live.lowAt(t)
      ..toLow = targetLow;
    _candleAnim.forward(from: 0.0);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _clockTick.dispose();
    _candleCurve.dispose();
    _candleAnim.dispose();
    _pulseAnim.dispose();
    super.dispose();
  }

  // ---------- gestures (scale ONLY, never mixed with pan) ----------

  void _scaleStart(g.ScaleStartDetails d) {
    _lastPanX = d.localFocalPoint.dx;
    _startVisible = _visible;
    _lastScale = 1;
    _pinching = d.pointerCount >= 2;
    if (widget.toolMode != null && d.pointerCount <= 1) {
      widget.onToolTap?.call(d.localFocalPoint);
    }
  }

  void _scaleUpdate(g.ScaleUpdateDetails d) {
    if (d.pointerCount >= 2) {
      _pinching = true;
      if (d.scale > 0 && d.scale != _lastScale) {
        _lastScale = d.scale;
        final target = (_startVisible / d.scale).clamp(24.0, 150.0);
        if (target != _visible) {
          setState(() => _visible = target);
        }
      }
      return;
    }

    if (_pinching) {
      _pinching = false;
      _startVisible = _visible;
      _lastScale = 1;
      _lastPanX = d.localFocalPoint.dx;
      return;
    }
    if (widget.toolMode != null || widget.candles.isEmpty || _barW <= 0) {
      return;
    }

    final dx = d.localFocalPoint.dx - _lastPanX;
    _lastPanX = d.localFocalPoint.dx;
    final maxOffset = math.max(0.0, widget.candles.length - 5.0);
    final next = (_endOffset + dx / _barW).clamp(0.0, maxOffset);
    if (next != _endOffset) {
      setState(() => _endOffset = next);
    }
  }

  void _scaleEnd(g.ScaleEndDetails d) {
    _pinching = false;
    _startVisible = _visible;
    _lastScale = 1;
  }

  void _longPressStart(g.LongPressStartDetails d) {
    if (widget.toolMode != null) return;
    _crossIndex = _indexAt(d.localPosition);
    _showCross = true;
    setState(() {});
  }

  void _longPressMoveUpdate(g.LongPressMoveUpdateDetails d) {
    if (!_showCross || widget.toolMode != null) return;
    final next = _indexAt(d.localPosition);
    if (next != _crossIndex) {
      setState(() => _crossIndex = next);
    }
  }

  void _longPressEnd(g.LongPressEndDetails d) {
    setState(() {
      _showCross = false;
      _crossIndex = -1;
    });
  }

  void _onDoubleTap() {
    setState(() {
      _endOffset = 0;
      _visible = 60;
    });
  }

  int _indexAt(Offset pos) {
    if (widget.candles.isEmpty || _barW <= 0) return -1;
    final idx = _leftEdge + (pos.dx / _barW).floor();
    if (idx < 0) return 0;
    if (idx >= widget.candles.length) return widget.candles.length - 1;
    return idx;
  }

  int get _rightEdge {
    final i = widget.candles.length - 1 - _endOffset.round();
    if (i < 0) return 0;
    if (i >= widget.candles.length) return widget.candles.length - 1;
    return i;
  }

  int get _leftEdge {
    final i = _rightEdge - _visible.toInt() + 1;
    return i < 0 ? 0 : i;
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    if (widget.candles.isEmpty && widget.placeholder != null) {
      return widget.placeholder!;
    }
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 400,
          );
          final chartW = math.max(1.0, size.width - _rightPad);
          // Leave a tiny breathing gap on the right so the forming candle
          // and pulse dot sit clearly before the Y-axis.
          _barW = (chartW - 8.0) / _visible;
          final effectiveSignal = widget.signal ?? widget.overlay?.plan;
          final livePx = widget.livePrice ??
              (widget.candles.isNotEmpty ? widget.candles.last.close : null);
          final overlayActive = widget.overlay != null
              ? widget.overlay!.isOverlayActive(livePrice: livePx)
              : (effectiveSignal != null && !effectiveSignal.isWait);

          return GestureDetector(
            onTapUp: (widget.toolMode != null && widget.onToolTap != null)
                ? (d) => widget.onToolTap!(d.localPosition)
                : null,
            onScaleStart: _scaleStart,
            onScaleUpdate: _scaleUpdate,
            onScaleEnd: _scaleEnd,
            onLongPressStart: _longPressStart,
            onLongPressMoveUpdate: _longPressMoveUpdate,
            onLongPressEnd: _longPressEnd,
            onDoubleTap: _onDoubleTap,
            child: CustomPaint(
              size: size,
              painter: _CandlePainter(
                repaint: _repaintSignal,
                candles: widget.candles,
                ema20: widget.ema20,
                ema50: widget.ema50,
                signal: effectiveSignal,
                overlayActive: overlayActive,
                livePrice: livePx,
                liveState: _live,
                candleCurve: _candleCurve,
                pulseAnim: _pulseAnim,
                clockTick: _clockTick,
                supports: widget.supports,
                resistances: widget.resistances,
                drawings: widget.drawings,
                pivotHigh: widget.pivotHigh,
                pivotLow: widget.pivotLow,
                pivot: widget.pivot,
                showEma: widget.showEma,
                showSRL: widget.showSRL,
                showPivot: widget.showPivot,
                showSmcOverlay: widget.showSmcOverlay,
                overlayBundle: widget.overlayBundle,
                overlayConfig: widget.overlayConfig,
                leftIndex: _leftEdge,
                rightIndex: _rightEdge,
                crossIndex: _showCross ? _crossIndex : -1,
                tfSec: widget.tfSec,
                fitSignal: widget.fitSignal,
                barW: _barW,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Dark shimmering chart silhouette with thin grid lines, shown while the
/// chart data is loading or when no cached candles are available offline.
class ChartSkeleton extends StatelessWidget {
  final bool active;

  const ChartSkeleton({super.key, this.active = true});

  @override
  Widget build(BuildContext context) {
    final canvas = SizedBox.expand(
      child: CustomPaint(painter: _ChartSkeletonPainter()),
    );
    if (!active) return canvas;
    return Shimmer(child: canvas);
  }
}

class _ChartSkeletonPainter extends CustomPainter {
  static const double _rightPad = 76.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final chartW = math.max(0.0, size.width - _rightPad);

    final hGrid = Paint()
      ..color = kBorder.withValues(alpha: 0.55)
      ..strokeWidth = 0.7;
    for (var i = 0; i <= 4; i++) {
      final y = 14 + (size.height - 30) * i / 4;
      canvas.drawLine(Offset(0, y), Offset(chartW, y), hGrid);
    }
    final vGrid = Paint()
      ..color = kBorder.withValues(alpha: 0.24)
      ..strokeWidth = 0.6;
    for (var i = 1; i < 6; i++) {
      final x = chartW * i / 6;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), vGrid);
    }

    final badgePaint = Paint()..color = kSkeletonBase;
    for (var i = 0; i <= 4; i++) {
      final y = 14 + (size.height - 30) * i / 4;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(chartW + 8, y - 4, 54, 8),
          const Radius.circular(3),
        ),
        badgePaint,
      );
    }

    final bodyPaint = Paint()..color = kSkeletonBase;
    final wickPaint = Paint()
      ..color = kSkeletonRaised
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final count = math.max(16, (chartW / 13).floor());
    final step = chartW / count;
    final bodyW = (step * 0.52).clamp(4.0, 8.0).toDouble();
    for (var i = 0; i < count; i++) {
      final x = step * (i + 0.5);
      final phase = i * 0.42;
      final centerY = size.height *
          (0.52 +
              0.13 * math.sin(phase) +
              0.045 * math.cos(phase * 2.2 + 0.8));
      final bodyH = size.height *
          (0.07 + 0.11 * (0.5 + 0.5 * math.sin(i * 0.61 + 0.4)));
      final wick = bodyH * (0.35 + 0.25 * (0.5 + 0.5 * math.cos(i * 0.37)));
      final top = centerY - bodyH / 2;
      final bottom = centerY + bodyH / 2;
      canvas.drawLine(
        Offset(x, top - wick),
        Offset(x, bottom + wick),
        wickPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - bodyW / 2, top, bodyW, bodyH),
          const Radius.circular(1.4),
        ),
        bodyPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ChartSkeletonPainter oldDelegate) => false;
}

// ---------- painter ----------

class _CandlePainter extends CustomPainter {
  final List<Candle> candles;
  final List<double?> ema20;
  final List<double?> ema50;
  final TradePlan? signal;
  final bool overlayActive;
  final double? livePrice;
  final _LiveCandleState liveState;
  final Animation<double> candleCurve;
  final Animation<double> pulseAnim;
  final ValueNotifier<int> clockTick;
  final List<double> supports;
  final List<double> resistances;
  final List<ChartDrawing> drawings;
  final double? pivotHigh;
  final double? pivotLow;
  final double? pivot;
  final bool showEma;
  final bool showSRL;
  final bool showPivot;
  final bool showSmcOverlay;
  final ChartOverlayBundle? overlayBundle;
  final ChartOverlayLayerConfig overlayConfig;
  final int leftIndex;
  final int rightIndex;
  final int crossIndex;
  final int tfSec;
  final bool fitSignal;
  final double barW;

  _CandlePainter({
    required Listenable repaint,
    required this.candles,
    required this.ema20,
    required this.ema50,
    required this.signal,
    required this.overlayActive,
    required this.livePrice,
    required this.liveState,
    required this.candleCurve,
    required this.pulseAnim,
    required this.clockTick,
    required this.supports,
    required this.resistances,
    required this.drawings,
    required this.pivotHigh,
    required this.pivotLow,
    required this.pivot,
    required this.showEma,
    required this.showSRL,
    required this.showPivot,
    required this.showSmcOverlay,
    required this.overlayBundle,
    required this.overlayConfig,
    required this.leftIndex,
    required this.rightIndex,
    required this.crossIndex,
    required this.tfSec,
    required this.fitSignal,
    required this.barW,
  }) : super(repaint: repaint);

  static const double _rightPad = 76.0;
  static const double _topPad = 14.0;
  static const double _bottomPad = 16.0;
  static const double _maxSignalExpandUsd = 15.0;
  static const Color _solidSupportBg = Color(0xFF047857);
  static const Color _solidResistBg = Color(0xFFB91C1C);

  double _pxX(int i) => (i - leftIndex) * barW + barW / 2;

  double _pyPrice(double price, double lo, double range, Size size) {
    final plotH = math.max(1.0, size.height - _topPad - _bottomPad);
    return _topPad + plotH - ((price - lo) / range * plotH);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.isEmpty) return;

    final chartW = math.max(1.0, size.width - _rightPad);
    final plotBottom = size.height - _bottomPad;
    final lastIdx = candles.length - 1;
    final animT = candleCurve.value;

    final hasLiveAnim = liveState.ready;
    final displayClose = hasLiveAnim ? liveState.closeAt(animT) : (livePrice ?? candles.last.close);
    final displayHigh = hasLiveAnim ? liveState.highAt(animT) : candles.last.high;
    final displayLow = hasLiveAnim ? liveState.lowAt(animT) : candles.last.low;
    final refPrice = displayClose;

    // 1. Auto-scale Y strictly from VISIBLE candles (+8% pad).
    // Never stretch Y-axis for stale/inactive signals or levels > $15 from live price.
    double hi = double.negativeInfinity;
    double lo = double.infinity;
    final start = leftIndex.clamp(0, lastIdx);
    final end = rightIndex.clamp(0, lastIdx);
    for (var i = start; i <= end; i++) {
      final c = candles[i];
      final ch = (i == lastIdx) ? math.max(c.high, displayHigh) : c.high;
      final cl = (i == lastIdx) ? math.min(c.low, displayLow) : c.low;
      if (ch > hi) hi = ch;
      if (cl < lo) lo = cl;
    }

    if (fitSignal && overlayActive && signal != null && !signal!.isWait) {
      final p = signal!;
      for (final v in [p.entryRef, p.sl, p.tp1, p.tp2, p.displayBep]) {
        if (v == null) continue;
        if ((v - refPrice).abs() <= _maxSignalExpandUsd) {
          if (v > hi) hi = v;
          if (v < lo) lo = v;
        }
      }
    }

    if (!hi.isFinite || !lo.isFinite) {
      hi = refPrice + 1;
      lo = refPrice - 1;
    }
    var span = hi - lo;
    if (span < 0.2) span = 0.2;
    final padY = span * 0.08;
    hi += padY;
    lo -= padY;
    final range = hi - lo;

    // 2. Subtle grid + right-axis separator + plain price scale ticks
    final gridPaint = Paint()
      ..color = kBorder.withValues(alpha: 0.7)
      ..strokeWidth = 0.5;
    for (var i = 0; i <= 4; i++) {
      final price = hi - range * i / 4;
      final y = _pyPrice(price, lo, range, size);
      canvas.drawLine(Offset(0, y), Offset(chartW, y), gridPaint);
      _drawPlainAxisText(canvas, price.toStringAsFixed(2), chartW + 6, y, kTextSecondary);
    }

    canvas.drawLine(
      Offset(chartW, 0),
      Offset(chartW, size.height),
      Paint()
        ..color = kBorder
        ..strokeWidth = 0.8,
    );

    // Clip plot area horizontally so candlesticks & lines never bleed into axis
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, chartW, size.height));

    // 3. Signal entry zone band (behind candles)
    final p = signal;
    if (p != null && !p.isWait && p.entryRef != null) {
      final zMin = p.entryZoneMin ?? p.entryRef!;
      final zMax = p.entryZoneMax ?? p.entryRef!;
      final top = _pyPrice(math.max(zMin, zMax), lo, range, size);
      final bot = _pyPrice(math.min(zMin, zMax), lo, range, size);
      if (bot >= 0 && top <= size.height) {
        final alpha = overlayActive ? 0.14 : 0.05;
        final bandColor = p.isBuy
            ? kBull.withValues(alpha: alpha)
            : kBear.withValues(alpha: alpha);
        canvas.drawRect(
          Rect.fromLTWH(0, top, chartW, math.max(2.0, bot - top)),
          Paint()..color = bandColor,
        );
      }
    }

    // 3b. SMC background layers (Volume Profile + Demand/Supply/FVG behind candles)
    if (showSmcOverlay && overlayBundle != null && !overlayBundle!.isEmpty) {
      ChartOverlayRenderer.paint(
        canvas: canvas,
        size: size,
        bundle: overlayBundle!,
        config: overlayConfig.copyWith(
          showStructures: false,
          showLiquidity: false,
          showProjection: false,
          showAnnotation: false,
        ),
        candles: candles,
        leftIndex: leftIndex,
        rightIndex: rightIndex,
        barW: barW,
        chartW: chartW,
        topPad: _topPad,
        bottomPad: _bottomPad,
        lo: lo,
        range: range,
        livePrice: displayClose,
      );
    }

    // 4. Candles (with smooth 60 FPS animated forming candle)
    final bodyW = (barW * 0.68).clamp(1.5, 11.0).toDouble();
    final wickPaint = Paint()..strokeWidth = 1.1;
    final bodyPaint = Paint();
    for (var i = start; i <= end; i++) {
      final c = candles[i];
      final isLast = i == lastIdx;
      final open = c.open;
      final close = isLast ? displayClose : c.close;
      final high = isLast ? math.max(c.open, math.max(close, displayHigh)) : c.high;
      final low = isLast ? math.min(c.open, math.min(close, displayLow)) : c.low;

      final x = _pxX(i);
      final up = close >= open;
      final color = up ? kBull : kBear;

      final yO = _pyPrice(open, lo, range, size);
      final yC = _pyPrice(close, lo, range, size);
      final yH = _pyPrice(high, lo, range, size);
      final yL = _pyPrice(low, lo, range, size);
      final top = yO < yC ? yO : yC;
      final bot = yO > yC ? yO : yC;
      final bodyH = math.max(1.2, bot - top);

      wickPaint.color = color;
      bodyPaint.color = color;
      canvas.drawLine(Offset(x, yH), Offset(x, yL), wickPaint);
      canvas.drawRect(
        Rect.fromLTWH(x - bodyW / 2, top, bodyW, bodyH),
        bodyPaint,
      );
    }

    // 5. EMA overlays (trailing point follows animated close)
    if (showEma) {
      _drawPolyline(canvas, ema20, kInfo, 1.35, lo, range, size, start, end);
      _drawPolyline(canvas, ema50, kSecondaryLine, 1.15, lo, range, size, start, end);
    }

    // Collect overlay badges for anti-collision pass
    final badges = <_AxisBadge>[];

    void addLevel(
      double price,
      Color lineColor,
      Color badgeBg,
      Color badgeText,
      String prefix, {
      bool dashed = false,
      bool thick = false,
      double alpha = 1.0,
    }) {
      // Skip levels outside visible Y range so candles stay proportional & clean
      if (price < lo || price > hi) return;
      final y = _pyPrice(price, lo, range, size);
      final effectiveLine = lineColor.withValues(alpha: alpha);
      _drawHLine(canvas, chartW, y, effectiveLine, dashed: dashed, thick: thick);
      badges.add(_AxisBadge(
        text: '$prefix ${price.toStringAsFixed(2)}',
        bgColor: badgeBg.withValues(alpha: math.min(1.0, alpha * 0.96)),
        textColor: badgeText.withValues(alpha: math.max(0.7, alpha)),
        desiredY: y,
      ));
    }

    // 6. S/R lines (high-contrast solid dark red / dark green badges)
    if (showSRL) {
      final nearS = supports.where((s) => s >= lo && s <= hi).toList()
        ..sort((a, b) => (a - refPrice).abs().compareTo((b - refPrice).abs()));
      final nearR = resistances.where((r) => r >= lo && r <= hi).toList()
        ..sort((a, b) => (a - refPrice).abs().compareTo((b - refPrice).abs()));
      if (nearS.isNotEmpty) {
        addLevel(nearS.first, kBull, _solidSupportBg, Colors.white, 'S', dashed: true, alpha: 0.9);
      }
      if (nearR.isNotEmpty) {
        addLevel(nearR.first, kBear, _solidResistBg, Colors.white, 'R', dashed: true, alpha: 0.9);
      }
    }

    // 7. Daily pivots (within visible range)
    if (showPivot) {
      if (pivotHigh != null) {
        addLevel(pivotHigh!, kAmber, const Color(0xFF92400E), Colors.white, 'PDH', dashed: true, alpha: 0.72);
      }
      if (pivotLow != null) {
        addLevel(pivotLow!, kAmber, const Color(0xFF92400E), Colors.white, 'PDL', dashed: true, alpha: 0.72);
      }
      if (pivot != null) {
        addLevel(pivot!, kAmber, const Color(0xFF92400E), Colors.white, 'P', dashed: true, alpha: 0.72);
      }
    }

    // 8. Signal levels (dim & dashed when inactive / stale)
    if (p != null && !p.isWait) {
      final a = overlayActive ? 1.0 : 0.34;
      final forceDash = !overlayActive;
      if (p.entryRef != null) {
        addLevel(p.entryRef!, kInfo, const Color(0xFF1D4ED8), Colors.white, 'ENTRY',
            dashed: forceDash, alpha: a);
      }
      if (p.sl != null) {
        addLevel(p.sl!, kBear, const Color(0xFFB91C1C), Colors.white, 'SL',
            dashed: true, alpha: a);
      }
      if (p.tp1 != null) {
        addLevel(p.tp1!, kBull, const Color(0xFF047857), Colors.white, 'TP1',
            dashed: forceDash, alpha: a);
      }
      if (p.tp2 != null) {
        addLevel(p.tp2!, kBull, const Color(0xFF065F46), Colors.white, 'TP2',
            dashed: forceDash, thick: overlayActive, alpha: a);
      }
      final bep = p.displayBep;
      if (bep != null) {
        addLevel(bep, kAmber, const Color(0xFFB45309), Colors.white, 'BEP',
            dashed: true, alpha: a);
      }
    }

    // 9. User drawings
    for (final d in drawings) {
      _drawUser(canvas, d, lo, range, size, chartW, badges);
    }

    // 9b. SMC foreground layers (BOS/CHoCH, BSL/SSL, Projection, Quant card)
    if (showSmcOverlay && overlayBundle != null && !overlayBundle!.isEmpty) {
      ChartOverlayRenderer.paint(
        canvas: canvas,
        size: size,
        bundle: overlayBundle!,
        config: overlayConfig.copyWith(
          showVolumeProfile: false,
          showZones: false,
        ),
        candles: candles,
        leftIndex: leftIndex,
        rightIndex: rightIndex,
        barW: barW,
        chartW: chartW,
        topPad: _topPad,
        bottomPad: _bottomPad,
        lo: lo,
        range: range,
        livePrice: displayClose,
        activeTp1: overlayActive ? p?.tp1 : null,
        activeTp2: overlayActive ? p?.tp2 : null,
        activeIsBuy: p?.isBuy ?? true,
      );
    }

    // 10. Live price horizontal line + pulse dot
    final yLive = _pyPrice(displayClose, lo, range, size)
        .clamp(_topPad, plotBottom)
        .toDouble();
    final liveColor = displayClose >= candles.last.open ? kBull : kBear;
    _drawHLine(
      canvas,
      chartW,
      yLive,
      liveColor.withValues(alpha: 0.85),
      dashed: true,
      thick: false,
      dashLen: 4.0,
      gapLen: 3.0,
    );

    // Subtle pulse dot at right edge of live line
    final pulse = pulseAnim.value;
    final dotX = chartW - 4.0;
    canvas.drawCircle(
      Offset(dotX, yLive),
      3.0 + pulse * 6.0,
      Paint()..color = liveColor.withValues(alpha: (1.0 - pulse) * 0.45),
    );
    canvas.drawCircle(
      Offset(dotX, yLive),
      2.6,
      Paint()..color = liveColor,
    );

    // 11. Crosshair (if long-pressing)
    if (crossIndex >= start && crossIndex <= end) {
      final c = candles[crossIndex];
      final x = _pxX(crossIndex);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = kInfo.withValues(alpha: 0.55)
          ..strokeWidth = 1,
      );
      final tip = 'O ${c.open.toStringAsFixed(2)}  H ${c.high.toStringAsFixed(2)}  '
          'L ${c.low.toStringAsFixed(2)}  C ${c.close.toStringAsFixed(2)}  '
          '${unixToWibFull(c.time)}';
      _drawTooltip(canvas, tip, x, 4, chartW);
    }

    canvas.restore();

    // 12. Right Y-axis badges with anti-collision spacing
    final liveBadgeY = yLive.clamp(_topPad + 7.5, plotBottom - 22.0).toDouble();
    final countdownY = liveBadgeY + 15.0;
    final protectedTop = liveBadgeY - 9.0;
    final protectedBot = countdownY + 8.0;

    _resolveBadgeCollisions(
      badges,
      minY: _topPad + 7.5,
      maxY: plotBottom - 7.5,
      protectedTop: protectedTop,
      protectedBot: protectedBot,
    );

    for (final b in badges) {
      _drawBadgeRect(
        canvas,
        b.text,
        chartW + 2,
        b.y,
        _rightPad - 4,
        b.height,
        b.bgColor,
        b.textColor,
      );
    }

    // Live price badge (pinned on top of others)
    _drawBadgeRect(
      canvas,
      displayClose.toStringAsFixed(2),
      chartW + 2,
      liveBadgeY,
      _rightPad - 4,
      16.0,
      liveColor,
      Colors.white,
      bold: true,
    );

    // Candle-close countdown badge right beneath live price badge
    final sec = tfSec > 0 ? tfSec : 60;
    final remain = sec - (clockTick.value % sec);
    _drawBadgeRect(
      canvas,
      countdownClock(remain),
      chartW + 2,
      countdownY,
      _rightPad - 4,
      13.5,
      kElevated,
      kTextSecondary,
      fontSize: 9.0,
    );
  }

  // ---------- collision resolver ----------

  void _resolveBadgeCollisions(
    List<_AxisBadge> badges, {
    required double minY,
    required double maxY,
    required double protectedTop,
    required double protectedBot,
  }) {
    if (badges.isEmpty) return;
    badges.sort((a, b) => a.desiredY.compareTo(b.desiredY));
    const minGap = 2.0;

    // Split badges above vs below the live+countdown block
    final centerLive = (protectedTop + protectedBot) / 2;
    final above = badges.where((b) => b.desiredY < centerLive).toList();
    final below = badges.where((b) => b.desiredY >= centerLive).toList();

    // Push `above` upward away from protectedTop
    var ceiling = protectedTop - minGap;
    for (var i = above.length - 1; i >= 0; i--) {
      final b = above[i];
      final maxAllowed = ceiling - b.height / 2;
      if (b.y > maxAllowed) b.y = maxAllowed;
      ceiling = b.y - b.height / 2 - minGap;
    }
    // Clamp `above` inside top bound
    var floorTop = minY;
    for (var i = 0; i < above.length; i++) {
      final b = above[i];
      if (b.y < floorTop) b.y = floorTop;
      floorTop = b.y + b.height + minGap;
    }

    // Push `below` downward away from protectedBot
    var floorBot = protectedBot + minGap;
    for (var i = 0; i < below.length; i++) {
      final b = below[i];
      final minAllowed = floorBot + b.height / 2;
      if (b.y < minAllowed) b.y = minAllowed;
      floorBot = b.y + b.height / 2 + minGap;
    }
    // Clamp `below` inside bottom bound
    var maxAllowedBot = maxY;
    for (var i = below.length - 1; i >= 0; i--) {
      final b = below[i];
      if (b.y > maxAllowedBot) b.y = maxAllowedBot;
      maxAllowedBot = b.y - b.height - minGap;
    }
  }

  // ---------- drawing helpers ----------

  void _drawPolyline(
    Canvas canvas,
    List<double?> series,
    Color color,
    double strokeWidth,
    double lo,
    double range,
    Size size,
    int start,
    int end,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;
    final path = Path();
    var first = true;
    for (var i = start; i <= end && i < series.length; i++) {
      final v = series[i];
      if (v == null) continue;
      final x = _pxX(i);
      final y = _pyPrice(v, lo, range, size);
      if (first) {
        path.moveTo(x, y);
        first = false;
      } else {
        path.lineTo(x, y);
      }
    }
    if (!first) canvas.drawPath(path, paint);
  }

  void _drawHLine(
    Canvas canvas,
    double chartW,
    double y,
    Color color, {
    bool dashed = false,
    bool thick = false,
    double dashLen = 6.0,
    double gapLen = 4.0,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thick ? 1.5 : 0.95;
    if (dashed) {
      var x = 0.0;
      while (x < chartW) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + dashLen, chartW), y),
          paint,
        );
        x += dashLen + gapLen;
      }
    } else {
      canvas.drawLine(Offset(0, y), Offset(chartW, y), paint);
    }
  }

  void _drawPlainAxisText(
    Canvas canvas,
    String text,
    double x,
    double y,
    Color color,
  ) {
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
      textDirection: ui.TextDirection.ltr,
      fontSize: 9.5,
      maxLines: 1,
    ))
      ..pushStyle(ui.TextStyle(
        color: color,
        fontSize: 9.5,
        fontWeight: FontWeight.w500,
        fontFeatures: kTabularFigures,
      ))
      ..addText(text);
    final para = pb.build()..layout(const ui.ParagraphConstraints(width: _rightPad - 8));
    canvas.drawParagraph(para, Offset(x, y - para.height / 2));
  }

  void _drawBadgeRect(
    Canvas canvas,
    String text,
    double x,
    double centerY,
    double width,
    double height,
    Color bgColor,
    Color textColor, {
    bool bold = false,
    double fontSize = 9.0,
  }) {
    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, centerY - height / 2, width, height),
      const Radius.circular(3),
    );
    canvas.drawRRect(rr, Paint()..color = bgColor);
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
      textDirection: ui.TextDirection.ltr,
      textAlign: ui.TextAlign.center,
      fontSize: fontSize,
      maxLines: 1,
      ellipsis: '',
    ))
      ..pushStyle(ui.TextStyle(
        color: textColor,
        fontSize: fontSize,
        fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w600,
        fontFeatures: kTabularFigures,
      ))
      ..addText(text);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: width - 4));
    canvas.drawParagraph(para, Offset(x + 2, centerY - para.height / 2));
  }

  void _drawUser(
    Canvas canvas,
    ChartDrawing d,
    double lo,
    double range,
    Size size,
    double chartW,
    List<_AxisBadge> badges,
  ) {
    final paint = Paint()
      ..color = kInfo
      ..strokeWidth = 1.3;
    if (d.type == 'hline') {
      final y = _pyPrice(d.y1, lo, range, size);
      canvas.drawLine(Offset(0, y), Offset(chartW, y), paint);
      if (d.y1 >= lo && d.y1 <= lo + range) {
        badges.add(_AxisBadge(
          text: 'H ${d.y1.toStringAsFixed(2)}',
          bgColor: const Color(0xFF1D4ED8),
          textColor: Colors.white,
          desiredY: y,
        ));
      }
    } else if (d.type == 'trendline') {
      final x1 = _pxX(d.x1.round()) - barW / 2;
      final x2 = _pxX(d.x2.round()) - barW / 2;
      final y1 = _pyPrice(d.y1, lo, range, size);
      final y2 = _pyPrice(d.y2, lo, range, size);
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    } else if (d.type == 'box') {
      final x1 = _pxX(d.x1.round()) - barW / 2;
      final x2 = _pxX(d.x2.round()) - barW / 2;
      final top = _pyPrice(d.y1, lo, range, size);
      final bot = _pyPrice(d.y2, lo, range, size);
      final minY = top < bot ? top : bot;
      final maxY = top > bot ? top : bot;
      final rect = Rect.fromLTWH(x1, minY, (x2 - x1).abs(), (maxY - minY).abs());
      canvas.drawRect(rect, Paint()..color = kInfo.withValues(alpha: 0.14));
      canvas.drawRect(rect, paint..style = PaintingStyle.stroke);
    }
  }

  void _drawTooltip(
    Canvas canvas,
    String text,
    double x,
    double y,
    double chartW,
  ) {
    final maxW = math.min(240.0, chartW - 8);
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
      textDirection: ui.TextDirection.ltr,
      fontSize: 9.0,
      maxLines: 1,
      ellipsis: '…',
    ))
      ..pushStyle(ui.TextStyle(
        color: kTextPrimary,
        fontSize: 9.0,
        fontFeatures: kTabularFigures,
      ))
      ..addText(text);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: maxW - 10));
    final tx = math.max(4.0, math.min(x + 6, chartW - maxW - 4));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(tx, y, para.maxIntrinsicWidth.clamp(40.0, maxW) + 8, 16),
        const Radius.circular(4),
      ),
      Paint()..color = kElevated.withValues(alpha: 0.92),
    );
    canvas.drawParagraph(para, Offset(tx + 4, y + (16 - para.height) / 2));
  }

  @override
  bool shouldRepaint(covariant _CandlePainter old) {
    return old.candles != candles ||
        old.leftIndex != leftIndex ||
        old.rightIndex != rightIndex ||
        old.crossIndex != crossIndex ||
        old.signal != signal ||
        old.overlayActive != overlayActive ||
        old.showEma != showEma ||
        old.showSRL != showSRL ||
        old.showPivot != showPivot ||
        old.showSmcOverlay != showSmcOverlay ||
        old.overlayBundle != overlayBundle ||
        old.overlayConfig != overlayConfig ||
        old.fitSignal != fitSignal ||
        old.barW != barW ||
        old.tfSec != tfSec ||
        old.livePrice != livePrice;
  }
}
