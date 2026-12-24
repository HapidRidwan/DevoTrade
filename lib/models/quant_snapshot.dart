import '../core/formatters.dart';

class NewsItem {
  final String? title;
  final int? utc;
  final String? wib;
  final double? inMin;

  const NewsItem({this.title, this.utc, this.wib, this.inMin});

  factory NewsItem.fromJson(Map<String, dynamic> j) => NewsItem(
        title: j['title'] as String?,
        utc: j['utc'] == null ? null : unixSeconds(toDoubleOrNull(j['utc'])),
        wib: j['wib'] as String?,
        inMin: toDoubleOrNull(j['in_min']),
      );
}

class NewsInfo {
  /// CLEAR | WARN | BLOCK | UNKNOWN
  final String status;
  final String? note;
  final bool activeBlock;
  final List<NewsItem> upcoming;
  final bool sourceOk;

  const NewsInfo({
    required this.status,
    required this.note,
    required this.activeBlock,
    required this.upcoming,
    required this.sourceOk,
  });

  static NewsInfo parse(dynamic raw) {
    if (raw is! Map) {
      return const NewsInfo(
        status: 'UNKNOWN',
        note: null,
        activeBlock: false,
        upcoming: [],
        sourceOk: false,
      );
    }
    final j = Map<String, dynamic>.from(raw);
    final up = <NewsItem>[];
    final rawUp = j['upcoming_high_usd'];
    if (rawUp is List) {
      for (final e in rawUp) {
        if (e is Map) up.add(NewsItem.fromJson(Map<String, dynamic>.from(e)));
      }
    }
    return NewsInfo(
      status: ((j['status'] as String?) ?? 'UNKNOWN').trim().toUpperCase(),
      note: j['note'] as String?,
      activeBlock: (j['active_block'] as bool?) ?? false,
      upcoming: up,
      sourceOk: (j['source_ok'] as bool?) ?? false,
    );
  }
}

class PivotsDaily {
  final String? prevUtcDate;
  final double? pdh;
  final double? pdl;
  final double? pdc;
  final double? pivot;
  final double? r1;
  final double? s1;

  const PivotsDaily({
    required this.prevUtcDate,
    required this.pdh,
    required this.pdl,
    required this.pdc,
    required this.pivot,
    required this.r1,
    required this.s1,
  });

  /// `{}` is a legal value -> null.
  static PivotsDaily? parse(dynamic raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    if (j.isEmpty) return null;
    return PivotsDaily(
      prevUtcDate: j['prev_utc_date'] as String?,
      pdh: toDoubleOrNull(j['pdh']),
      pdl: toDoubleOrNull(j['pdl']),
      pdc: toDoubleOrNull(j['pdc']),
      pivot: toDoubleOrNull(j['pivot']),
      r1: toDoubleOrNull(j['r1']),
      s1: toDoubleOrNull(j['s1']),
    );
  }
}

class TFSwings {
  final String? structure;
  final List<double> resistances;
  final List<double> supports;
  final double? recentHigh20;
  final double? recentLow20;

  const TFSwings({
    required this.structure,
    required this.resistances,
    required this.supports,
    required this.recentHigh20,
    required this.recentLow20,
  });

  static TFSwings parse(dynamic raw) {
    final j = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    List<double> nums(dynamic v) {
      if (v is! List) return const [];
      return v
          .map(toDoubleOrNull)
          .whereType<double>()
          .toList(growable: false);
    }

    return TFSwings(
      structure: j['structure'] as String?,
      resistances: nums(j['resistances']),
      supports: nums(j['supports']),
      recentHigh20: toDoubleOrNull(j['recent_high_20']),
      recentLow20: toDoubleOrNull(j['recent_low_20']),
    );
  }
}

class TFInfo {
  final String tf;
  final bool ready;
  final int barsCount;
  final double? lastClose;
  final String? trend; // BULL / BEAR / RANGE
  final double? ema20;
  final double? ema20Slope3b;
  final double? ema50;
  final double? ema200;
  final double? rsi14;
  final double? atr14;
  final double? macd;
  final TFSwings swings;

  const TFInfo({
    required this.tf,
    required this.ready,
    required this.barsCount,
    required this.lastClose,
    required this.trend,
    required this.ema20,
    required this.ema20Slope3b,
    required this.ema50,
    required this.ema200,
    required this.rsi14,
    required this.atr14,
    required this.macd,
    required this.swings,
  });

  static TFInfo parse(String tf, dynamic raw) {
    if (raw is! Map) {
      return TFInfo(tf: tf, ready: false, barsCount: 0, lastClose: null, trend: null,
          ema20: null, ema20Slope3b: null, ema50: null, ema200: null, rsi14: null,
          atr14: null, macd: null, swings: const TFSwings(structure: null, resistances: [], supports: [], recentHigh20: null, recentLow20: null));
    }
    final j = Map<String, dynamic>.from(raw);
    return TFInfo(
      tf: tf,
      ready: (j['ready'] as bool?) ?? false,
      barsCount: toDoubleOrNull(j['bars_count'])?.round() ?? 0,
      lastClose: toDoubleOrNull(j['last_close']),
      trend: j['trend'] as String?,
      ema20: toDoubleOrNull(j['ema20']),
      ema20Slope3b: toDoubleOrNull(j['ema20_slope_3b']),
      ema50: toDoubleOrNull(j['ema50']),
      ema200: toDoubleOrNull(j['ema200']),
      rsi14: toDoubleOrNull(j['rsi14']),
      atr14: toDoubleOrNull(j['atr14']),
      macd: toDoubleOrNull(j['macd']),
      swings: TFSwings.parse(j['swings']),
    );
  }
}

class GateInfo {
  final String status; // PASS / WARN / BLOCK
  final String? detail;
  final String? bias;

  const GateInfo({required this.status, required this.detail, this.bias});

  static GateInfo parse(dynamic raw) {
    final j = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return GateInfo(
      status: ((j['status'] as String?) ?? 'UNKNOWN').trim().toUpperCase(),
      detail: j['detail'] as String?,
      bias: j['bias'] as String?,
    );
  }
}

class GateGroup {
  final Map<String, GateInfo> gates;
  final List<String> hardBlocks;
  final bool canTrade;

  const GateGroup({
    required this.gates,
    required this.hardBlocks,
    required this.canTrade,
  });

  static GateGroup parse(dynamic raw) {
    final j = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final gates = <String, GateInfo>{};
    final gmap = j['gates'];
    if (gmap is Map) {
      gmap.forEach((k, v) {
        gates[k.toString()] = GateInfo.parse(v);
      });
    }
    final blocks = <String>[];
    final hb = j['hard_blocks'];
    if (hb is List) {
      hb.whereType<String>().forEach(blocks.add);
    }
    return GateGroup(
      gates: gates,
      hardBlocks: blocks,
      canTrade: (j['can_trade'] as bool?) ?? false,
    );
  }
}

class SessionInfo {
  final String? name;
  final String? liquidity;
  final String? warn;
  final String? note;
  final String? utc;
  final String? wib;

  const SessionInfo({
    required this.name,
    required this.liquidity,
    required this.warn,
    required this.note,
    required this.utc,
    required this.wib,
  });

  static SessionInfo parse(dynamic raw) {
    final j = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return SessionInfo(
      name: j['name'] as String?,
      liquidity: j['liquidity'] as String?,
      warn: j['warn'] as String?,
      note: j['note'] as String?,
      utc: j['utc'] as String?,
      wib: j['wib'] as String?,
    );
  }
}

class SnapshotFeed {
  final String? activeSource;
  final double? lastTickAgeSec;
  final double? bid;
  final double? ask;
  final double? mid;
  final double? spread;
  final int? tickTime;
  final Map<String, int> candlesCounts;

  const SnapshotFeed({
    required this.activeSource,
    required this.lastTickAgeSec,
    required this.bid,
    required this.ask,
    required this.mid,
    required this.spread,
    required this.tickTime,
    required this.candlesCounts,
  });

  static SnapshotFeed parse(dynamic raw) {
    final j = (raw is Map) ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final cc = <String, int>{};
    final rawCc = j['candles_counts'];
    if (rawCc is Map) {
      rawCc.forEach((k, v) => cc[k.toString()] = toDoubleOrNull(v)?.round() ?? 0);
    }
    return SnapshotFeed(
      activeSource: j['active_source'] as String?,
      lastTickAgeSec: toDoubleOrNull(j['last_tick_age_sec']),
      bid: toDoubleOrNull(j['bid']),
      ask: toDoubleOrNull(j['ask']),
      mid: toDoubleOrNull(j['mid']),
      spread: toDoubleOrNull(j['spread']),
      tickTime: toDoubleOrNull(j['tick_time'])?.round(),
      candlesCounts: cc,
    );
  }
}

/// Parsed `GET /quant/snapshot`.
class QuantSnapshot {
  final SnapshotFeed feed;
  final SessionInfo session;
  final NewsInfo news;
  final PivotsDaily? pivotsDaily;
  final Map<String, TFInfo> timeframes;

  const QuantSnapshot({
    required this.feed,
    required this.session,
    required this.news,
    required this.pivotsDaily,
    required this.timeframes,
  });

  static QuantSnapshot parse(Map<String, dynamic> j) {
    final tfs = <String, TFInfo>{};
    final rawTf = j['timeframes'];
    if (rawTf is Map) {
      rawTf.forEach((k, v) {
        tfs[k.toString()] = TFInfo.parse(k.toString(), v);
      });
    }
    return QuantSnapshot(
      feed: SnapshotFeed.parse(j['feed']),
      session: SessionInfo.parse(j['session']),
      news: NewsInfo.parse(j['news']),
      pivotsDaily: PivotsDaily.parse(j['pivots_daily']),
      timeframes: tfs,
    );
  }

  String mtfBias() {
    final trends = timeframes
        .values
        .where((t) => t.ready && t.trend != null)
        .map((t) => t.trend!)
        .toList();
    if (trends.isEmpty) return 'RANGE';
    final bull = trends.where((t) => t.toUpperCase() == 'BULL').length;
    final bear = trends.where((t) => t.toUpperCase() == 'BEAR').length;
    if (bull > bear) return 'BULL';
    if (bear > bull) return 'BEAR';
    return 'RANGE';
  }
}
