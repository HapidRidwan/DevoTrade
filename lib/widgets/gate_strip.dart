import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../core/formatters.dart';
import '../models/feed_status.dart';
import '../models/quant_snapshot.dart';
import 'shimmer.dart';

/// Compact single-row gate summary. Shows one status dot + short sentence and
/// opens a detail sheet listing G1–G6 with explanations when tapped.
///
/// When the API gate payload has not arrived yet (`snapshot == null`), the
/// strip falls back to a local summary built from WIB clock time and the
/// live tick: active session, live spread (Normal / Lebar), and LIVE/DELAYED
/// status. It never shows "Gate pasar belum tersedia".
class GateStrip extends StatelessWidget {
  final QuantSnapshot? snapshot;
  final bool shimmer;

  /// Optional live feed used by the local fallback summary.
  final FeedStatus? feed;
  /// Optional connection label ('LIVE' / 'DELAY' / 'OFFLINE').
  final String? connLabel;

  const GateStrip({
    super.key,
    required this.snapshot,
    this.shimmer = true,
    this.feed,
    this.connLabel,
  });

  static const _gateDefs = [
    ('G1_FEED_FRESHNESS', 'Feed', 'Data tick terbaru dari engine.'),
    ('G2_SPREAD', 'Spread', 'Spread bid/ask masih dalam batas normal.'),
    ('G3_HISTORY', 'Histori', 'Ketersediaan candle multi-timeframe.'),
    ('G4_SESSION_SPIKE', 'Sesi', 'Kondisi sesi pasar dan risiko lonjakan.'),
    ('G5_MTF_ALIGNMENT', 'MTF', 'Keselarasan bias antar timeframe.'),
    ('G6_NEWS_USD', 'News', 'Jadwal dan dampak berita USD.'),
  ];

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (snapshot == null && shimmer) {
      content = Shimmer(
        key: const ValueKey('gate_loading'),
        active: true,
        child: SizedBox(
          height: 30,
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: kSkeletonBase,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: 0.62,
                    child: Container(
                      height: 9,
                      decoration: BoxDecoration(
                        color: kSkeletonBase,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 26,
                height: 9,
                decoration: BoxDecoration(
                  color: kSkeletonBase,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (snapshot == null) {
      final nowUtc = DateTime.now().toUtc();
      final isWeekend = nowUtc.weekday == DateTime.saturday ||
          nowUtc.weekday == DateTime.sunday;
      final hour = nowUtc.hour;
      String sessionName;
      if (isWeekend) {
        sessionName = 'Weekend';
      } else if (hour >= 13 && hour < 16) {
        sessionName = 'Overlap London-NY';
      } else if (hour >= 7 && hour < 13) {
        sessionName = 'Sesi London';
      } else if (hour >= 16 && hour < 22) {
        sessionName = 'Sesi New York';
      } else {
        sessionName = 'Sesi Asia';
      }
      final tickSpread = feed?.latest?.spread;
      final spreadText = tickSpread == null
          ? 'Spread —'
          : 'Spread ${tickSpread.toStringAsFixed(2)} (${tickSpread > 0.35 ? 'Lebar' : 'Normal'})';
      final statusText = (connLabel != null && connLabel!.isNotEmpty)
          ? connLabel!
          : 'OFFLINE';
      final dotColor = (statusText == 'LIVE' && !isWeekend)
          ? kBull
          : (statusText == 'DELAY' ? kAmber : kBear);

      content = SizedBox(
        key: const ValueKey('gate_fallback'),
        height: 30,
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$sessionName • $spreadText • $statusText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kTextPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      final gates = computeGates(snapshot);
      final passCount =
          _gateDefs.where((d) => gates[d.$1]?.status == 'PASS').length;
      final hasBlock = gates.length < _gateDefs.length ||
          gates.values.any((g) => g.status != 'PASS' && g.status != 'WARN');
      final hasWarn = _gateDefs.any((d) => gates[d.$1]?.status == 'WARN');

      final Color dotColor = hasBlock ? kBear : (hasWarn ? kAmber : kBull);
      final String headline =
          hasBlock ? 'Tahan dulu' : (hasWarn ? 'Perhatian' : 'Siap entry');
      final String detail = hasBlock
          ? '$passCount/${_gateDefs.length} siap (cek detail)'
          : '$passCount/${_gateDefs.length} aman${hasWarn ? ' (cek detail)' : ''}';

      content = GestureDetector(
        key: const ValueKey('gate_ready'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _openDetail(context, gates),
        child: SizedBox(
          height: 30,
          child: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dotColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 11.5, height: 1.15),
                    children: [
                      TextSpan(
                        text: '$headline · ',
                        style: const TextStyle(
                          color: kTextPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: detail,
                        style: const TextStyle(
                          color: kTextSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: kMuted,
              ),
            ],
          ),
        ),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: content,
    );
  }

  void _openDetail(BuildContext context, Map<String, GateInfo> gates) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurface,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: GateSheetBody(
          gates: gates,
          upcomingNews: snapshot?.news.upcoming ?? const [],
        ),
      ),
    );
  }

  static Map<String, GateInfo> computeGates(QuantSnapshot? snapshot) {
    if (snapshot == null) return const {};
    final out = <String, GateInfo>{};
    final snap = snapshot;

    // G1 freshness
    final age = snap.feed.lastTickAgeSec;
    out['G1_FEED_FRESHNESS'] = GateInfo(
      status: age == null
          ? 'BLOCK'
          : (age <= Cfg.liveAgeSec
              ? 'PASS'
              : (age <= Cfg.staleAgeSec ? 'WARN' : 'BLOCK')),
      detail: 'Last tick ${ageSec(age)}',
    );

    // G2 spread
    final spread = snap.feed.spread;
    out['G2_SPREAD'] = GateInfo(
      status: spread == null
          ? 'WARN'
          : (spread <= 0.35
              ? 'PASS'
              : (spread <= 0.60 ? 'WARN' : 'BLOCK')),
      detail: 'Spread ${spread?.toStringAsFixed(2)}',
    );

    // G3 history
    final hist = snap.feed.candlesCounts.values.where((c) => c > 0).length;
    out['G3_HISTORY'] = GateInfo(
      status: hist >= 3 ? 'PASS' : 'BLOCK',
      detail: '$hist TF ready',
    );

    // G4 session
    final ses = snap.session;
    final liq = ses.liquidity?.toUpperCase() ?? '';
    out['G4_SESSION_SPIKE'] = GateInfo(
      status: (liq == 'LOW' || (ses.warn?.isNotEmpty ?? false))
          ? 'WARN'
          : 'PASS',
      detail: 'Sesi ${ses.name ?? '?'} · lik ${liq.isEmpty ? '?' : liq}',
    );

    // G5 MTF
    out['G5_MTF_ALIGNMENT'] = GateInfo(
      status: snap.mtfBias() == 'RANGE' ? 'WARN' : 'PASS',
      detail: 'Bias MTF ${snap.mtfBias()}',
      bias: snap.mtfBias(),
    );

    // G6 news
    final news = snap.news;
    out['G6_NEWS_USD'] = GateInfo(
      status: news.status == 'BLOCK'
          ? 'BLOCK'
          : (news.status == 'WARN' ? 'WARN' : 'PASS'),
      detail: news.note ?? 'News ${news.status}',
    );

    return out;
  }
}

/// Bottom sheet content listing all G1–G6 gates with their explanations.
class GateSheetBody extends StatelessWidget {
  final Map<String, GateInfo> gates;
  final List<NewsItem> upcomingNews;

  const GateSheetBody({
    super.key,
    required this.gates,
    this.upcomingNews = const [],
  });

  @override
  Widget build(BuildContext context) {
    final defs = GateStrip._gateDefs;
    final passCount =
        defs.where((d) => gates[d.$1]?.status == 'PASS').length;
    final hasBlock = gates.length < defs.length ||
        gates.values.any((g) => g.status != 'PASS' && g.status != 'WARN');
    final summaryColor = hasBlock
        ? kBear
        : (passCount == defs.length ? kBull : kAmber);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Detail Gate',
                    style: TextStyle(
                      color: kTextPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '$passCount/${defs.length} aman',
                  style: TextStyle(
                    color: summaryColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            const Text(
              'Ringkasan kondisi pasar sebelum entry.',
              style: TextStyle(color: kMuted, fontSize: 11),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: kBorder),
            for (final def in defs)
              _gateRow(def.$1, def.$2, def.$3, gates[def.$1]),
            if (upcomingNews.isNotEmpty) ...[
              const Divider(height: 1, color: kBorder),
              const SizedBox(height: 12),
              const Text(
                'Berita USD mendatang',
                style: TextStyle(
                  color: kTextPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              for (final n in upcomingNews)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: kAmber,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${n.title ?? 'High Impact'} · ${n.wib ?? '—'}'
                          '${n.inMin != null ? ' (±${n.inMin!.round()}m)' : ''}',
                          style: const TextStyle(
                            color: kTextSecondary,
                            fontSize: 11.5,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _gateRow(
    String key,
    String label,
    String description,
    GateInfo? gate,
  ) {
    final status = gate?.status ?? '';
    // Safe mapping: never surface a raw "UNKNOWN" string in the UI.
    //   PASS  -> AMAN (kBull)
    //   WARN  -> PERHATIAN (kAmber)
    //   BLOCK -> BLOKIR (kBear)
    //   else/empty/unknown -> MENUNGGU (kMuted)
    final (color, statusLabel) = switch (status.toUpperCase()) {
      'PASS' => (kBull, 'AMAN'),
      'WARN' => (kAmber, 'PERHATIAN'),
      'BLOCK' => (kBear, 'BLOKIR'),
      _ => (kMuted, 'MENUNGGU'),
    };
    final detail = (gate?.detail?.trim().isNotEmpty ?? false)
        ? gate!.detail!
        : description;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 4),
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: kTextPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      key.split('_').first,
                      style: const TextStyle(
                        color: kMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: color,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: const TextStyle(
                    color: kTextSecondary,
                    fontSize: 11,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  description,
                  style: const TextStyle(
                    color: kMuted,
                    fontSize: 10.2,
                    height: 1.25,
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
