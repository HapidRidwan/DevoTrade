import 'dart:math' as math;

import '../core/formatters.dart';
import 'candle.dart';

/// Deterministic SMC + Volume Profile + Liquidity + Quant AI overlay bundle.
/// Mirrors backend `GET /drawings?tf=<tf>&limit=160` and falls back to local
/// candle calculation whenever the backend is unreachable or returns empty.
class ChartOverlayBundle {
  final String symbol;
  final String tf;
  final int generatedAt;
  final String trend; // bull | bear | neutral
  final double atr14;
  final double livePrice;
  final double spread;
  final VolumeProfileData volumeProfile;
  final List<SmcZone> zones;
  final List<MarketStructureItem> structures;
  final List<LiquidityItem> liquidity;
  final List<QuantAnnotationItem> annotations;
  final List<ProjectionPoint> projection;
  final OverlayMeta meta;
  final bool isLocalFallback;

  const ChartOverlayBundle({
    this.symbol = 'XAUUSD',
    this.tf = '5m',
    this.generatedAt = 0,
    this.trend = 'neutral',
    this.atr14 = 0,
    this.livePrice = 0,
    this.spread = 0,
    required this.volumeProfile,
    required this.zones,
    required this.structures,
    required this.liquidity,
    required this.annotations,
    required this.projection,
    required this.meta,
    this.isLocalFallback = false,
  });

  bool get isEmpty =>
      volumeProfile.bins.isEmpty &&
      zones.isEmpty &&
      structures.isEmpty &&
      liquidity.isEmpty &&
      projection.isEmpty;

  ChartOverlayBundle copyWith({
    List<QuantAnnotationItem>? annotations,
    List<ProjectionPoint>? projection,
    bool? isLocalFallback,
  }) {
    return ChartOverlayBundle(
      symbol: symbol,
      tf: tf,
      generatedAt: generatedAt,
      trend: trend,
      atr14: atr14,
      livePrice: livePrice,
      spread: spread,
      volumeProfile: volumeProfile,
      zones: zones,
      structures: structures,
      liquidity: liquidity,
      annotations: annotations ?? this.annotations,
      projection: projection ?? this.projection,
      meta: meta,
      isLocalFallback: isLocalFallback ?? this.isLocalFallback,
    );
  }

  /// Prepends a new Quant callout annotation (e.g. from "Tanya Quant").
  ChartOverlayBundle withAnnotation(QuantAnnotationItem item) {
    final rest = annotations
        .where((a) => a.text != item.text || a.price != item.price)
        .toList(growable: false);
    return copyWith(annotations: [item, ...rest].take(3).toList(growable: false));
  }

  static ChartOverlayBundle empty({String tf = '5m'}) => ChartOverlayBundle(
        tf: tf,
        volumeProfile: VolumeProfileData.empty(),
        zones: const [],
        structures: const [],
        liquidity: const [],
        annotations: const [],
        projection: const [],
        meta: const OverlayMeta(),
      );

  static int _toInt(dynamic v, [int fallback = 0]) {
    if (v is int) return v;
    final d = toDoubleOrNull(v);
    return d == null ? fallback : d.round();
  }

  factory ChartOverlayBundle.fromJson(Map<String, dynamic> j) {
    final vpRaw = j['volume_profile'];
    final vp = vpRaw is Map
        ? VolumeProfileData.fromJson(Map<String, dynamic>.from(vpRaw))
        : VolumeProfileData.empty();

    final zonesRaw = j['zones'];
    final zones = zonesRaw is List
        ? zonesRaw
            .whereType()
            .map((e) => SmcZone.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <SmcZone>[];

    final structRaw = j['structures'];
    final structures = structRaw is List
        ? structRaw
            .whereType()
            .map((e) => MarketStructureItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <MarketStructureItem>[];

    final liqRaw = j['liquidity'];
    final liquidity = liqRaw is List
        ? liqRaw
            .whereType()
            .map((e) => LiquidityItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <LiquidityItem>[];

    final annRaw = j['annotations'];
    final annotations = annRaw is List
        ? annRaw
            .whereType()
            .map((e) => QuantAnnotationItem.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <QuantAnnotationItem>[];

    final projRaw = j['projection'];
    final projection = projRaw is List
        ? projRaw
            .whereType()
            .map((e) => ProjectionPoint.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <ProjectionPoint>[];

    final metaRaw = j['meta'];
    final meta = metaRaw is Map
        ? OverlayMeta.fromJson(Map<String, dynamic>.from(metaRaw))
        : const OverlayMeta();

    return ChartOverlayBundle(
      symbol: (j['symbol'] ?? 'XAUUSD').toString(),
      tf: (j['tf'] ?? '5m').toString(),
      generatedAt: _toInt(j['generated_at']),
      trend: (j['trend'] ?? 'neutral').toString().toLowerCase(),
      atr14: toDoubleOrNull(j['atr14']) ?? 0,
      livePrice: toDoubleOrNull(j['live_price']) ?? 0,
      spread: toDoubleOrNull(j['spread']) ?? 0,
      volumeProfile: vp,
      zones: zones,
      structures: structures,
      liquidity: liquidity,
      annotations: annotations,
      projection: projection,
      meta: meta,
      isLocalFallback: false,
    );
  }

  /// Deterministic local fallback computed strictly from the visible candles.
  factory ChartOverlayBundle.fromCandles(
    List<Candle> candles, {
    String tf = '5m',
    double? livePrice,
    double spread = 0.20,
  }) {
    if (candles.isEmpty) return empty(tf: tf);

    final window = candles.length > 160
        ? candles.sublist(candles.length - 160)
        : candles;
    final n = window.length;
    final px = (livePrice != null && livePrice > 0)
        ? livePrice
        : window.last.close;
    final atr = _calcAtr(window, 14);
    final effAtr = math.max(atr, 0.5);

    // 1. Volume Profile + POC / VAH / VAL
    double pMin = double.infinity;
    double pMax = double.negativeInfinity;
    double sumVol = 0;
    for (final c in window) {
      if (c.low < pMin) pMin = c.low;
      if (c.high > pMax) pMax = c.high;
      sumVol += c.volume;
    }
    if (!pMin.isFinite || !pMax.isFinite || pMax <= pMin) {
      pMin = px - 1.0;
      pMax = px + 1.0;
    }
    const nBins = 24;
    final step = (pMax - pMin) / nBins;
    final hasRealVol = sumVol > 0;
    final buyBins = List<double>.filled(nBins, 0);
    final sellBins = List<double>.filled(nBins, 0);

    for (final c in window) {
      final rng = c.high - c.low;
      final vol = (hasRealVol && c.volume > 0) ? c.volume : math.max(rng, 0.05);
      final rawBuy = rng > 1e-9
          ? (c.close - c.low) / rng
          : (c.close >= c.open ? 0.65 : 0.35);
      final buyRatio = rawBuy.clamp(0.05, 0.95);
      final loIdx = ((c.low - pMin) / step).floor().clamp(0, nBins - 1);
      final hiIdx = ((c.high - pMin) / step).floor().clamp(0, nBins - 1);
      final span = hiIdx - loIdx + 1;
      final share = vol / span;
      for (var i = loIdx; i <= hiIdx; i++) {
        buyBins[i] += share * buyRatio;
        sellBins[i] += share * (1.0 - buyRatio);
      }
    }

    final totals = List<double>.generate(nBins, (i) => buyBins[i] + sellBins[i]);
    var pocIdx = 0;
    for (var i = 1; i < nBins; i++) {
      if (totals[i] > totals[pocIdx]) pocIdx = i;
    }
    final targetVol = totals.fold<double>(0, (a, b) => a + b) * 0.70;
    var acc = totals[pocIdx];
    var left = pocIdx;
    var right = pocIdx;
    while (acc < targetVol && (left > 0 || right < nBins - 1)) {
      final lv = left > 0 ? totals[left - 1] : -1.0;
      final rv = right < nBins - 1 ? totals[right + 1] : -1.0;
      if (rv >= lv && right < nBins - 1) {
        right++;
        acc += totals[right];
      } else if (left > 0) {
        left--;
        acc += totals[left];
      } else {
        break;
      }
    }

    final bins = List<VolumeProfileBin>.generate(
      nBins,
      (i) => VolumeProfileBin(
        price: pMin + (i + 0.5) * step,
        buyVol: buyBins[i],
        sellVol: sellBins[i],
        totalVol: totals[i],
      ),
      growable: false,
    );
    final poc = pMin + (pocIdx + 0.5) * step;
    final vah = pMin + (right + 1.0) * step;
    final val = pMin + left * step;

    // 2. Swings, BOS / CHoCH, Liquidity
    final lr = n < 50 ? 2 : 3;
    final swingHighs = <({int idx, int ts, double price, String tag})>[];
    final swingLows = <({int idx, int ts, double price, String tag})>[];
    double? lastSh;
    double? lastSl;

    for (var i = lr; i < n - lr; i++) {
      final c = window[i];
      var isSh = true;
      var isSl = true;
      for (var k = 1; k <= lr; k++) {
        if (!(c.high > window[i - k].high && c.high >= window[i + k].high)) {
          isSh = false;
        }
        if (!(c.low < window[i - k].low && c.low <= window[i + k].low)) {
          isSl = false;
        }
      }
      if (isSh) {
        final tag = (lastSh == null || c.high > lastSh) ? 'HH' : 'LH';
        swingHighs.add((idx: i, ts: c.time, price: c.high, tag: tag));
        lastSh = c.high;
      } else if (isSl) {
        final tag = (lastSl == null || c.low > lastSl) ? 'HL' : 'LL';
        swingLows.add((idx: i, ts: c.time, price: c.low, tag: tag));
        lastSl = c.low;
      }
    }

    var trend = 'neutral';
    final structures = <MarketStructureItem>[];
    final endTs = window.last.time;
    if (swingHighs.length >= 2) {
      final prevSh = swingHighs[swingHighs.length - 2];
      final curSh = swingHighs.last;
      if (px > curSh.price) {
        trend = 'bull';
        structures.add(MarketStructureItem(
          type: 'BOS',
          direction: 'bull',
          price: curSh.price,
          startTs: curSh.ts,
          endTs: endTs,
          label: 'BOS',
        ));
      } else {
        structures.add(MarketStructureItem(
          type: curSh.tag,
          direction: 'bear',
          price: curSh.price,
          startTs: curSh.ts,
          endTs: curSh.ts,
          label: curSh.tag,
        ));
      }
      structures.add(MarketStructureItem(
        type: prevSh.tag,
        direction: 'bear',
        price: prevSh.price,
        startTs: prevSh.ts,
        endTs: prevSh.ts,
        label: prevSh.tag,
      ));
    }
    if (swingLows.length >= 2) {
      final curSl = swingLows.last;
      if (px < curSl.price) {
        trend = 'bear';
        structures.add(MarketStructureItem(
          type: 'BOS',
          direction: 'bear',
          price: curSl.price,
          startTs: curSl.ts,
          endTs: endTs,
          label: 'BOS',
        ));
      } else {
        structures.add(MarketStructureItem(
          type: curSl.tag,
          direction: 'bull',
          price: curSl.price,
          startTs: curSl.ts,
          endTs: curSl.ts,
          label: curSl.tag,
        ));
      }
    }
    if (trend == 'neutral') {
      trend = px >= poc ? 'bull' : 'bear';
    }

    // 3. Demand / Supply OB & FVG
    final demands = <SmcZone>[];
    final supplies = <SmcZone>[];
    final fvgs = <SmcZone>[];
    for (var i = 2; i < n - 1; i++) {
      final b = window[i];
      final prev = window[i - 1];
      final b2 = window[i - 2];
      final body = (b.close - b.open).abs();
      if (b.close > b.open && body >= effAtr * 0.9 && prev.close < prev.open) {
        demands.add(SmcZone(
          id: 'DEM_${prev.time}',
          type: 'DEMAND',
          direction: 'bull',
          low: prev.low,
          high: prev.high,
          startTs: prev.time,
          endTs: endTs,
          touches: 0,
          mitigated: false,
          label: 'Demand',
        ));
      } else if (b.close < b.open && body >= effAtr * 0.9 && prev.close > prev.open) {
        supplies.add(SmcZone(
          id: 'SUP_${prev.time}',
          type: 'SUPPLY',
          direction: 'bear',
          low: prev.low,
          high: prev.high,
          startTs: prev.time,
          endTs: endTs,
          touches: 0,
          mitigated: false,
          label: 'Supply',
        ));
      }
      if (b.low - b2.high >= effAtr * 0.2) {
        fvgs.add(SmcZone(
          id: 'FVGB_${prev.time}',
          type: 'FVG',
          direction: 'bull',
          low: b2.high,
          high: b.low,
          startTs: prev.time,
          endTs: endTs,
          touches: 0,
          mitigated: false,
          label: 'FVG+',
        ));
      } else if (b2.low - b.high >= effAtr * 0.2) {
        fvgs.add(SmcZone(
          id: 'FVGS_${prev.time}',
          type: 'FVG',
          direction: 'bear',
          low: b.high,
          high: b2.low,
          startTs: prev.time,
          endTs: endTs,
          touches: 0,
          mitigated: false,
          label: 'FVG-',
        ));
      }
    }
    demands.sort((a, b) => (px - a.high).abs().compareTo((px - b.high).abs()));
    supplies.sort((a, b) => (a.low - px).abs().compareTo((b.low - px).abs()));
    fvgs.sort((a, b) =>
        (px - (a.low + a.high) * 0.5).abs().compareTo((px - (b.low + b.high) * 0.5).abs()));
    final zones = <SmcZone>[
      ...demands.take(2),
      ...supplies.take(2),
      ...fvgs.take(2),
    ];

    // 4. Liquidity levels
    final liquidity = <LiquidityItem>[];
    final highAbove = swingHighs.where((s) => s.price > px).map((s) => s.price).toList()
      ..sort();
    final lowBelow = swingLows.where((s) => s.price < px).map((s) => s.price).toList()
      ..sort((a, b) => b.compareTo(a));
    final bslPx = highAbove.isNotEmpty ? highAbove.first : pMax;
    final sslPx = lowBelow.isNotEmpty ? lowBelow.first : pMin;
    liquidity.add(LiquidityItem(
      type: 'BSL',
      price: bslPx,
      touches: highAbove.length.clamp(1, 3),
      label: 'Buy-side liquidity ${bslPx.toStringAsFixed(2)}',
    ));
    liquidity.add(LiquidityItem(
      type: 'SSL',
      price: sslPx,
      touches: lowBelow.length.clamp(1, 3),
      label: 'Sell-side liquidity ${sslPx.toStringAsFixed(2)}',
    ));

    // 5. Projection
    final projection = trend == 'bull'
        ? <ProjectionPoint>[
            ProjectionPoint(barOffset: 0, price: px, label: 'Now'),
            ProjectionPoint(
              barOffset: 4,
              price: demands.isNotEmpty ? demands.first.high : math.max(poc, px - effAtr * 0.7),
              label: 'Retest',
            ),
            ProjectionPoint(barOffset: 10, price: bslPx, label: 'Target BSL'),
          ]
        : <ProjectionPoint>[
            ProjectionPoint(barOffset: 0, price: px, label: 'Now'),
            ProjectionPoint(
              barOffset: 4,
              price: supplies.isNotEmpty ? supplies.first.low : math.min(poc, px + effAtr * 0.7),
              label: 'Retest',
            ),
            ProjectionPoint(barOffset: 10, price: sslPx, label: 'Target SSL'),
          ];

    final spreadBuf = math.max(0.60, spread * 2.5);
    return ChartOverlayBundle(
      symbol: 'XAUUSD',
      tf: tf,
      generatedAt: endTs,
      trend: trend,
      atr14: atr,
      livePrice: px,
      spread: spread,
      volumeProfile: VolumeProfileData(
        bins: bins,
        poc: poc,
        vah: vah,
        val: val,
        startTs: window.first.time,
        endTs: endTs,
        volumeMode: hasRealVol ? 'real' : 'tick_proxy',
      ),
      zones: zones,
      structures: structures,
      liquidity: liquidity,
      annotations: [
        QuantAnnotationItem(
          price: px,
          ts: endTs,
          title: 'Quant (Lokal)',
          text:
              'Struktur $tf ${trend.toUpperCase()}, harga ${px >= poc ? 'di atas' : 'di bawah'} POC ${poc.toStringAsFixed(2)}. ATR ${atr.toStringAsFixed(2)}.',
        ),
      ],
      projection: projection,
      meta: OverlayMeta(
        barCount: n,
        minSlScalp: math.max(3.5, spreadBuf + atr * 0.65),
        minSlIntraday: math.max(6.5, spreadBuf + atr * 0.91),
      ),
      isLocalFallback: true,
    );
  }

  static double _calcAtr(List<Candle> bars, int period) {
    if (bars.length < 2) return 0;
    final trs = <double>[];
    for (var i = 1; i < bars.length; i++) {
      final b = bars[i];
      final p = bars[i - 1];
      final tr = math.max(
        b.high - b.low,
        math.max((b.high - p.close).abs(), (b.low - p.close).abs()),
      );
      trs.add(tr);
    }
    if (trs.length < period) {
      return trs.fold<double>(0, (a, b) => a + b) / trs.length;
    }
    var atr = trs.take(period).fold<double>(0, (a, b) => a + b) / period;
    for (var i = period; i < trs.length; i++) {
      atr = (atr * (period - 1) + trs[i]) / period;
    }
    return atr;
  }
}

class VolumeProfileData {
  final List<VolumeProfileBin> bins;
  final double poc;
  final double vah;
  final double val;
  final int startTs;
  final int endTs;
  final String volumeMode;

  const VolumeProfileData({
    required this.bins,
    required this.poc,
    required this.vah,
    required this.val,
    required this.startTs,
    required this.endTs,
    required this.volumeMode,
  });

  factory VolumeProfileData.empty() => const VolumeProfileData(
        bins: [],
        poc: 0,
        vah: 0,
        val: 0,
        startTs: 0,
        endTs: 0,
        volumeMode: 'none',
      );

  factory VolumeProfileData.fromJson(Map<String, dynamic> j) {
    final raw = j['bins'];
    final bins = raw is List
        ? raw
            .whereType()
            .map((e) => VolumeProfileBin.fromJson(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <VolumeProfileBin>[];
    return VolumeProfileData(
      bins: bins,
      poc: toDoubleOrNull(j['poc']) ?? 0,
      vah: toDoubleOrNull(j['vah']) ?? 0,
      val: toDoubleOrNull(j['val']) ?? 0,
      startTs: ChartOverlayBundle._toInt(j['start_ts']),
      endTs: ChartOverlayBundle._toInt(j['end_ts']),
      volumeMode: (j['volume_mode'] ?? 'none').toString(),
    );
  }
}

class VolumeProfileBin {
  final double price;
  final double buyVol;
  final double sellVol;
  final double totalVol;

  const VolumeProfileBin({
    required this.price,
    required this.buyVol,
    required this.sellVol,
    required this.totalVol,
  });

  factory VolumeProfileBin.fromJson(Map<String, dynamic> j) {
    final buy = toDoubleOrNull(j['buy_vol']) ?? 0;
    final sell = toDoubleOrNull(j['sell_vol']) ?? 0;
    return VolumeProfileBin(
      price: toDoubleOrNull(j['price']) ?? 0,
      buyVol: buy,
      sellVol: sell,
      totalVol: toDoubleOrNull(j['total_vol']) ?? (buy + sell),
    );
  }
}

class SmcZone {
  final String id;
  final String type; // DEMAND | SUPPLY | FVG
  final String? direction; // bull | bear
  final double low;
  final double high;
  final int startTs;
  final int endTs;
  final int touches;
  final bool mitigated;
  final String label;

  const SmcZone({
    required this.id,
    required this.type,
    this.direction,
    required this.low,
    required this.high,
    required this.startTs,
    required this.endTs,
    required this.touches,
    required this.mitigated,
    required this.label,
  });

  factory SmcZone.fromJson(Map<String, dynamic> j) => SmcZone(
        id: (j['id'] ?? '').toString(),
        type: (j['type'] ?? '').toString().toUpperCase(),
        direction: j['direction']?.toString().toLowerCase(),
        low: toDoubleOrNull(j['low']) ?? 0,
        high: toDoubleOrNull(j['high']) ?? 0,
        startTs: ChartOverlayBundle._toInt(j['start_ts']),
        endTs: ChartOverlayBundle._toInt(j['end_ts']),
        touches: ChartOverlayBundle._toInt(j['touches']),
        mitigated: j['mitigated'] == true,
        label: (j['label'] ?? j['type'] ?? '').toString(),
      );
}

class MarketStructureItem {
  final String type; // BOS | CHoCH | HH | HL | LH | LL | SUPPORT | RESISTANCE
  final String direction; // bull | bear
  final double price;
  final int startTs;
  final int endTs;
  final String label;

  const MarketStructureItem({
    required this.type,
    required this.direction,
    required this.price,
    required this.startTs,
    required this.endTs,
    required this.label,
  });

  bool get isBull => direction == 'bull';

  factory MarketStructureItem.fromJson(Map<String, dynamic> j) =>
      MarketStructureItem(
        type: (j['type'] ?? '').toString(),
        direction: (j['direction'] ?? 'bull').toString().toLowerCase(),
        price: toDoubleOrNull(j['price']) ?? 0,
        startTs: ChartOverlayBundle._toInt(j['start_ts']),
        endTs: ChartOverlayBundle._toInt(j['end_ts']),
        label: (j['label'] ?? j['type'] ?? '').toString(),
      );
}

class LiquidityItem {
  final String type; // BSL | SSL
  final double price;
  final int touches;
  final String label;

  const LiquidityItem({
    required this.type,
    required this.price,
    required this.touches,
    required this.label,
  });

  bool get isBuySide => type == 'BSL';

  factory LiquidityItem.fromJson(Map<String, dynamic> j) => LiquidityItem(
        type: (j['type'] ?? 'BSL').toString().toUpperCase(),
        price: toDoubleOrNull(j['price']) ?? 0,
        touches: ChartOverlayBundle._toInt(j['touches'], 1),
        label: (j['label'] ?? j['type'] ?? '').toString(),
      );
}

class QuantAnnotationItem {
  final double price;
  final int ts;
  final String title;
  final String text;

  const QuantAnnotationItem({
    required this.price,
    required this.ts,
    required this.title,
    required this.text,
  });

  /// Convenience alias for callers expecting `reasoning`.
  String get reasoning => text;

  factory QuantAnnotationItem.fromJson(Map<String, dynamic> j) =>
      QuantAnnotationItem(
        price: toDoubleOrNull(j['price'] ?? j['targetPrice']) ?? 0,
        ts: ChartOverlayBundle._toInt(j['ts']),
        title: (j['title'] ?? 'Quant').toString(),
        text: (j['text'] ?? j['reasoning'] ?? '').toString(),
      );
}

class ProjectionPoint {
  final int barOffset;
  final double price;
  final String label;

  const ProjectionPoint({
    required this.barOffset,
    required this.price,
    required this.label,
  });

  factory ProjectionPoint.fromJson(Map<String, dynamic> j) => ProjectionPoint(
        barOffset: ChartOverlayBundle._toInt(j['bar_offset'] ?? j['x']),
        price: toDoubleOrNull(j['price'] ?? j['y']) ?? 0,
        label: (j['label'] ?? '').toString(),
      );
}

class OverlayMeta {
  final int barCount;
  final double minSlScalp;
  final double minSlIntraday;

  const OverlayMeta({
    this.barCount = 0,
    this.minSlScalp = 3.5,
    this.minSlIntraday = 6.5,
  });

  factory OverlayMeta.fromJson(Map<String, dynamic> j) => OverlayMeta(
        barCount: ChartOverlayBundle._toInt(j['bar_count']),
        minSlScalp: toDoubleOrNull(j['min_sl_scalp']) ?? 3.5,
        minSlIntraday: toDoubleOrNull(j['min_sl_intraday']) ?? 6.5,
      );
}

/// Response of `POST /ask-quant`.
class QuantAskResponse {
  final String symbol;
  final String tf;
  final String question;
  final String answer;
  final String bias; // BUY | SELL | WAIT
  final String provider;
  final QuantAnnotationItem? annotation;
  final ChartOverlayBundle? drawings;

  const QuantAskResponse({
    required this.symbol,
    required this.tf,
    required this.question,
    required this.answer,
    required this.bias,
    required this.provider,
    this.annotation,
    this.drawings,
  });

  factory QuantAskResponse.fromJson(Map<String, dynamic> j) {
    final annRaw = j['annotation'];
    final drawRaw = j['drawings'];
    final b = (j['bias'] ?? 'WAIT').toString().toUpperCase();
    return QuantAskResponse(
      symbol: (j['symbol'] ?? 'XAUUSD').toString(),
      tf: (j['tf'] ?? '5m').toString(),
      question: (j['question'] ?? '').toString(),
      answer: (j['answer'] ?? '').toString(),
      bias: (b == 'BUY' || b == 'SELL') ? b : 'WAIT',
      provider: (j['provider'] ?? 'local-smc').toString(),
      annotation: annRaw is Map
          ? QuantAnnotationItem.fromJson(Map<String, dynamic>.from(annRaw))
          : null,
      drawings: drawRaw is Map
          ? ChartOverlayBundle.fromJson(Map<String, dynamic>.from(drawRaw))
          : null,
    );
  }
}