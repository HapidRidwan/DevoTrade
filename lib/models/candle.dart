import '../core/formatters.dart';

/// One parsed candle. `time` is unix seconds.
class Candle {
  final int time;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  const Candle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    this.volume = 0,
  });

  factory Candle.fromJson(Map<String, dynamic> j) {
    return Candle(
      time: unixSeconds(toNumOrNull(j['time'])),
      open: toDoubleOrNull(j['open']) ?? 0,
      high: toDoubleOrNull(j['high']) ?? 0,
      low: toDoubleOrNull(j['low']) ?? 0,
      close: toDoubleOrNull(j['close']) ?? 0,
      volume: toDoubleOrNull(j['volume']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'time': time,
        'open': open,
        'high': high,
        'low': low,
        'close': close,
        'volume': volume,
      };

  Candle copyWith({double? open, double? high, double? low, double? close}) {
    return Candle(
      time: time,
      open: open ?? this.open,
      high: high ?? this.high,
      low: low ?? this.low,
      close: close ?? this.close,
      volume: volume,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Candle &&
      other.time == time &&
      other.open == open &&
      other.high == high &&
      other.low == low &&
      other.close == close;

  @override
  int get hashCode => Object.hash(time, open, high, low, close);
}
