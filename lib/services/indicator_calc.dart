import 'dart:math' as math;

import '../models/candle.dart';

/// Local EMA/RSI/ATR computation over a candle list.
class IndicatorCalc {
  static const int ema20Period = 20;
  static const int ema50Period = 50;

  /// Returns a list of the same length as [candles]; values before the
  /// warmup period are null. Seed is SMA of the first `period` closes.
  static List<double?> ema(List<Candle> candles, int period) {
    final n = candles.length;
    final out = List<double?>.filled(n, null, growable: false);
    if (n < period) return out;

    double seed = 0;
    for (var i = 0; i < period; i++) {
      seed += candles[i].close;
    }
    seed /= period;
    out[period - 1] = seed;
    final k = 2.0 / (period + 1);
    for (var i = period; i < n; i++) {
      final prev = out[i - 1]!;
      out[i] = candles[i].close * k + prev * (1 - k);
    }
    return out;
  }

  /// Convenience wrapper: EMA-20 series.
  static List<double?> ema20(List<Candle> candles) => ema(candles, 20);

  /// Convenience wrapper: EMA-50 series.
  static List<double?> ema50(List<Candle> candles) => ema(candles, 50);

  /// RSI(14), Wilder smoothing. Same-length list; warmup values are null.
  static List<double?> rsi14(List<Candle> candles) {
    final n = candles.length;
    final out = List<double?>.filled(n, null, growable: false);
    if (n < 15) return out;

    double avgGain = 0, avgLoss = 0;
    for (var i = 1; i < 14; i++) {
      final ch = candles[i].close - candles[i - 1].close;
      avgGain += math.max(ch, 0);
      avgLoss += math.max(-ch, 0);
    }
    avgGain /= 13;
    avgLoss /= 13;

    double compute(double g, double l) {
      if (l == 0) return 100;
      final rs = g / l;
      return 100 - 100 / (1 + rs);
    }

    out[14] = compute(avgGain, avgLoss);
    for (var i = 14; i < n; i++) {
      final ch = candles[i].close - candles[i - 1].close;
      avgGain = (avgGain * 13 + math.max(ch, 0)) / 14;
      avgLoss = (avgLoss * 13 + math.max(-ch, 0)) / 14;
      out[i] = compute(avgGain, avgLoss);
    }
    return out;
  }

  /// ATR(14), Wilder.
  static List<double?> atr14(List<Candle> candles) {
    final n = candles.length;
    final out = List<double?>.filled(n, null, growable: false);
    if (n < 15) return out;

    double trSum = 0;
    for (var i = 1; i < 14; i++) {
      trSum += _trueRange(candles, i);
    }
    double atr = trSum / 13;
    out[14] = atr;
    for (var i = 15; i < n; i++) {
      atr = (atr * 13 + _trueRange(candles, i)) / 14;
      out[i] = atr;
    }
    return out;
  }

  static double _trueRange(List<Candle> c, int i) {
    final h = c[i].high;
    final l = c[i].low;
    final pc = c[i - 1].close;
    return math.max(h - l, math.max((h - pc).abs(), (l - pc).abs()));
  }

  /// Linear regression slope over the last [window] closes, per bar.
  static List<double?> slopeSeries(List<Candle> candles, int window) {
    final n = candles.length;
    final out = List<double?>.filled(n, null, growable: false);
    if (n < window + 1) return out;
    for (var i = window; i < n; i++) {
      var sx = 0.0,
          sy = 0.0,
          sxx = 0.0,
          sxy = 0.0;
      for (var j = 0; j < window; j++) {
        final x = j.toDouble();
        final y = candles[i - window + j].close;
        sx += x;
        sy += y;
        sxx += x * x;
        sxy += x * y;
      }
      final denom = window * sxx - sx * sx;
      if (denom == 0) continue;
      out[i] = (window * sxy - sx * sy) / denom;
    }
    return out;
  }
}
