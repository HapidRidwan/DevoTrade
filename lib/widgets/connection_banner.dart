import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Slim status strip: LIVE/STALE/OFFLINE + age, shown when not green.
class ConnectionBanner extends StatelessWidget {
  final String label; // LIVE / STALE / OFFLINE
  final double? ageSec;
  final String hint;

  const ConnectionBanner({
    super.key,
    required this.label,
    required this.hint,
    this.ageSec,
  });

  @override
  Widget build(BuildContext context) {
    if (label == 'LIVE') return const SizedBox.shrink();
    final isDelay = label == 'DELAY' || label == 'STALE';
    final color = isDelay ? kAmber : kBear;
    return Container(
      height: 28,
      alignment: Alignment.center,
      color: color.withValues(alpha: 0.14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
          Text(
            isDelay ? 'Delay' : 'Offline',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (ageSec != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '${ageSec!.toStringAsFixed(1)}s',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          Expanded(
            child: Text(
              '  $hint',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kTextSecondary, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
