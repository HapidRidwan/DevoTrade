import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/quant_snapshot.dart';

/// USD high-impact news strip: status badge + upcoming items with WIB times.
///
/// States (never stuck on "UNKNOWN"/"MENUNGGU"):
/// - SYNC       → while a news fetch is actively in progress.
/// - AMAN (green) → data finished but no high-impact USD schedule (or CLEAR).
/// - WASPADA (amber) → high-impact news is near (WARN/near by).
/// - HOLD (red)   → news is releasing/blocking the market (BLOCK).
class NewsStrip extends StatelessWidget {
  final NewsInfo news;

  /// When true, shows SYNC badge (used during active fetch).
  final bool isLoading;

  const NewsStrip({super.key, required this.news, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    final status = news.status;
    final note = news.note;

    // Active fetch → SYNC.
    if (isLoading) return _syncBadge(context);

    // Unknown/empty API payload → AMAN with clear "no schedule" note.
    final effectiveStatus = status.trim().toUpperCase().isEmpty
        ? 'UNKNOWN'
        : status.trim().toUpperCase();
    if (!news.activeBlock && effectiveStatus == 'UNKNOWN') {
      return _syncBadge(context);
    }

    // CLEAR with no upcoming items → AMAN + default note.
    if (effectiveStatus == 'CLEAR' && news.upcoming.isEmpty) {
      return _amanBadge(
        context,
        'AMAN',
        note ?? 'Berita USD: Tidak ada jadwal high-impact dalam 60 menit',
      );
    }

    // Derive display label + color per the spec:
    //   SYNC = fetching, WASPADA = news near, HOLD = releasing/blocked.
    final bool isHolding = news.activeBlock || effectiveStatus == 'BLOCK';
    final bool isWarn = effectiveStatus == 'WARN';
    final String label = isHolding
        ? 'HOLD'
        : (isWarn ? 'WASPADA' : 'AMAN');
    final Color color = isHolding
        ? kBear
        : (isWarn ? kAmber : kBull);

    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                  borderRadius: BorderRadius.circular(kRadiusSm),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  note ?? 'Berita USD high-impact',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: kTextPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (news.activeBlock) ...[
            const SizedBox(height: 4),
            Text(
              'Active block aktif — hindari entry baru',
              style: const TextStyle(
                  color: kBear,
                  fontSize: 11,
                  fontWeight: FontWeight.w600),
            ),
          ],
          if (news.upcoming.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final n in news.upcoming)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 12, color: kAmber),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        n.title ?? 'High Impact USD',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: kTextPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      n.wib ?? (n.utc != null ? unixToWib(n.utc!) : '—'),
                      style: const TextStyle(
                          color: kInfo,
                          fontSize: 11,
                          fontFeatures: kTabularFigures),
                    ),
                    if (n.inMin != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          '±${n.inMin!.round()}m',
                          style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 11,
                              fontFeatures: kTabularFigures),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _syncBadge(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: kInfo.withValues(alpha: 0.14),
              border: Border.all(color: kInfo.withValues(alpha: 0.45)),
              borderRadius: BorderRadius.circular(kRadiusSm),
            ),
            child: const Text(
              'SYNC',
              style: TextStyle(
                  color: kInfo,
                  fontSize: 11,
                  fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Mengambil jadwal berita USD…',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: kTextPrimary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amanBadge(BuildContext context, String label, String note) {
    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: kBull.withValues(alpha: 0.14),
              border: Border.all(color: kBull.withValues(alpha: 0.45)),
              borderRadius: BorderRadius.circular(kRadiusSm),
            ),
            child: Text(
              label,
              style: TextStyle(
                  color: kBull,
                  fontSize: 11,
                  fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kTextPrimary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
