import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/feed_status.dart';
import '../models/quant_snapshot.dart';
import 'shimmer.dart';

const Color _softOffline = Color(0xFFE59A9A);

/// Compact single-row terminal header: symbol, live bid/ask with brief
/// green/red flash on tick changes, spread, session, countdown, tappable
/// connection state (`LIVE` / `DELAY` / `OFFLINE`), and animated reload ring.
class PriceHeader extends StatefulWidget {
  final FeedStatus? feed;
  final QuantSnapshot? snapshot;
  final String sessionName;
  final String connLabel; // LIVE / DELAY / OFFLINE
  final double? ageSec;
  final int secondsToBarClose;
  final double brokerOffset;
  final double? brokerPrice;
  final bool showBrokerPrice;
  final bool isConnecting;
  final bool isSyncing;
  final int retryCountdownSec;
  final VoidCallback? onRefresh;
  final VoidCallback? onTapStatus;

  const PriceHeader({
    super.key,
    required this.feed,
    this.snapshot,
    required this.sessionName,
    required this.connLabel,
    required this.ageSec,
    required this.secondsToBarClose,
    required this.brokerOffset,
    this.brokerPrice,
    this.showBrokerPrice = false,
    this.isConnecting = false,
    this.isSyncing = false,
    this.retryCountdownSec = 0,
    this.onRefresh,
    this.onTapStatus,
  });

  @override
  State<PriceHeader> createState() => _PriceHeaderState();
}

class _PriceHeaderState extends State<PriceHeader>
    with SingleTickerProviderStateMixin {
  double? _prevBid;
  Color _flashColor = kTextPrimary;
  late final AnimationController _flashCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
    value: 1.0,
  );

  @override
  void initState() {
    super.initState();
    _prevBid = widget.feed?.latest?.bid ?? widget.feed?.latest?.price;
  }

  @override
  void didUpdateWidget(covariant PriceHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextBid = widget.feed?.latest?.bid ?? widget.feed?.latest?.price;
    if (nextBid != null && _prevBid != null && (nextBid - _prevBid!).abs() > 1e-6) {
      _flashColor = nextBid > _prevBid! ? kBull : kBear;
      _flashCtrl.forward(from: 0.0);
    }
    if (nextBid != null) {
      _prevBid = nextBid;
    }
  }

  @override
  void dispose() {
    _flashCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tick = widget.feed?.latest;
    final bid = tick?.bid ?? tick?.price;
    final ask = tick?.ask;
    final spread = tick?.spread;
    final live = widget.connLabel == 'LIVE';
    final delay = widget.connLabel == 'DELAY' || widget.connLabel == 'STALE';
    final offline = !live && !delay;
    final statusColor = live ? kBull : (delay ? kAmber : _softOffline);

    final bidDisplay = bid?.toStringAsFixed(2) ?? '—';
    final askDisplay = ask?.toStringAsFixed(2) ?? '—';
    final spreadDisplay = spread?.toStringAsFixed(2) ?? '—';
    final brokerDisplay = (widget.brokerPrice ?? 0).toStringAsFixed(2);
    final upperSession = widget.sessionName.toUpperCase();
    final skeletonQuote =
        tick == null || (bid == null && ask == null && spread == null);
    final ringActive = widget.isConnecting || widget.isSyncing;
    final baseBidColor = live ? kTextPrimary : kTextSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: SizedBox(
                height: 30,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final showSession = upperSession.isNotEmpty &&
                        constraints.maxWidth >= 310;
                    final showCountdown = widget.secondsToBarClose > 0 &&
                        widget.secondsToBarClose < 3600 &&
                        constraints.maxWidth >= 355;

                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'XAUUSD',
                            style: TextStyle(
                              color: kTextPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                              height: 1,
                            ),
                          ),
                          const SizedBox(width: 10),
                          AnimatedBuilder(
                            animation: _flashCtrl,
                            builder: (_, _) {
                              final bidColor = Color.lerp(
                                    _flashColor,
                                    baseBidColor,
                                    Curves.easeOut.transform(_flashCtrl.value),
                                  ) ??
                                  baseBidColor;
                              return _quote(
                                'BID',
                                bidDisplay,
                                primary: true,
                                valueColor: bidColor,
                                skeleton: skeletonQuote,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          _quote(
                            'ASK',
                            askDisplay,
                            primary: false,
                            valueColor: live ? kTextPrimary : kMuted,
                            skeleton: skeletonQuote,
                          ),
                          const SizedBox(width: 9),
                          Container(width: 1, height: 11, color: kBorder),
                          const SizedBox(width: 9),
                          _spread(
                            spreadDisplay,
                            live: live,
                            skeleton: skeletonQuote,
                          ),
                          if (showSession) ...[
                            const SizedBox(width: 9),
                            Text(
                              upperSession,
                              style: TextStyle(
                                color: _sessionColor(upperSession),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                height: 1,
                              ),
                            ),
                          ],
                          if (showCountdown) ...[
                            const SizedBox(width: 9),
                            Text(
                              countdownText(widget.secondsToBarClose),
                              style: const TextStyle(
                                color: kMuted,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                fontFeatures: kTabularFigures,
                                height: 1,
                              ),
                            ),
                          ],
                          const SizedBox(width: 10),
                          _connStatus(statusColor, widget.connLabel, widget.ageSec),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            if (widget.onRefresh != null || ringActive) ...[
              const SizedBox(width: 4),
              _ReloadRing(
                active: ringActive,
                offline: offline,
                retryCountdownSec: widget.retryCountdownSec,
                onTap: widget.onRefresh,
              ),
            ],
          ],
        ),
        if (widget.showBrokerPrice)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text.rich(
              TextSpan(
                style: const TextStyle(
                  color: kMuted,
                  fontSize: 10,
                  fontFeatures: kTabularFigures,
                  height: 1.2,
                ),
                children: [
                  TextSpan(text: 'OANDA $bidDisplay  →  Broker '),
                  TextSpan(
                    text: brokerDisplay,
                    style: const TextStyle(
                      color: kTextPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.brokerOffset != 0)
                    TextSpan(text: '  (${signedNum(widget.brokerOffset)})'),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _quote(
    String label,
    String value, {
    required bool primary,
    required Color valueColor,
    required bool skeleton,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: kMuted,
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            height: 1,
          ),
        ),
        const SizedBox(width: 3),
        if (skeleton)
          ShimmerPill(
            width: primary ? 52 : 48,
            height: 11,
            radius: 3,
          )
        else
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: primary ? 15 : 14,
              fontWeight: primary ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: kTabularFigures,
              height: 1,
            ),
          ),
      ],
    );
  }

  Widget _spread(
    String value, {
    required bool live,
    required bool skeleton,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'SPREAD',
          style: TextStyle(
            color: kMuted,
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            height: 1,
          ),
        ),
        const SizedBox(width: 4),
        if (skeleton)
          const ShimmerPill(width: 26, height: 9, radius: 3)
        else
          Text(
            value,
            style: TextStyle(
              color: live ? kTextSecondary : kMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              fontFeatures: kTabularFigures,
              height: 1,
            ),
          ),
      ],
    );
  }

  Widget _connStatus(Color color, String label, double? age) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 9.0,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              height: 1,
            ),
          ),
          if (age != null && label != 'OFFLINE') ...[
            const SizedBox(width: 4),
            Text(
              '${age.toStringAsFixed(1)}s',
              style: const TextStyle(
                color: kMuted,
                fontSize: 9.0,
                fontFeatures: kTabularFigures,
                height: 1,
              ),
            ),
          ],
        ],
      ),
    );
    if (widget.onTapStatus == null) return pill;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTapStatus,
      child: pill,
    );
  }

  Color _sessionColor(String upper) {
    return switch (upper) {
      'LONDON' => kInfo,
      'NY' || 'NEW YORK' => kSecondaryLine,
      'OVERLAP' => kAmber,
      'ASIA' => kBull,
      'WEEKEND' => kBear,
      _ => kTextSecondary,
    };
  }
}

/// Thin animated reload/reconnect ring. Spins while connecting or syncing;
/// when offline and idle it turns into a subtle countdown progress ring.
/// Always tappable to force an immediate reconnect.
class _ReloadRing extends StatefulWidget {
  final bool active;
  final bool offline;
  final int retryCountdownSec;
  final VoidCallback? onTap;

  const _ReloadRing({
    required this.active,
    required this.offline,
    required this.retryCountdownSec,
    this.onTap,
  });

  @override
  State<_ReloadRing> createState() => _ReloadRingState();
}

class _ReloadRingState extends State<_ReloadRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _spin.repeat();
  }

  @override
  void didUpdateWidget(covariant _ReloadRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _spin.repeat();
    } else if (!widget.active && oldWidget.active) {
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final offline = widget.offline;
    final color = active ? kInfo : (offline ? _softOffline : kTextSecondary);
    final progress = widget.retryCountdownSec > 0
        ? (widget.retryCountdownSec / 10.0).clamp(0.08, 1.0).toDouble()
        : (offline ? 0.2 : 0.55);

    final label = active
        ? 'Menyinkronkan data…'
        : (offline
            ? 'Offline — ketuk untuk mencoba lagi'
            : 'Muat ulang data');

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Offline retry countdown ring (only when idle + offline)
                    if (offline && !active)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _ReloadRingPainter(
                          progress: progress,
                          color: color,
                          trackColor: kBorder,
                          offline: true,
                        ),
                        ),
                      ),
                    // Icons.refresh: spins smoothly while syncing/connecting,
                    // stays static otherwise; tapping still fires onRefresh.
                    RotationTransition(
                      turns: _spin,
                      child: Icon(
                        Icons.refresh_rounded,
                        size: 15,
                        color: active
                            ? color
                            : (offline ? _softOffline : kMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReloadRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final bool offline;

  const _ReloadRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.offline,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 1.8;
    if (radius <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = color;

    if (offline) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        arc,
      );
      canvas.drawCircle(
        center,
        1.7,
        Paint()..color = color.withValues(alpha: 0.85),
      );
      return;
    }
  }

  @override
  bool shouldRepaint(covariant _ReloadRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.offline != offline;
  }
}
