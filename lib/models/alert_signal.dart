import 'package:flutter/material.dart';

import '../core/formatters.dart';
import 'trade_plan.dart';

/// Individual AI voter entry inside backend `consensus.voters`.
class ConsensusVoter {
  final String model;
  final String decision; // BUY | SELL | WAIT
  final double confidence; // 0.0 - 1.0
  final String reason;

  const ConsensusVoter({
    required this.model,
    required this.decision,
    required this.confidence,
    required this.reason,
  });

  factory ConsensusVoter.fromJson(Map<String, dynamic> j) {
    var c = toDoubleOrNull(j['confidence']) ?? 0.0;
    if (c > 1.0) c = c / 100.0;
    return ConsensusVoter(
      model: (j['model'] ?? 'AI').toString(),
      decision: (j['decision'] ?? 'WAIT').toString().toUpperCase(),
      confidence: c.clamp(0.0, 1.0),
      reason: (j['reason'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'model': model,
        'decision': decision,
        'confidence': confidence,
        'reason': reason,
      };
}

/// A background-watcher signal (from `/overlay/latest` or `/alerts/recent`).
class AlertSignal {
  final String? alertId;
  final String? event; // NEW_SIGNAL | HIT_TP1 | HIT_TP2 | HIT_SL | BEP_HIT | TP1_CLOSED | EXPIRED | SUPERSEDED
  final String? status; // ACTIVE | TP1_HIT | TP1_CLOSED | TP2_HIT | BEP_HIT | SL_HIT | EXPIRED | SUPERSEDED
  final String? statusNote;
  final String? statusUpdatedAt;
  final bool tp1Notified;
  final double? livePrice;
  final String? updatedAt;
  final String? symbol;
  final String? mode; // scalping / intraday
  final String? trigger;
  final String? provider;
  final TradePlan plan;
  final List<double> supports;
  final List<double> resistances;

  // Legacy & backend consensus voting metadata (all backward compatible)
  final int? votesFor;
  final int? votesTotal;
  final String? grade;
  final String? qualityGrade; // A+ | A | NO_TRADE
  final String? votesSummary;
  final List<ConsensusVoter> consensusVoters;
  final int? agreeCount;
  final int? totalVoters;
  final double? agreeRatio;
  final double? avgConfidence;
  final List<String> failReasons;
  final bool? slBufferApplied;
  final double? slDist;

  const AlertSignal({
    required this.updatedAt,
    required this.symbol,
    required this.mode,
    required this.trigger,
    required this.provider,
    required this.plan,
    required this.supports,
    required this.resistances,
    this.alertId,
    this.event,
    this.status,
    this.statusNote,
    this.statusUpdatedAt,
    this.tp1Notified = false,
    this.livePrice,
    this.votesFor,
    this.votesTotal,
    this.grade,
    this.qualityGrade,
    this.votesSummary,
    this.consensusVoters = const [],
    this.agreeCount,
    this.totalVoters,
    this.agreeRatio,
    this.avgConfidence,
    this.failReasons = const [],
    this.slBufferApplied,
    this.slDist,
  });

  static String? _str(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static double? _normConf(dynamic v) {
    final d = toDoubleOrNull(v);
    if (d == null) return null;
    return (d > 1.0 ? d / 100.0 : d).clamp(0.0, 1.0);
  }

  static String? _normEvent(dynamic raw, String? status) {
    final direct = _str(raw)?.toUpperCase();
    if (direct != null) return direct;
    switch (status) {
      case 'TP1_HIT':
        return 'HIT_TP1';
      case 'TP1_CLOSED':
        return 'TP1_CLOSED';
      case 'TP2_HIT':
        return 'HIT_TP2';
      case 'BEP_HIT':
        return 'BEP_HIT';
      case 'SL_HIT':
        return 'HIT_SL';
      case 'EXPIRED':
        return 'EXPIRED';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'SUPERSEDED';
      case 'ACTIVE':
        return 'NEW_SIGNAL';
    }
    return null;
  }

  static String? _normStatus(dynamic raw, String? event) {
    final direct = _str(raw)?.toUpperCase();
    if (direct != null) return direct;
    switch (event) {
      case 'NEW_SIGNAL':
        return 'ACTIVE';
      case 'HIT_TP1':
        return 'TP1_HIT';
      case 'TP1_CLOSED':
        return 'TP1_CLOSED';
      case 'HIT_TP2':
        return 'TP2_HIT';
      case 'BEP_HIT':
        return 'BEP_HIT';
      case 'HIT_SL':
        return 'SL_HIT';
      case 'EXPIRED':
        return 'EXPIRED';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'SUPERSEDED';
    }
    return null;
  }

  static List<double> _numList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map(toDoubleOrNull).whereType<double>().toList(growable: false);
  }

  /// Parse the `overlay` object. Returns null when payload is null/empty.
  static AlertSignal? tryParseOverlay(dynamic raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    if (j.isEmpty) return null;
    final rawStatus = _normStatus(j['status'], _str(j['event'])?.toUpperCase());
    final rawEvent = _normEvent(j['event'], rawStatus);
    final plan = j.containsKey('decision') ||
            j.containsKey('direction') ||
            j.containsKey('entry_ref')
        ? TradePlan.fromJson(j)
        : const TradePlan(
            decision: null,
            confidence: null,
            setupName: null,
            entryZoneMin: null,
            entryZoneMax: null,
            entryRef: null,
            sl: null,
            tp1: null,
            tp2: null,
            slDistUsd: null,
            rrTp1: null,
            rrTp2: null,
            bepTrigger: null,
            trailingRule: null,
            invalidation: null,
            reason: null,
            oandaEntryRef: null,
            brokerOffsetApplied: null,
            lotCalc: null,
            gateOverrides: [],
          );
    final tp1Flag = j['tp1_notified'];

    final consRaw = j['consensus'];
    final cons = consRaw is Map ? Map<String, dynamic>.from(consRaw) : null;
    final votersRaw = cons?['voters'];
    final voters = votersRaw is List
        ? votersRaw
            .whereType()
            .map((e) => ConsensusVoter.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <ConsensusVoter>[];
    final failsRaw = cons?['fail_reasons'];
    final failReasons = failsRaw is List
        ? failsRaw.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    final agreeCount = toDoubleOrNull(cons?['agree_count'])?.round();
    final totalVoters = toDoubleOrNull(cons?['total_voters'])?.round();
    final agreeRatio = toDoubleOrNull(cons?['agree_ratio']);
    final avgConf = _normConf(cons?['avg_confidence']);

    int? votesFor = toDoubleOrNull(j['votes_for'])?.round() ?? agreeCount;
    int? votesTotal = toDoubleOrNull(j['votes_total'])?.round() ?? totalVoters;

    final qualityGrade = _str(j['quality_grade'] ?? cons?['quality_grade'])?.toUpperCase();
    final votesSummary = _str(j['votes_summary'] ?? cons?['votes_summary']);
    final slBufRaw = j['sl_buffer_applied'];
    final bool? slBufferApplied = slBufRaw == null
        ? null
        : (slBufRaw == true || slBufRaw == 1 || slBufRaw == 'true');
    final slDist = toDoubleOrNull(j['sl_dist'] ?? j['sl_dist_usd']);

    return AlertSignal(
      alertId: _str(j['id'] ?? j['signal_id']),
      event: rawEvent,
      status: rawStatus,
      statusNote: _str(j['status_note']),
      statusUpdatedAt: _str(j['status_updated_at']),
      tp1Notified: tp1Flag == true || tp1Flag == 1 || tp1Flag == 'true',
      livePrice: toDoubleOrNull(j['live_price']),
      updatedAt: _str(j['updated_at']),
      symbol: _str(j['symbol']) ?? 'XAUUSD',
      mode: _str(j['mode'])?.toLowerCase(),
      trigger: _str(j['trigger']),
      provider: _str(j['provider'] ?? j['model_used']),
      plan: plan,
      supports: _numList(j['supports']),
      resistances: _numList(j['resistances']),
      votesFor: votesFor,
      votesTotal: votesTotal,
      grade: _str(j['grade'] ?? qualityGrade),
      qualityGrade: qualityGrade,
      votesSummary: votesSummary,
      consensusVoters: voters,
      agreeCount: agreeCount,
      totalVoters: totalVoters,
      agreeRatio: agreeRatio,
      avgConfidence: avgConf,
      failReasons: failReasons,
      slBufferApplied: slBufferApplied,
      slDist: slDist,
    );
  }

  /// Response of `GET /overlay/latest` -> `{symbol, overlay|null}`.
  static AlertSignal? parseLatestResponse(Map<String, dynamic> j) {
    return tryParseOverlay(j['overlay']);
  }

  /// Response of `GET /alerts/recent` -> list of signals.
  static List<AlertSignal> parseRecentList(Map<String, dynamic> j) {
    final raw = j['alerts'];
    if (raw is! List) return const [];
    return raw
        .whereType()
        .map((e) => tryParseOverlay(Map<String, dynamic>.from(e)))
        .whereType<AlertSignal>()
        .toList(growable: false);
  }

  static int _timeMs(String? raw) {
    if (raw == null || raw.isEmpty) return 0;
    final dt = DateTime.tryParse(raw);
    if (dt != null) return dt.toUtc().millisecondsSinceEpoch;
    final n = double.tryParse(raw);
    if (n == null) return 0;
    return n > 100000000000 ? n.round() : (n * 1000).round();
  }

  int get updatedAtMs => _timeMs(updatedAt ?? statusUpdatedAt);

  /// Normalized confidence guaranteed in 0.0 - 1.0 even for legacy > 1.0 rows.
  double? get normalizedConfidence {
    final c = plan.confidence ?? avgConfidence;
    if (c == null) return null;
    return (c > 1.0 ? c / 100.0 : c).clamp(0.0, 1.0);
  }

  String? get normalizedStatus {
    final s = status;
    if (s != null && s.isNotEmpty) return s;
    switch (event) {
      case 'NEW_SIGNAL':
        return 'ACTIVE';
      case 'HIT_TP1':
        return 'TP1_HIT';
      case 'TP1_CLOSED':
        return 'TP1_CLOSED';
      case 'HIT_TP2':
        return 'TP2_HIT';
      case 'BEP_HIT':
        return 'BEP_HIT';
      case 'HIT_SL':
        return 'SL_HIT';
      case 'EXPIRED':
        return 'EXPIRED';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'SUPERSEDED';
    }
    return null;
  }

  (Color bg, Color text) get statusColors {
    switch (normalizedStatus) {
      case 'TP1_HIT':
      case 'TP1_CLOSED':
        return (const Color(0x1F2E9E6E), const Color(0xFF5BC496));
      case 'TP2_HIT':
        return (const Color(0x1F2E9E6E), const Color(0xFF2E9E6E));
      case 'BEP_HIT':
      case 'EXPIRED':
        return (const Color(0x1FD9AE68), const Color(0xFFD9AE68));
      case 'SL_HIT':
        return (const Color(0x1FC95353), const Color(0xFFE07A7A));
      case 'SUPERSEDED':
      case 'DIGANTI':
        return (const Color(0x1F64748B), const Color(0xFF64748B));
      case 'ACTIVE':
      default:
        return (const Color(0x1F4B7CC9), const Color(0xFF4B7CC9));
    }
  }

  String get dedupeKey {
    final id = alertId?.trim() ?? '';
    if (id.isNotEmpty) {
      final ev = event ?? normalizedStatus ?? '';
      return ev.isEmpty ? id : '$id:$ev';
    }
    final p = plan;
    return '${updatedAt ?? ''}_${mode ?? ''}_${p.decision ?? ''}_${event ?? ''}';
  }

  bool get actionable => !plan.isWait && qualityGrade != 'NO_TRADE';

  /// Compact AI consensus label (`votes_summary` from server or `4/5 BUY`).
  String? get votingSummary {
    if (votesSummary != null && votesSummary!.isNotEmpty) {
      return votesSummary;
    }
    final f = votesFor;
    final t = votesTotal;
    if (f == null || t == null || t <= 0 || f < 0 || f > t) return null;
    final d = (plan.decision ?? '').toUpperCase();
    if (d.isEmpty || d == 'WAIT') return '$f/$t';
    return '$f/$t $d';
  }

  /// Quality badge shown on the card header (`A+` / `A`).
  String? get gradeBadge {
    if (plan.isWait || qualityGrade == 'NO_TRADE') return null;
    final qg = qualityGrade?.trim().toUpperCase();
    if (qg == 'A+' || qg == 'A' || qg == 'B+') return qg;
    final g = grade?.trim().toUpperCase();
    if (g == 'A+' || g == 'A' || g == 'B+') return g;
    final c = normalizedConfidence;
    if (c == null) return null;
    if (c >= 0.85) return 'A+';
    if (c >= 0.75) return 'A';
    return null;
  }

  bool isOverlayActive({double? livePrice, DateTime? now}) {
    final st = normalizedStatus;
    if (st == 'SL_HIT' ||
        st == 'TP2_HIT' ||
        st == 'TP1_CLOSED' ||
        st == 'BEP_HIT' ||
        st == 'EXPIRED' ||
        st == 'SUPERSEDED' ||
        st == 'MOMENTUM' ||
        st == 'DIGANTI') {
      return false;
    }
    if (st == null || st.isEmpty) {
      final updated = _timeMs(statusUpdatedAt ?? updatedAt);
      if (updated > 0) {
        final refMs = updated < 100000000000 ? updated * 1000 : updated;
        final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
        final ageMin = (nowMs - refMs) / 60000.0;
        final limitMin = (mode?.toLowerCase().startsWith('intra') ?? false) ? 60.0 : 15.0;
        if (ageMin > limitMin) return false;
      }
      final px = livePrice ?? this.livePrice;
      final p = plan;
      if (px != null) {
        if (p.isBuy) {
          if (p.sl != null && px <= p.sl!) return false;
          if (p.tp2 != null && px >= p.tp2!) return false;
        } else if (p.isSell) {
          if (p.sl != null && px >= p.sl!) return false;
          if (p.tp2 != null && px <= p.tp2!) return false;
        }
      }
    }
    return true;
  }

  String get _modeTag {
    final m = (mode ?? '').toLowerCase();
    if (m.startsWith('intra')) return 'INTRADAY';
    if (m.isNotEmpty) return 'SCALP';
    return '';
  }

  String get statusLabel {
    switch (normalizedStatus) {
      case 'TP1_HIT':
        return 'TP1 HIT';
      case 'TP1_CLOSED':
        return 'TP1 CLOSED';
      case 'TP2_HIT':
        return 'TP2 HIT';
      case 'BEP_HIT':
        return 'BEP HIT';
      case 'SL_HIT':
        return 'SL HIT';
      case 'EXPIRED':
        return 'EXPIRED';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'DIGANTI';
      case 'ACTIVE':
      default:
        return 'ACTIVE';
    }
  }

  bool get isActiveLifecycle {
    final s = normalizedStatus;
    return s == null || s == 'ACTIVE' || s == 'TP1_HIT';
  }

  String get notifTitle {
    final dir = (plan.decision ?? '').trim().toUpperCase();
    if ((event ?? '').toUpperCase() == 'MOMENTUM') {
      return 'XAUUSD Momentum $dir — Pantau Entry';
    }
    final tag = _modeTag.isEmpty ? '' : ' ($_modeTag)';
    final g = gradeBadge != null ? ' [$gradeBadge]' : '';
    switch (normalizedStatus) {
      case 'TP1_HIT':
      case 'TP1_CLOSED':
        return 'XAUUSD TP1 Tercapai (Geser BEP)';
      case 'TP2_HIT':
        return 'XAUUSD TP2 Tercapai';
      case 'BEP_HIT':
        return 'XAUUSD BEP Tersentuh';
      case 'SL_HIT':
        return 'XAUUSD SL Tersentuh';
      case 'EXPIRED':
        return 'XAUUSD Setup Expired';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'XAUUSD Sinyal Diganti';
      case 'ACTIVE':
      default:
        return 'XAUUSD ${dir.isEmpty ? 'SIGNAL' : dir}$tag$g';
    }
  }

  String _shortNote(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 90) return clean;
    return '${clean.substring(0, 87)}\u2026';
  }

  String get notifBody {
    final p = plan;
    final head = <String>[];
    if (p.entryRef != null) head.add('Entry ${p.entryRef!.toStringAsFixed(2)}');
    if (p.sl != null) head.add('SL ${p.sl!.toStringAsFixed(2)}');
    if (p.tp1 != null) head.add('TP1 ${p.tp1!.toStringAsFixed(2)}');
    final rawNote = (statusNote != null && statusNote!.trim().isNotEmpty)
        ? statusNote!
        : (p.reason ?? '');
    final note = _shortNote(rawNote);
    if (head.isEmpty) {
      return note.isNotEmpty ? note : (p.setupName ?? 'Update sinyal XAUUSD');
    }
    final tail = note.isNotEmpty ? note : (p.setupName ?? 'Update sinyal');
    return '${head.join(' | ')} | $tail';
  }

  String brokerCopyText(double brokerOffset) {
    final p = plan;
    if (p.isWait || p.entryRef == null) {
      return 'XAUUSD WAIT | ${p.reason ?? 'no setup yet'}';
    }

    String off(double? v) =>
        v == null ? '—' : (v + brokerOffset).toStringAsFixed(2);
    return 'XAUUSD ${p.decision} | Entry: ${off(p.entryRef)} | SL: '
        '${off(p.sl)} | TP1: ${off(p.tp1)} | TP2: '
        '${off(p.tp2)} | BEP: ${off(p.displayBep)} | Lot: '
        '${p.lotCalc?.suggestedLot?.toStringAsFixed(2) ?? '\u2014'}';
  }

  String brokerCopyTextLocal(double brokerOffset, double safeLot) {
    final p = plan;
    if (p.isWait || p.entryRef == null) {
      return 'XAUUSD WAIT | ${p.reason ?? 'no setup yet'}';
    }

    String off(double? v) =>
        v == null ? '—' : (v + brokerOffset).toStringAsFixed(2);
    return 'XAUUSD ${p.decision} | Entry: ${off(p.entryRef)} | SL: '
        '${off(p.sl)} | TP1: ${off(p.tp1)} | TP2: '
        '${off(p.tp2)} | BEP: ${off(p.displayBep)} | Lot: '
        '${safeLot.toStringAsFixed(2)}';
  }

  Map<String, dynamic> toJson() => {
        'id': alertId,
        'event': event,
        'status': status,
        'status_note': statusNote,
        'status_updated_at': statusUpdatedAt,
        'tp1_notified': tp1Notified,
        'live_price': livePrice,
        'updated_at': updatedAt,
        'symbol': symbol,
        'mode': mode,
        'trigger': trigger,
        'provider': provider,
        'decision': plan.decision,
        'setup_name': plan.setupName,
        'entry_ref': plan.entryRef,
        'sl': plan.sl,
        'tp1': plan.tp1,
        'tp2': plan.tp2,
        'bep': plan.displayBep,
        'confidence': plan.confidence,
        'reason': plan.reason,
        'votes_for': votesFor,
        'votes_total': votesTotal,
        'grade': grade,
        'quality_grade': qualityGrade,
        'votes_summary': votesSummary,
        'sl_buffer_applied': slBufferApplied,
        'sl_dist': slDist,
        if (consensusVoters.isNotEmpty)
          'consensus': {
            'agree_count': agreeCount,
            'total_voters': totalVoters,
            'agree_ratio': agreeRatio,
            'avg_confidence': avgConfidence,
            'fail_reasons': failReasons,
            'voters': consensusVoters.map((v) => v.toJson()).toList(),
          },
      };
}