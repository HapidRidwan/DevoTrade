import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../models/alert_signal.dart';
import '../models/candle.dart';
import '../models/chart_overlay.dart';
import '../models/feed_status.dart';
import '../models/quant_snapshot.dart';

/// Unified HTTP client with per-endpoint timeouts and typed errors.
class ApiClient {
  final http.Client _client;

  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  static Map<String, String> get _headers => {
        'Accept': 'application/json',
      };

  /// Joins a base URL with an endpoint path, guaranteeing exactly one
  /// separating slash so no `//` is produced when either side carries one.
  static String joinUrl(String baseUrl, String path) {
    var base = baseUrl.trim();
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    var suffix = path.trim();
    while (suffix.startsWith('/')) {
      suffix = suffix.substring(1);
    }
    if (suffix.isEmpty) return '$base/';
    return '$base/$suffix';
  }

  static String _join(String baseUrl, String path) => joinUrl(baseUrl, path);

  /// Lightweight HTTP GET probe used by Settings "Tes Koneksi Server".
  /// Never throws; returns status code, latency in ms, and error message.
  Future<({bool ok, int? statusCode, int latencyMs, String? error})>
      probeEndpoint(
    String url, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final sw = Stopwatch()..start();
    try {
      final resp = await _client
          .get(Uri.parse(url), headers: _headers)
          .timeout(timeout);
      sw.stop();
      final ok = resp.statusCode >= 200 && resp.statusCode < 300;
      String? err;
      if (!ok) {
        err = resp.statusCode >= 500
            ? 'HTTP ${resp.statusCode} - service backend bermasalah'
            : 'HTTP ${resp.statusCode}';
      }
      return (
        ok: ok,
        statusCode: resp.statusCode,
        latencyMs: sw.elapsedMilliseconds,
        error: err,
      );
    } on TimeoutException {
      sw.stop();
      return (
        ok: false,
        statusCode: null,
        latencyMs: sw.elapsedMilliseconds,
        error: 'Timeout (>${timeout.inSeconds}d)',
      );
    } catch (e) {
      sw.stop();
      final msg = e.toString().toLowerCase();
      final friendly = msg.contains('failed host lookup')
          ? 'DNS gagal — cek internet HP / domain'
          : (msg.contains('connection refused')
              ? 'Koneksi ditolak oleh server'
              : 'Gagal terhubung ke server');
      return (
        ok: false,
        statusCode: null,
        latencyMs: sw.elapsedMilliseconds,
        error: friendly,
      );
    }
  }

  Future<Map<String, dynamic>> _getJson(
    String url, {
    required Duration timeout,
  }) async {
    final resp = await _client
        .get(Uri.parse(url), headers: _headers)
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw HttpException('HTTP ${resp.statusCode} on $url',
          statusCode: resp.statusCode);
    }
    final body = resp.body.trim();
    if (body.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw HttpException('Invalid JSON object from $url');
      }
      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      throw HttpException('Non-JSON response from $url');
    }
  }

  /// `GET {engine}/` (with 3s timeout; falls back to `/status` on 404/405).
  Future<FeedStatus> status(String engineUrl) async {
    Map<String, dynamic> j;
    try {
      j = await _getJson(_join(engineUrl, '/'),
          timeout: const Duration(seconds: 3));
    } on HttpException catch (e) {
      if (e.statusCode == 404 || e.statusCode == 405) {
        j = await _getJson(_join(engineUrl, '/status'),
            timeout: const Duration(seconds: 3));
      } else {
        rethrow;
      }
    }
    final s = FeedStatus.tryParse(j);
    if (s == null) throw const HttpException('Malformed tick response');
    return s;
  }

  /// `GET {engine}/candles?tf=..&limit=..`
  Future<List<Candle>> candles(String engineUrl, String tf, int limit) async {
    final j = await _getJson(_join(engineUrl, '/candles?tf=$tf&limit=$limit'),
        timeout: const Duration(seconds: 6));
    final raw = j['candles'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Candle.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  /// `GET {quant}/health`
  Future<Map<String, dynamic>> quantHealth(String quantUrl) async {
    return await _getJson(_join(quantUrl, '/health'),
        timeout: const Duration(seconds: 5));
  }

  /// `GET {quant}/quant/snapshot`
  Future<QuantSnapshot> quantSnapshot(String quantUrl) async {
    final j = await _getJson(_join(quantUrl, '/quant/snapshot'),
        timeout: const Duration(seconds: 8));
    return QuantSnapshot.parse(j);
  }

  /// `GET {quant}/overlay/latest`
  Future<AlertSignal?> overlayLatest(String quantUrl) async {
    final j = await _getJson(_join(quantUrl, '/overlay/latest'),
        timeout: const Duration(seconds: 5));
    return AlertSignal.parseLatestResponse(j);
  }

  /// `GET {quant}/alerts/recent?limit=..&dedupe=false`
  /// dedupe=false wajib: tanpa itu server mengelompokkan per sinyal dan
  /// event lifecycle/momentum tidak terlihat sebagai item baru.
  Future<List<AlertSignal>> alertsRecent(String quantUrl, int limit) async {
    final j = await _getJson(
        _join(quantUrl, '/alerts/recent?limit=$limit&dedupe=false'),
            timeout: const Duration(seconds: 6));
    return AlertSignal.parseRecentList(j);
  }

  /// `POST {quant}/analyze/xauusd` — 35s timeout (9Router AI wait).
  Future<Map<String, dynamic>> analyze({
    required String quantUrl,
    required String mode,
    required double brokerOffset,
    required double balance,
    required double riskPct,
    String note = '',
  }) async {
    final url = _join(quantUrl, '/analyze/xauusd');
    final body = jsonEncode({
      'mode': mode,
      'broker_offset': brokerOffset,
      'balance': balance,
      'risk_pct': riskPct,
      'note': note,
    });
    final resp = await _client
        .post(
          Uri.parse(url),
          headers: {
            ..._headers,
            'Content-Type': 'application/json',
          },
          body: body,
        )
        .timeout(const Duration(milliseconds: Cfg.timeoutAnalyzeMs));
    if (resp.statusCode != 200) {
      throw HttpException('HTTP ${resp.statusCode} on analyze',
          statusCode: resp.statusCode);
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is! Map) throw const HttpException('Malformed analyze response');
    return Map<String, dynamic>.from(decoded);
  }


  /// `GET {quant}/drawings?tf=..&limit=..` (SMC + VP + POC + Liquidity + Projection).
  Future<ChartOverlayBundle?> drawings(
    String quantUrl,
    String tf, {
    int limit = 160,
  }) async {
    final j = await _getJson(
      _join(quantUrl, '/drawings?tf=$tf&limit=$limit'),
      timeout: const Duration(seconds: 6),
    );
    if (j.isEmpty) return null;
    return ChartOverlayBundle.fromJson(j);
  }

  /// `POST {quant}/ask-quant` (asks quant analyzer using live SMC context).
  Future<QuantAskResponse> askQuant({
    required String quantUrl,
    required String question,
    required String tf,
  }) async {
    final url = _join(quantUrl, '/ask-quant');
    final resp = await _client
        .post(
          Uri.parse(url),
          headers: {
            ..._headers,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'question': question, 'tf': tf}),
        )
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw HttpException('HTTP ${resp.statusCode} on ask-quant',
          statusCode: resp.statusCode);
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is! Map) {
      throw const HttpException('Malformed ask-quant response');
    }
    return QuantAskResponse.fromJson(Map<String, dynamic>.from(decoded));
  }

  /// `GET {quant}/news/upcoming` — kalender berita USD mendatang.
  Future<Map<String, dynamic>> newsUpcoming(String quantUrl) async {
    return _getJson(_join(quantUrl, '/news/upcoming'),
        timeout: const Duration(seconds: 10));
  }

  /// `GET {quant}/news/analysis` — analisis AI arah dampak berita ke XAUUSD.
  Future<Map<String, dynamic>> newsAnalysis(String quantUrl) async {
    return _getJson(_join(quantUrl, '/news/analysis'),
        timeout: const Duration(seconds: 60));
  }

  void dispose() => _client.close();
}

class HttpException implements Exception {
  final String message;
  final int? statusCode;
  const HttpException(this.message, {this.statusCode});
  @override
  String toString() => 'HttpException: $message';
}
