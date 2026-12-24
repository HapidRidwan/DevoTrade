import '../core/formatters.dart';

/// Parsed `GET /status` (engine feed).
class FeedStatus {
  final String? activeSource;
  final double? lastTickAgeSec;
  final Map<String, double> sourcesAgeSec;
  final int candles1mCount;
  final Map<String, int> candlesCounts;
  final int tickCount;
  final int apiOkCount;
  final int apiErrCount;
  final double? lastPushMs;
  final LatestTick? latest;

  const FeedStatus({
    required this.activeSource,
    required this.lastTickAgeSec,
    required this.sourcesAgeSec,
    required this.candles1mCount,
    required this.candlesCounts,
    required this.tickCount,
    required this.apiOkCount,
    required this.apiErrCount,
    required this.lastPushMs,
    required this.latest,
  });

  /// Parse. Returns null when the payload is unusable.
  static FeedStatus? tryParse(Map<String, dynamic> j) {
    final latestRaw = j['latest'];
    LatestTick? latest;
    if (latestRaw is Map) {
      latest = LatestTick.tryParse(Map<String, dynamic>.from(latestRaw));
    }
    final src = <String, double>{};
    final rawSrc = j['sources_age_sec'];
    if (rawSrc is Map) {
      rawSrc.forEach((k, v) => src[k.toString()] = toDoubleOrNull(v) ?? 0);
    }
    final cc = <String, int>{};
    final rawCc = j['candles_counts'];
    if (rawCc is Map) {
      rawCc.forEach((k, v) => cc[k.toString()] = toDoubleOrNull(v)?.round() ?? 0);
    }
    return FeedStatus(
      activeSource: j['active_source'] as String?,
      lastTickAgeSec: toDoubleOrNull(j['last_tick_age_sec']),
      sourcesAgeSec: src,
      candles1mCount: toDoubleOrNull(j['candles_1m_count'])?.round() ?? 0,
      candlesCounts: cc,
      tickCount: toDoubleOrNull(j['tick_count'])?.round() ?? 0,
      apiOkCount: toDoubleOrNull(j['api_ok_count'])?.round() ?? 0,
      apiErrCount: toDoubleOrNull(j['api_err_count'])?.round() ?? 0,
      lastPushMs: toDoubleOrNull(j['last_push_ms']),
      latest: latest,
    );
  }

  /// LIVE / STALE / OFFLINE.
  String connState(double liveSec, double staleSec) {
    final age = lastTickAgeSec;
    if (age == null) return 'OFFLINE';
    if (age <= liveSec) return 'LIVE';
    if (age <= staleSec) return 'STALE';
    return 'OFFLINE';
  }

  /// Seconds until next candle close for a timeframe (unix-based).
  int secondsToClose(int tfSec, {int? nowUnix}) {
    final now = nowUnix ?? DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    return tfSec - (now % tfSec);
  }
}

class LatestTick {
  final String? symbol;
  final double? bid;
  final double? ask;
  final double? last;
  final double? price;
  final double? spread;
  final int digits;
  final double point;
  final int time; // unix seconds
  final String? source;
  final double? receivedAt;

  const LatestTick({
    required this.symbol,
    required this.bid,
    required this.ask,
    required this.last,
    required this.price,
    required this.spread,
    required this.digits,
    required this.point,
    required this.time,
    required this.source,
    required this.receivedAt,
  });

  static LatestTick? tryParse(Map<String, dynamic> j) {
    if (j.isEmpty) return null;
    return LatestTick(
      symbol: j['symbol'] as String?,
      bid: toDoubleOrNull(j['bid']),
      ask: toDoubleOrNull(j['ask']),
      last: toDoubleOrNull(j['last']),
      price: toDoubleOrNull(j['price']),
      spread: toDoubleOrNull(j['spread']),
      digits: toDoubleOrNull(j['digits'])?.round() ?? 2,
      point: toDoubleOrNull(j['point']) ?? 0.01,
      time: unixSeconds(toNumOrNull(j['time'])),
      source: j['source'] as String?,
      receivedAt: toDoubleOrNull(j['received_at']),
    );
  }
}
