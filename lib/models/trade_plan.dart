import '../core/formatters.dart';

class LotCalc {
  final double? balance;
  final double? riskPct;
  final double? riskUsd;
  final double? slDistUsd;
  final double? rawLot;
  final double? suggestedLot;
  final String? note;

  const LotCalc({
    required this.balance,
    required this.riskPct,
    required this.riskUsd,
    required this.slDistUsd,
    required this.rawLot,
    required this.suggestedLot,
    required this.note,
  });

  static LotCalc? parse(dynamic raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    return LotCalc(
      balance: toDoubleOrNull(j['balance']),
      riskPct: toDoubleOrNull(j['risk_pct']),
      riskUsd: toDoubleOrNull(j['risk_usd']),
      slDistUsd: toDoubleOrNull(j['sl_dist_usd']),
      rawLot: toDoubleOrNull(j['raw_lot']),
      suggestedLot: toDoubleOrNull(j['suggested_lot']),
      note: j['note'] as String?,
    );
  }
}

/// One trading plan (scalping or intraday).
class TradePlan {
  /// BUY / SELL / WAIT
  final String? decision;
  final double? confidence;
  final String? setupName;
  final double? entryZoneMin;
  final double? entryZoneMax;
  final double? entryRef;
  final double? sl;
  final double? tp1;
  final double? tp2;
  final double? slDistUsd;
  final double? rrTp1;
  final double? rrTp2;
  final double? bepTrigger;
  final String? trailingRule;
  final String? invalidation;
  final String? reason;
  final double? oandaEntryRef;
  final double? brokerOffsetApplied;
  final LotCalc? lotCalc;
  final List<String> gateOverrides;

  const TradePlan({
    required this.decision,
    required this.confidence,
    required this.setupName,
    required this.entryZoneMin,
    required this.entryZoneMax,
    required this.entryRef,
    required this.sl,
    required this.tp1,
    required this.tp2,
    required this.slDistUsd,
    required this.rrTp1,
    required this.rrTp2,
    required this.bepTrigger,
    required this.trailingRule,
    required this.invalidation,
    required this.reason,
    required this.oandaEntryRef,
    required this.brokerOffsetApplied,
    required this.lotCalc,
    required this.gateOverrides,
  });

  factory TradePlan.fromJson(Map<String, dynamic> j) {
    final ez = j['entry_zone'];
    double? zoneMin =
        (ez is Map) ? toDoubleOrNull(ez['min']) : toDoubleOrNull(j['entry_zone']);
    double? zoneMax =
        (ez is Map) ? toDoubleOrNull(ez['max']) : toDoubleOrNull(j['entry_zone']);
    zoneMax ??= zoneMin;

    final overrides = <String>[];
    final rawOv = j['gate_overrides'];
    if (rawOv is List) {
      rawOv.whereType<String>().forEach(overrides.add);
    }

    final rawDecision = (j['decision'] ?? j['direction']) as String?;
    return TradePlan(
      decision: rawDecision?.trim().toUpperCase(),
      confidence: toDoubleOrNull(j['confidence']),
      setupName: j['setup_name'] as String?,
      entryZoneMin: zoneMin,
      entryZoneMax: zoneMax,
      entryRef: toDoubleOrNull(j['entry_ref']),
      sl: toDoubleOrNull(j['sl']),
      tp1: toDoubleOrNull(j['tp1']),
      tp2: toDoubleOrNull(j['tp2']),
      slDistUsd: toDoubleOrNull(j['sl_dist_usd']),
      rrTp1: toDoubleOrNull(j['rr_tp1']),
      rrTp2: toDoubleOrNull(j['rr_tp2']),
      bepTrigger: toDoubleOrNull(j['bep_trigger']),
      trailingRule: j['trailing_rule'] as String?,
      invalidation: j['invalidation'] as String?,
      reason: j['reason'] as String?,
      oandaEntryRef: toDoubleOrNull(j['oanda_entry_ref']),
      brokerOffsetApplied: toDoubleOrNull(j['broker_offset_applied']),
      lotCalc: LotCalc.parse(j['lot_calc']),
      gateOverrides: overrides,
    );
  }

  /// Sanity check per spec: recompute BEP when the server value is inverted.
  double? get displayBep {
    final dist = effectiveSlDistUsd;
    if (decision == 'WAIT' || entryRef == null || dist == null || dist <= 0) {
      return bepTrigger;
    }
    final ref = entryRef!;
    final bep = bepTrigger;
    if (decision == 'BUY') {
      if (bep == null || bep <= ref) {
        return ref + dist;
      }
      return bep;
    }
    if (decision == 'SELL') {
      if (bep == null || bep >= ref) {
        return ref - dist;
      }
      return bep;
    }
    return bep;
  }

  bool get isWait => (decision?.toUpperCase()) == 'WAIT';
  bool get isBuy => (decision?.toUpperCase()) == 'BUY';
  bool get isSell => (decision?.toUpperCase()) == 'SELL';

  /// USD distance between entry and SL: server value or local fallback.
  double? get effectiveSlDistUsd {
    if (slDistUsd != null) return slDistUsd;
    if (entryRef == null || sl == null) return null;
    return (entryRef! - sl!).abs();
  }

  double? get _riskDist {
    if (entryRef == null || sl == null) return null;
    final d = (entryRef! - sl!).abs();
    return d > 0 ? d : null;
  }

  double? get computedRrTp1 {
    final risk = _riskDist;
    if (risk == null || entryRef == null || tp1 == null) return null;
    return (tp1! - entryRef!).abs() / risk;
  }

  double? get computedRrTp2 {
    final risk = _riskDist;
    if (risk == null || entryRef == null || tp2 == null) return null;
    return (tp2! - entryRef!).abs() / risk;
  }

  /// Local/server R:R only — never parsed from free-form LLM text.
  double? get effectiveRrTp1 => rrTp1 ?? computedRrTp1;
  double? get effectiveRrTp2 => rrTp2 ?? computedRrTp2;

  /// Broker-ready copy string: prices shifted by [brokerOffset] with the
  /// local calculator's safe lot filled in.
  String brokerCopyTextLocal(double brokerOffset, double safeLot) {
    if (isWait || entryRef == null) {
      return 'XAUUSD WAIT | ${reason ?? 'no setup yet'}';
    }
    String off(double? v) =>
        v == null ? '—' : (v + brokerOffset).toStringAsFixed(2);
    return 'XAUUSD $decision | Entry: ${off(entryRef)} | SL: '
        '${off(sl)} | TP1: ${off(tp1)} | TP2: '
        '${off(tp2)} | BEP: ${off(displayBep)} | Lot: '
        '${safeLot.toStringAsFixed(2)}';
  }
}
