import '../core/formatters.dart';
import '../models/trade_plan.dart';

/// XAUUSD lot / margin / risk calculator.
/// 1 lot = 100 oz. Margin = (lot * 100 * entry) / leverage.
class LotCalculator {
  final double balance;
  final double riskPct;
  final int leverage;
  final double entry;
  final double sl;
  final double? tp1;
  final double brokerOffset;

  const LotCalculator({
    required this.balance,
    required this.riskPct,
    required this.leverage,
    required this.entry,
    required this.sl,
    this.tp1,
    this.brokerOffset = 0,
  });

  /// $ risk = balance * riskPct / 100.
  double get riskUsd => balance * riskPct / 100;

  /// SL distance in $/oz, always positive when valid.
  double get slDistUsd {
    final d = (entry - sl).abs();
    return d;
  }

  /// rawLot = riskUsd / (slDistUsd * 100).
  double get rawLot {
    final dist = slDistUsd;
    if (dist <= 0) return 0;
    return riskUsd / (dist * 100);
  }

  /// Floor to 0.01 increments.
  double get safeLot => floorLot(rawLot);

  /// 0.01 lot minimum warning.
  bool get belowMinLot => rawLot > 0 && rawLot < 0.01;

  /// Required margin at the chosen leverage.
  double get requiredMargin {
    if (leverage <= 0) return 0;
    return safeLot * 100 * entry / leverage;
  }

  bool get marginExceedsBalance => requiredMargin > balance;

  double? get rrTp1 {
    final t = tp1;
    if (t == null) return null;
    final dist = slDistUsd;
    if (dist <= 0) return null;
    final gain = (t - entry).abs();
    return gain / dist;
  }

  double get estProfitTp1 {
    final t = tp1;
    if (t == null) return 0;
    final gain = (t - entry).abs();
    return gain * 100 * safeLot;
  }

  /// The plan's lot calculation, recomputed locally if missing.
  LotCalc lotCalc() {
    return LotCalc(
      balance: balance,
      riskPct: riskPct,
      riskUsd: roundToDoublePrecision(riskUsd, 2),
      slDistUsd: roundToDoublePrecision(slDistUsd, 2),
      rawLot: roundToDoublePrecision(rawLot, 4),
      suggestedLot: safeLot,
      note: belowMinLot
          ? 'Risiko terlalu kecil untuk 0.01 lot; jangan paksa entry jika melewati batas risiko.'
          : marginExceedsBalance
              ? 'Margin dibutuhkan melebihi balance saat leverage $leverage.'
              : null,
    );
  }
}
