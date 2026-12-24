import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/alert_signal.dart';

/// Floating in-app notification banner shown at the top of the screen when a
/// new signal or status update arrives. Slides in smoothly, auto-dismisses
/// after ~4 seconds, can be swiped away, and jumps to the Sinyal tab on tap.
class InAppAlertBannerHost extends StatefulWidget {
  final Stream<AlertSignal> stream;
  final VoidCallback onTapAlert;
  final Widget child;

  const InAppAlertBannerHost({
    super.key,
    required this.stream,
    required this.onTapAlert,
    required this.child,
  });

  @override
  State<InAppAlertBannerHost> createState() => _InAppAlertBannerHostState();
}

class _InAppAlertBannerHostState extends State<InAppAlertBannerHost> {
  StreamSubscription<AlertSignal>? _sub;
  final List<AlertSignal> _queue = [];
  AlertSignal? _current;
  bool _visible = false;
  Timer? _dismissTimer;
  Timer? _swapTimer;

  @override
  void initState() {
    super.initState();
    _sub = widget.stream.listen(_enqueue);
  }

  @override
  void didUpdateWidget(covariant InAppAlertBannerHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stream != widget.stream) {
      _sub?.cancel();
      _sub = widget.stream.listen(_enqueue);
    }
  }

  void _enqueue(AlertSignal signal) {
    if (!mounted) return;
    _queue.add(signal);
    if (_current == null) {
      _showNext();
    }
  }

  void _showNext() {
    if (!mounted || _queue.isEmpty) {
      _current = null;
      return;
    }
    final next = _queue.removeAt(0);
    setState(() {
      _current = next;
      _visible = true;
    });
    _dismissTimer?.cancel();
    _dismissTimer = Timer(const Duration(seconds: 4), _dismissCurrent);
  }

  void _dismissCurrent() {
    _dismissTimer?.cancel();
    if (!mounted) return;
    if (_visible) {
      setState(() => _visible = false);
    }
    _swapTimer?.cancel();
    _swapTimer = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      setState(() => _current = null);
      if (_queue.isNotEmpty) {
        _showNext();
      }
    });
  }

  Color _accentFor(AlertSignal s) {
    final st = s.normalizedStatus;
    if (st == 'TP1_HIT' || st == 'TP2_HIT') return kBull;
    if (st == 'SL_HIT') return kBear;
    if (st == 'EXPIRED') return kAmber;
    if (s.plan.isBuy) return kBull;
    if (s.plan.isSell) return kBear;
    return kAmber;
  }

  IconData _iconFor(AlertSignal s) {
    final st = s.normalizedStatus;
    if (st == 'TP1_HIT' || st == 'TP2_HIT') return Icons.check_circle_rounded;
    if (st == 'SL_HIT') return Icons.cancel_rounded;
    if (st == 'EXPIRED') return Icons.schedule_rounded;
    if (s.plan.isBuy) return Icons.trending_up_rounded;
    if (s.plan.isSell) return Icons.trending_down_rounded;
    return Icons.notifications_active_rounded;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _dismissTimer?.cancel();
    _swapTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return Stack(
      children: [
        widget.child,
        if (current != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  offset: _visible ? Offset.zero : const Offset(0, -1.25),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 220),
                    opacity: _visible ? 1 : 0,
                    child: Dismissible(
                      key: ValueKey('banner_${current.dedupeKey}_${current.updatedAtMs}'),
                      direction: DismissDirection.horizontal,
                      onDismissed: (_) => _dismissCurrent(),
                      child: GestureDetector(
                        onTap: () {
                          _dismissCurrent();
                          widget.onTapAlert();
                        },
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) < -120) {
                            _dismissCurrent();
                          }
                        },
                        child: _buildCard(current),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCard(AlertSignal s) {
    final accent = _accentFor(s);
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: kElevated.withValues(alpha: 0.97),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.65), width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(_iconFor(s), color: accent, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.notifTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: kTextPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          s.statusLabel,
                          style: TextStyle(
                            color: accent,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.notifBody,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: kTextSecondary,
                      fontSize: 11,
                      fontFeatures: kTabularFigures,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 16, color: kMuted),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: _dismissCurrent,
            ),
          ],
        ),
      ),
    );
  }
}
