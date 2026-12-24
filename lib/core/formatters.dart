import 'dart:math' as math;

/// Defensive numeric parsing: accepts int, double, numeric String, or null.
num? toNumOrNull(dynamic v) {
  if (v is num) return v.isFinite ? v : null;
  if (v is String) {
    final s = v.trim();
    if (s.isEmpty) return null;
    final n = num.tryParse(s); return (n != null && n.isFinite) ? n : null;
  }
  return null;
}

double? toDoubleOrNull(dynamic v) => toNumOrNull(v)?.toDouble();

/// Formats price with fixed 2 decimals (XAUUSD digits=2).
String price2(double? v) {
  if (v == null || v.isNaN) return '—';
  return v.toStringAsFixed(2);
}

String signedNum(double? v, {int digits = 2}) {
  if (v == null || v.isNaN) return '—';
  final rounded = roundToDoublePrecision(v, digits);
  final s = rounded.abs().toStringAsFixed(digits);
  if (rounded == 0) return s;
  return (rounded < 0 ? '-' : '+') + s;
}

String signedPct(double? v) =>
    v == null ? '—' : '${v >= 0 ? '+' : ''}${(v * 100).toStringAsFixed(0)}%';

String rrText(double? r) => r == null ? '—' : '${r.toStringAsFixed(1)}R';

String ageSec(double? sec) {
  if (sec == null || sec.isNaN) return '—';
  if (sec < 1) return '${sec.toStringAsFixed(1)}s';
  return '${sec.round()}s';
}

String lotText(double? lot) {
  if (lot == null || lot.isNaN) return '—';
  return lot.toStringAsFixed(2);
}

/// Formats a USD amount, e.g. `$6.36` or `-$6.36`.
String usd2(double? v) {
  if (v == null || v.isNaN) return '—';
  final s = v.abs().toStringAsFixed(2);
  return v < 0 ? '-\$$s' : '\$$s';
}

/// Normalizes unix timestamps: accepts seconds or milliseconds.
int unixSeconds(num? raw) {
  if (raw == null || raw.isNaN) return 0;
  final v = raw.round();
  if (v > 100000000000) return v ~/ 1000;
  return v;
}

/// Unix seconds -> WIB (UTC+7), e.g. "12:34 WIB".
String unixToWib(int unixSec) {
  final dt =
      DateTime.fromMillisecondsSinceEpoch(unixSec * 1000, isUtc: true)
          .add(const Duration(hours: 7));
  return '${two(dt.hour)}:${two(dt.minute)}';
}

String unixToWibFull(int unixSec) {
  final dt =
      DateTime.fromMillisecondsSinceEpoch(unixSec * 1000, isUtc: true)
          .add(const Duration(hours: 7));
  return '${two(dt.day)}/${two(dt.month)} ${two(dt.hour)}:${two(dt.minute)} WIB';
}

/// ISO 8601 (from backend) -> WIB compact.
String isoToWib(String iso) {
  try {
    final dt = DateTime.parse(iso);
    return unixToWibFull(dt.millisecondsSinceEpoch ~/ 1000);
  } catch (_) {
    return iso;
  }
}

String two(int v) => v < 10 ? '0$v' : '$v';

/// "00:34" countdown from seconds.
String countdownText(int seconds) {
  final s = seconds.clamp(0, 3599);
  return '${two(s ~/ 60)}:${two(s % 60)}';
}

/// Candle-close countdown clock: `mm:ss` under 1h, `h:mm:ss` for 1h+.
String countdownClock(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  if (s >= 3600) {
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    return '$h:${two(m)}:${two(sec)}';
  }
  return countdownText(s);
}

String minCountdown(double minutes) {
  if (minutes <= 0) return 'now';
  final total = minutes.round();
  if (total < 60) return '${total}m';
  final h = total ~/ 60;
  final m = total % 60;
  return m == 0 ? '${h}h' : '${h}h${m}m';
}

/// Floor lot to 0.01 increments.
double floorLot(double raw) =>
    raw <= 0 ? 0 : ((raw * 100) + 1e-9).floor() / 100.0;

double roundToDoublePrecision(double v, int decimals) {
  final f = math.pow(10, decimals).toDouble();
  return (v * f).round() / f;
}
