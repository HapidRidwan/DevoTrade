import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/formatters.dart';
import '../models/alert_signal.dart';
import '../models/app_settings.dart';
import '../models/candle.dart';
import '../models/chart_overlay.dart';
import '../models/feed_status.dart';
import '../models/quant_snapshot.dart';
import '../models/trade_plan.dart';
import '../services/api_client.dart';
import '../services/background_monitor.dart';
import '../services/indicator_calc.dart';
import '../services/notification_service.dart';
import '../storage/local_db.dart';
import '../storage/prefs_storage.dart';

class ConnState {
  final bool online;
  final String label; // LIVE / DELAY / OFFLINE
  final double? ageSec;
  final double? localAgeSec;

  const ConnState({
    required this.online,
    required this.label,
    this.ageSec,
    this.localAgeSec,
  });

  static const unknown = ConnState(online: false, label: 'OFFLINE');
}

/// Owns 3 independent, anti-overlap realtime polling loops:
/// 1. **Tick loop (600ms, 3s timeout):** fetches engine `GET /`, immediately
///    mutates the forming candle locally (bucket rollover + OHLC update).
/// 2. **Candle sync loop (12s or TF switch):** refreshes candle history from
///    the server WITHOUT overwriting/rolling back a newer live forming candle.
/// 3. **Overlay & Alerts loop (3s):** fetches `/overlay/latest` and
///    `/alerts/recent?limit=20`, deduplicates up to 50 IDs in SharedPreferences,
///    seeds on first run without spam, emits in-app banner events, and triggers
///    Android local notifications (respecting Pengaturan toggle).
class TerminalController extends ChangeNotifier with WidgetsBindingObserver {
  static const List<int> _backoffSeconds = [2, 3, 5, 8, 10];

  late final ApiClient _api = ApiClient();
  late final LocalDb _db = LocalDb();
  final NotificationService _notifs = NotificationService();
  AppSettings _settings = AppSettings.defaults();

  // Live feed
  FeedStatus? feed;
  ConnState conn = ConnState.unknown;
  DateTime? _lastTickReceivedAt;
  double? _lastServerTickAgeSec;
  bool _lastTickFailed = false;
  double? _latestLivePrice;

  // Candles per timeframe
  final Map<String, List<Candle>> _candles = {};
  final Map<String, List<double?>> _ema20 = {};
  final Map<String, List<double?>> _ema50 = {};

  // Quant
  QuantSnapshot? snapshot;
  DateTime? lastSnapshotAt;

  // SMC / Volume Profile overlay bundles per timeframe (server + cached local fallback)
  static const String _prefOnlyHighGrade = 'devotrade_notif_only_high_grade';
  static const String _prefNotifyLifecycle = 'devotrade_notif_lifecycle';
  final Map<String, ChartOverlayBundle> _overlayBundles = {};
  final Map<String, ({String sig, ChartOverlayBundle bundle})> _localOverlayCache = {};
  final Map<String, int> _lastDrawingsMs = {};
  bool _drawingsInFlight = false;
  bool onlyHighGradeNotif = false;
  bool notifyLifecycle = true;

  // Overlay / alerts / analysis
  AlertSignal? activeSignal;
  DateTime? signalFetchedAt;
  List<AlertSignal> _recentAlerts = const [];
  final StreamController<AlertSignal> _bannerStream =
      StreamController<AlertSignal>.broadcast();
  bool analyzing = false;
  String? analyzeError;

  // Alert dedup cache (max 50)
  final List<String> _seenAlertIds = [];
  bool _seenSeeded = false;
  bool _seenLoaded = false;

  // Connection / reconnect state
  bool _running = false;
  bool _initialLoad = true;
  bool _isConnecting = false;
  bool _isSyncing = false;
  int _syncTasks = 0;
  int _retryCountdownSec = 0;
  int _failureStreak = 0;
  int _nextTickAllowedMs = 0;
  String? _lastError;
  String _activeTf = '1m';

  // Anti-overlap guards for the 3 independent loops
  bool _tickInFlight = false;
  bool _candlesInFlight = false;
  bool _overlayInFlight = false;
  bool _snapshotInFlight = false;
  int _lastSnapshotMs = 0;

  // Timers & lifecycle
  bool _disposed = false;
  bool _settingsLoaded = false;
  bool _observerRegistered = false;
  Timer? _tickTimer;
  Timer? _candlesTimer;
  Timer? _overlayTimer;
  Timer? _watchdogTimer;

  bool get initialLoading => _initialLoad;
  bool get isConnecting => _isConnecting;
  bool get isSyncing => _isSyncing;
  int get retryCountdownSec => _retryCountdownSec;
  String? get lastError => _lastError;
  DateTime? get lastTickReceivedAt => _lastTickReceivedAt;
  double? get livePrice => _latestLivePrice ?? feed?.latest?.bid ?? feed?.latest?.price;
  List<AlertSignal> get recentAlerts => List.unmodifiable(_recentAlerts);
  Stream<AlertSignal> get alertBannerStream => _bannerStream.stream;

  TerminalController() {
    _ensureObserver();
    unawaited(_bootstrap());
  }

  void _ensureObserver() {
    if (_observerRegistered || _disposed) return;
    WidgetsBinding.instance.addObserver(this);
    _observerRegistered = true;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _bootstrap() async {
    try {
      final s = await PrefsStorage.load();
      if (_disposed) return;
      _settings = s;
    } catch (_) {
      if (_disposed) return;
    }
    try {
      final ids = await PrefsStorage.loadSeenAlertIds();
      final seeded = await PrefsStorage.isSeenAlertsSeeded();
      if (_disposed) return;
      _seenAlertIds
        ..clear()
        ..addAll(ids);
      _seenSeeded = seeded || ids.isNotEmpty;
      _seenLoaded = true;
    } catch (_) {
      _seenLoaded = true;
    }
    try {
      final local = await _db.recentAlerts(limit: 30);
      if (!_disposed && _recentAlerts.isEmpty && local.isNotEmpty) {
        _recentAlerts = _dedupeHistory(const [], local);
      }
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      onlyHighGradeNotif = prefs.getBool(_prefOnlyHighGrade) ?? false;
      notifyLifecycle = prefs.getBool(_prefNotifyLifecycle) ?? true;
    } catch (_) {}
    _settingsLoaded = true;
    unawaited(_notifs.init());
    _notify();
    start();
  }

  // ---------- accessors ----------

  AppSettings get settings => _settings;

  List<Candle> candlesFor(String tf) =>
      List.unmodifiable(_candles[tf] ?? const []);

  List<double?> ema20For(String tf) =>
      List.unmodifiable(_ema20[tf] ?? const []);

  List<double?> ema50For(String tf) =>
      List.unmodifiable(_ema50[tf] ?? const []);

  String get activeTf => _activeTf;

  ChartOverlayBundle? overlayBundleFor(String tf) {
    final server = _overlayBundles[tf];
    final serverAgeMs =
        DateTime.now().millisecondsSinceEpoch - (_lastDrawingsMs[tf] ?? 0);
    if (server != null && !server.isEmpty && serverAgeMs < 25000) {
      return server;
    }
    final bars = _candles[tf];
    if (bars == null || bars.isEmpty) return server;
    final px = livePrice ?? bars.last.close;
    final sig = '${bars.length}_${bars.last.time}_${(px * 100).round()}';
    final cached = _localOverlayCache[tf];
    if (cached != null && cached.sig == sig) return cached.bundle;
    final tickSpread = feed?.latest?.spread;
    final spread = (tickSpread != null && tickSpread > 0) ? tickSpread : 0.20;
    final built = ChartOverlayBundle.fromCandles(
      bars,
      tf: tf,
      livePrice: px,
      spread: spread,
    );
    _localOverlayCache[tf] = (sig: sig, bundle: built);
    return built;
  }

  Future<void> setNotifFilters({
    bool? onlyHighGrade,
    bool? lifecycle,
  }) async {
    if (onlyHighGrade != null) onlyHighGradeNotif = onlyHighGrade;
    if (lifecycle != null) notifyLifecycle = lifecycle;
    _notify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefOnlyHighGrade, onlyHighGradeNotif);
      await prefs.setBool(_prefNotifyLifecycle, notifyLifecycle);
    } catch (_) {}
  }

  void setTimeframe(String tf) {
    if (_activeTf == tf) return;
    _activeTf = tf;
    _notify();
    if (_running && !_disposed) {
      unawaited(_syncCandles(tf));
      unawaited(_pollDrawings(tf, force: true));
    }
  }

  set activeTf(String tf) => setTimeframe(tf);

  void applySettings(AppSettings s) {
    final urlsChanged = s.engineUrl != _settings.engineUrl ||
        s.quantUrl != _settings.quantUrl;
    _settings = s;
    _notify();
    // Foreground service native adalah jalur notifikasi saat aplikasi
    // ditutup; nyalakan/matikan mengikuti toggle pengguna saat itu juga.
    if (s.backgroundMonitor && s.notifySignals) {
      unawaited(BackgroundMonitor.start());
    } else {
      unawaited(BackgroundMonitor.stop());
    }
    if (!_running) return;
    if (urlsChanged) {
      forceReconnect();
    }
  }

  // ---------- lifecycle ----------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    // Battery optimization for Android Go (Infinix Smart 9 HD):
    // stop 600ms tick & 12s candle loops while app is backgrounded.
    if (state == AppLifecycleState.paused) {
      if (!_settingsLoaded || !_running) return;
      _tickTimer?.cancel();
      _tickTimer = null;
      _candlesTimer?.cancel();
      _candlesTimer = null;
      _watchdogTimer?.cancel();
      _watchdogTimer = null;
      _overlayTimer?.cancel();
      _overlayTimer = null;
      // Notifikasi latar belakang ditangani foreground service native
      // (AlertPollService), bukan timer isolate UI yang bisa dibunuh OEM.
      if (_settings.backgroundMonitor && _settings.notifySignals) {
        unawaited(BackgroundMonitor.start());
      }
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    if (!_settingsLoaded) return;
    if (!_running) {
      start();
    } else {
      forceReconnect();
    }
  }

  // ---------- loop control ----------

  void start() {
    if (_running || _disposed) return;
    _ensureObserver();
    _running = true;
    _isConnecting = true;
    _initialLoad = (_candles[_activeTf]?.isEmpty ?? true);
    _failureStreak = 0;
    _retryCountdownSec = 0;
    _nextTickAllowedMs = 0;
    _startTimers();
    _notify();
    // Kick off all 3 loops immediately on connect.
    unawaited(_pollTick());
    unawaited(_syncCandles(_activeTf));
    unawaited(_pollOverlayAndAlerts());
    unawaited(_pollSnapshot());
    unawaited(_pollDrawings(_activeTf, force: true));
  }

  void _startTimers() {
    _cancelTimers();
    // 1. Fast tick loop (600ms)
    _tickTimer = Timer.periodic(
      const Duration(milliseconds: Cfg.tickPollMs),
      (_) => unawaited(_pollTick()),
    );
    // 2. Candle history sync loop (12s)
    _candlesTimer = Timer.periodic(
      const Duration(seconds: Cfg.candlesRefreshSec),
      (_) => unawaited(_syncCandles(_activeTf)),
    );
    // 3. Overlay & Alerts loop (3s)
    _overlayTimer = Timer.periodic(
      const Duration(seconds: Cfg.overlayPollSec),
      (_) => unawaited(_pollOverlayAndAlerts()),
    );
    // Lightweight 1s connection-age & backoff countdown watchdog
    _watchdogTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onWatchdogTick(),
    );
  }

  void _cancelTimers() {
    _tickTimer?.cancel();
    _tickTimer = null;
    _candlesTimer?.cancel();
    _candlesTimer = null;
    _overlayTimer?.cancel();
    _overlayTimer = null;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
  }

  void stop() {
    _running = false;
    _isConnecting = false;
    _retryCountdownSec = 0;
    _cancelTimers();
    _notify();
  }

  void restartLoop() => forceReconnect();

  void forceReconnect() {
    if (_disposed) return;
    _failureStreak = 0;
    _retryCountdownSec = 0;
    _nextTickAllowedMs = 0;
    _lastTickFailed = false;
    _isConnecting = true;
    if (!_running) {
      start();
      return;
    }
    _startTimers();
    _notify();
    unawaited(_pollTick(force: true));
    unawaited(_syncCandles(_activeTf));
    unawaited(_pollOverlayAndAlerts());
    unawaited(_pollSnapshot(force: true));
    unawaited(_pollDrawings(_activeTf, force: true));
  }

  Future<void> refreshNow() async {
    forceReconnect();
  }

  // ---------- watchdog & connection state ----------

  void _onWatchdogTick() {
    if (_disposed || !_running) return;
    var changed = false;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_nextTickAllowedMs > nowMs) {
      final rem = ((_nextTickAllowedMs - nowMs) / 1000).ceil();
      if (rem != _retryCountdownSec) {
        _retryCountdownSec = rem;
        changed = true;
      }
    } else if (_retryCountdownSec != 0) {
      _retryCountdownSec = 0;
      changed = true;
    }

    final prevLabel = conn.label;
    final nextConn = _computeConnState();
    conn = nextConn;
    if (nextConn.label != prevLabel) {
      changed = true;
    }

    // Periodically refresh quant snapshot (~15s) without blocking overlay loop
    if (nowMs - _lastSnapshotMs >= Cfg.snapshotRefreshSec * 1000) {
      unawaited(_pollSnapshot());
    }

    if (changed) _notify();
  }

  ConnState _computeConnState() {
    final receivedAt = _lastTickReceivedAt;
    if (_lastTickFailed || receivedAt == null) {
      return ConnState(
        online: false,
        label: 'OFFLINE',
        ageSec: _lastServerTickAgeSec,
      );
    }
    final localAge =
        DateTime.now().difference(receivedAt).inMilliseconds / 1000.0;
    final serverAge = _lastServerTickAgeSec;

    if (localAge > Cfg.staleAgeSec) {
      return ConnState(
        online: false,
        label: 'OFFLINE',
        ageSec: serverAge ?? localAge,
        localAgeSec: localAge,
      );
    }
    if (localAge <= Cfg.liveLocalAgeSec &&
        (serverAge == null || serverAge <= Cfg.liveAgeSec)) {
      return ConnState(
        online: true,
        label: 'LIVE',
        ageSec: serverAge ?? localAge,
        localAgeSec: localAge,
      );
    }
    if (serverAge != null && serverAge > Cfg.staleAgeSec) {
      return ConnState(
        online: false,
        label: 'OFFLINE',
        ageSec: serverAge,
        localAgeSec: localAge,
      );
    }
    return ConnState(
      online: true,
      label: 'DELAY',
      ageSec: serverAge ?? localAge,
      localAgeSec: localAge,
    );
  }

  // ---------- Loop 1: Fast Tick (600ms, 3s timeout) ----------

  Future<void> _pollTick({bool force = false}) async {
    if (_disposed || !_running || _tickInFlight) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && nowMs < _nextTickAllowedMs) return;

    _tickInFlight = true;
    try {
      final s = await _api.status(_settings.engineUrl);
      if (_disposed) return;

      feed = s;
      _lastTickReceivedAt = DateTime.now();
      _lastServerTickAgeSec = s.lastTickAgeSec;
      _lastTickFailed = false;
      _lastError = null;
      _failureStreak = 0;
      _retryCountdownSec = 0;
      _nextTickAllowedMs = 0;
      _isConnecting = false;

      final px = s.latest?.bid ?? s.latest?.price;
      if (px != null) {
        _latestLivePrice = px;
      }

      conn = _computeConnState();
      _mergeLiveCandle(s);
      _notify();
    } catch (e) {
      if (_disposed) return;
      _lastTickFailed = true;
      _isConnecting = false;
      _initialLoad = false;
      _lastError = _friendlyError(e);

      final idx = math.min(_failureStreak, _backoffSeconds.length - 1);
      final waitSec = _backoffSeconds[idx];
      _failureStreak++;
      _nextTickAllowedMs = DateTime.now().millisecondsSinceEpoch + waitSec * 1000;
      _retryCountdownSec = waitSec;

      conn = _computeConnState();
      _notify();
    } finally {
      _tickInFlight = false;
    }
  }

  /// Mutates the active timeframe's forming candle immediately on each tick.
  void _mergeLiveCandle(FeedStatus s) {
    final tick = s.latest;
    if (tick == null) return;
    final bid = tick.bid ?? tick.price;
    if (bid == null || bid.isNaN || bid <= 0) return;

    final list = _candles[_activeTf];
    if (list == null || list.isEmpty) return;

    final tfSec = Cfg.tfSec[_activeTf] ?? 60;
    final tickUnix = tick.time > 0
        ? unixSeconds(tick.time)
        : (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000);
    final bucket = tickUnix - (tickUnix % tfSec);
    final last = list.last;

    if (bucket > last.time) {
      final open = last.close;
      list.add(Candle(
        time: bucket,
        open: open,
        high: math.max(open, bid),
        low: math.min(open, bid),
        close: bid,
      ));
      if (list.length > 400) {
        list.removeRange(0, list.length - 400);
      }
      _recomputeIndicators(_activeTf);
    } else if (bucket == last.time) {
      list[list.length - 1] = Candle(
        time: last.time,
        open: last.open,
        high: math.max(last.high, bid),
        low: math.min(last.low, bid),
        close: bid,
        volume: last.volume,
      );
      _updateLastIndicatorPoint(_activeTf);
    }
  }

  // ---------- Loop 2: Candle History Sync (12s or TF switch) ----------

  Future<void> _syncCandles(String tf) async {
    if (_disposed || !_running || _candlesInFlight) return;
    _candlesInFlight = true;
    final hadCandles = _candles[tf]?.isNotEmpty ?? false;
    if (!hadCandles) _initialLoad = true;
    _beginSync();
    try {
      await _refreshCandles(tf);
    } catch (e) {
      if (!_disposed && !hadCandles) {
        _lastError ??= _friendlyError(e);
      }
    } finally {
      _candlesInFlight = false;
      if (!_disposed) {
        _initialLoad = false;
        _endSync();
      }
    }
  }

  /// Fetches server candles and merges them WITHOUT rolling back a forming
  /// candle whose bucket timestamp is newer than or equal to the server's last.
  Future<void> _refreshCandles(String tf) async {
    final server = await _api.candles(_settings.engineUrl, tf, 200);
    if (_disposed || server.isEmpty) return;

    final existing = _candles[tf];
    final merged = List<Candle>.from(server);

    if (existing != null && existing.isNotEmpty) {
      final localLast = existing.last;
      final serverLast = merged.last;

      if (localLast.time > serverLast.time) {
        // Preserve any newer live-formed candles strictly after serverLast.
        for (final c in existing) {
          if (c.time > serverLast.time) {
            merged.add(c);
          }
        }
      } else if (localLast.time == serverLast.time) {
        // Keep server's authoritative open/volume, preserve live tick extremes & close.
        merged[merged.length - 1] = Candle(
          time: serverLast.time,
          open: serverLast.open,
          high: math.max(serverLast.high, localLast.high),
          low: math.min(serverLast.low, localLast.low),
          close: localLast.close,
          volume: math.max(serverLast.volume, localLast.volume),
        );
      }
    }

    // Also blend the freshest live tick if it belongs to the active TF.
    if (tf == _activeTf && feed?.latest != null && merged.isNotEmpty) {
      final tick = feed!.latest!;
      final bid = tick.bid ?? tick.price;
      if (bid != null && bid > 0) {
        final tfSec = Cfg.tfSec[tf] ?? 60;
        final tickUnix = tick.time > 0
            ? unixSeconds(tick.time)
            : (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000);
        final bucket = tickUnix - (tickUnix % tfSec);
        final last = merged.last;
        if (bucket > last.time) {
          merged.add(Candle(
            time: bucket,
            open: last.close,
            high: math.max(last.close, bid),
            low: math.min(last.close, bid),
            close: bid,
          ));
        } else if (bucket == last.time) {
          merged[merged.length - 1] = Candle(
            time: last.time,
            open: last.open,
            high: math.max(last.high, bid),
            low: math.min(last.low, bid),
            close: bid,
            volume: last.volume,
          );
        }
      }
    }

    if (merged.length > 400) {
      merged.removeRange(0, merged.length - 400);
    }

    _candles[tf] = merged;
    _recomputeIndicators(tf);
  }

  void _recomputeIndicators(String tf) {
    final cs = _candles[tf] ?? const <Candle>[];
    if (cs.isEmpty) return;
    _ema20[tf] = IndicatorCalc.ema20(cs);
    _ema50[tf] = IndicatorCalc.ema50(cs);
  }

  /// O(1) update for the trailing EMA points on intra-candle ticks (keeps
  /// Infinix X6532 smooth).
  void _updateLastIndicatorPoint(String tf) {
    final cs = _candles[tf];
    if (cs == null || cs.isEmpty) return;
    final e20 = _ema20[tf];
    final e50 = _ema50[tf];
    if (e20 == null || e20.length != cs.length || e50 == null || e50.length != cs.length) {
      _recomputeIndicators(tf);
      return;
    }
    final i = cs.length - 1;
    final close = cs[i].close;
    if (i >= IndicatorCalc.ema20Period && e20[i - 1] != null) {
      const k20 = 2.0 / (IndicatorCalc.ema20Period + 1);
      e20[i] = close * k20 + e20[i - 1]! * (1 - k20);
    }
    if (i >= IndicatorCalc.ema50Period && e50[i - 1] != null) {
      const k50 = 2.0 / (IndicatorCalc.ema50Period + 1);
      e50[i] = close * k50 + e50[i - 1]! * (1 - k50);
    }
  }

  Future<void> refreshAllCandles() async {
    _beginSync();
    try {
      for (final tf in Cfg.timeframes) {
        try {
          await _refreshCandles(tf);
        } catch (_) {}
      }
    } finally {
      _endSync();
    }
  }

  // ---------- Loop 3: Overlay & Alerts (3s) ----------

  Future<void> _pollOverlayAndAlerts() async {
    if (_disposed || !_running || _overlayInFlight) return;
    unawaited(SharedPreferences.getInstance().then((p) => p.setInt(
        'ui_foreground_until',
        DateTime.now().millisecondsSinceEpoch + 20000)));
    _overlayInFlight = true;
    var changed = false;

    try {
      final results = await Future.wait<Object?>([
        _api.overlayLatest(_settings.quantUrl).catchError((_) => null),
        _api.alertsRecent(_settings.quantUrl, 20).catchError((_) => <AlertSignal>[]),
      ]);
      if (_disposed) return;

      final overlay = results[0] as AlertSignal?;
      final alerts = results[1] as List<AlertSignal>? ?? const <AlertSignal>[];

      if (overlay != null) {
        // Anti-overwrite: a still-ACTIVE setup (SL/TP1/TP2 untouched) must not
        // be silently replaced by a newer overlay just because polling synced
        // a fresh payload. Replace only when the current setup finished, when
        // the incoming payload is the same setup (in-place status update), or
        // when there is no current setup. Manual `analyze()` still overrides.
        final resolved = _resolveActiveOverlay(overlay);
        activeSignal = resolved;
        signalFetchedAt = DateTime.now();
        if (resolved.actionable) {
          unawaited(_db.saveAlert(resolved));
        }
        changed = true;
      }

      if (alerts.isNotEmpty) {
        await _processIncomingAlerts(alerts);
        changed = true;
      }
      unawaited(_pollDrawings(_activeTf));
    } finally {
      _overlayInFlight = false;
      if (changed) _notify();
    }
  }

  Future<void> _processIncomingAlerts(List<AlertSignal> incoming) async {
    // Keep newest-first copy for the Sinyal tab, deduplicated so that
    // identical twin cards collapse into one (in-place status update).
    final buffered = incoming.map(_applySlBuffer).toList(growable: false);
    _recentAlerts = _dedupeHistory(_recentAlerts, buffered);

    for (final s in buffered) {
      unawaited(_db.saveAlert(s));
    }

    if (!_seenLoaded) return;

    // First run (cache never seeded / empty): seed IDs silently without spam.
    if (!_seenSeeded && _seenAlertIds.isEmpty) {
      final oldestFirst = List<AlertSignal>.from(incoming)
        ..sort((a, b) => a.updatedAtMs.compareTo(b.updatedAtMs));
      for (final a in oldestFirst) {
        _rememberSeenKey(a.dedupeKey);
      }
      _seenSeeded = true;
      await PrefsStorage.saveSeenAlertIds(_seenAlertIds,
          maxItems: Cfg.maxSeenAlertIds);
      await PrefsStorage.setSeenAlertsSeeded(true);
      return;
    }

    // Collect new alerts not in cache.
    final seenSet = _seenAlertIds.toSet();
    final fresh = incoming.where((a) {
      final key = a.dedupeKey;
      return key.isNotEmpty && !seenSet.contains(key);
    }).toList();

    if (fresh.isEmpty) return;

    // Notify oldest -> newest so status transitions play in order.
    fresh.sort((a, b) => a.updatedAtMs.compareTo(b.updatedAtMs));

    for (final a in fresh) {
      if (_settings.notifySignals && _shouldNotifyAlert(a)) {
        final notifId = a.dedupeKey.hashCode & 0x7FFFFFFF;
        await _notifs.showSignal(
          id: notifId,
          title: a.notifTitle,
          body: a.notifBody,
          payload: {'tab': 1, 'id': a.alertId ?? '', 'event': a.event ?? ''},
        );
        if (!_bannerStream.isClosed) {
          _bannerStream.add(a);
        }
      }
      // Ditandai terlihat SETELAH keputusan & percobaan tampil siklus ini.
      _rememberSeenKey(a.dedupeKey);
    }

    _seenSeeded = true;
    await PrefsStorage.saveSeenAlertIds(_seenAlertIds,
        maxItems: Cfg.maxSeenAlertIds);
    await PrefsStorage.setSeenAlertsSeeded(true);
  }

  void _rememberSeenKey(String key) {
    if (key.isEmpty) return;
    _seenAlertIds.remove(key);
    _seenAlertIds.add(key);
    if (_seenAlertIds.length > Cfg.maxSeenAlertIds) {
      _seenAlertIds.removeRange(0, _seenAlertIds.length - Cfg.maxSeenAlertIds);
    }
  }

  // ---------- Quant snapshot (throttled ~15s) ----------

  Future<void> _pollSnapshot({bool force = false}) async {
    if (_disposed || !_running || _snapshotInFlight) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && nowMs - _lastSnapshotMs < Cfg.snapshotRefreshSec * 1000) {
      return;
    }
    _snapshotInFlight = true;
    _lastSnapshotMs = nowMs;
    try {
      final snap = await _api.quantSnapshot(_settings.quantUrl);
      if (_disposed) return;
      snapshot = snap;
      lastSnapshotAt = DateTime.now();
      _notify();
    } catch (_) {
    } finally {
      _snapshotInFlight = false;
    }
  }

  bool _shouldNotifyAlert(AlertSignal a) {
    final st = (a.normalizedStatus ?? 'ACTIVE').toUpperCase();
    if (st == 'SUPERSEDED' || st == 'DIGANTI') return false;
    if ((a.event ?? '').toUpperCase() == 'MOMENTUM') return true;
    if (st == 'ACTIVE') {
      if (!a.actionable) return false;
      if (onlyHighGradeNotif) {
        final g = a.gradeBadge?.toUpperCase();
        if (g != 'A+' && g != 'A' && g != 'B+') return false;
      }
      return true;
    }
    return notifyLifecycle;
  }

  Future<void> _pollDrawings(String tf, {bool force = false}) async {
    if (_disposed || !_running || _drawingsInFlight) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final lastMs = _lastDrawingsMs[tf] ?? 0;
    if (!force && nowMs - lastMs < 4000) return;
    _drawingsInFlight = true;
    try {
      final bundle = await _api.drawings(_settings.quantUrl, tf, limit: 160);
      if (_disposed || bundle == null || bundle.isEmpty) return;
      _lastDrawingsMs[tf] = DateTime.now().millisecondsSinceEpoch;
      _overlayBundles[tf] = bundle;
      _notify();
    } catch (_) {
      // Keep previous server bundle or local fallback without noisy errors.
    } finally {
      _drawingsInFlight = false;
    }
  }

  /// Asks backend `/ask-quant` using live SMC context; falls back cleanly to
  /// deterministic local SMC summary when the backend is unavailable.
  Future<QuantAskResponse> askQuant(String question, {String? tf}) async {
    final targetTf = tf ?? _activeTf;
    try {
      final res = await _api.askQuant(
        quantUrl: _settings.quantUrl,
        question: question,
        tf: targetTf,
      );
      if (res.drawings != null && !res.drawings!.isEmpty) {
        _overlayBundles[targetTf] = res.drawings!;
      }
      if (res.annotation != null) {
        final cur = _overlayBundles[targetTf] ?? overlayBundleFor(targetTf);
        if (cur != null) {
          _overlayBundles[targetTf] = cur.withAnnotation(res.annotation!);
        }
      }
      _notify();
      return res;
    } catch (_) {
      final cur = overlayBundleFor(targetTf) ?? ChartOverlayBundle.empty(tf: targetTf);
      final px = livePrice ?? (cur.livePrice > 0 ? cur.livePrice : 0.0);
      final poc = cur.volumeProfile.poc;
      final bias = cur.trend == 'bull' ? 'BUY' : (cur.trend == 'bear' ? 'SELL' : 'WAIT');
      final demand = cur.zones.where((z) => z.type == 'DEMAND').toList();
      final supply = cur.zones.where((z) => z.type == 'SUPPLY').toList();
      final bsl = cur.liquidity.where((l) => l.isBuySide).toList();
      final ssl = cur.liquidity.where((l) => !l.isBuySide).toList();

      final parts = <String>[
        'Mode offline/lokal ($targetTf): struktur ${cur.trend.toUpperCase()}, harga ${px.toStringAsFixed(2)} ${px >= poc ? 'di atas' : 'di bawah'} POC ${poc.toStringAsFixed(2)}.',
      ];
      if (demand.isNotEmpty) {
        parts.add('Demand terdekat ${demand.first.low.toStringAsFixed(2)}-${demand.first.high.toStringAsFixed(2)}.');
      }
      if (supply.isNotEmpty) {
        parts.add('Supply terdekat ${supply.first.low.toStringAsFixed(2)}-${supply.first.high.toStringAsFixed(2)}.');
      }
      if (bsl.isNotEmpty || ssl.isNotEmpty) {
        final lTxt = [
          if (bsl.isNotEmpty) 'BSL ${bsl.first.price.toStringAsFixed(2)}',
          if (ssl.isNotEmpty) 'SSL ${ssl.first.price.toStringAsFixed(2)}',
        ].join(' | ');
        parts.add('Likuiditas: $lTxt.');
      }
      if (cur.atr14 > 0) {
        parts.add('ATR14 ${cur.atr14.toStringAsFixed(2)} — jaga buffer SL minimal \$${cur.meta.minSlScalp.toStringAsFixed(2)} (scalp).');
      }

      final ans = parts.join(' ');
      final ann = QuantAnnotationItem(
        price: px,
        ts: DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
        title: 'Quant (Lokal)',
        text: ans,
      );
      _overlayBundles[targetTf] = cur.withAnnotation(ann);
      _notify();
      return QuantAskResponse(
        symbol: 'XAUUSD',
        tf: targetTf,
        question: question,
        answer: ans,
        bias: bias,
        provider: 'local-smc',
        annotation: ann,
        drawings: _overlayBundles[targetTf],
      );
    }
  }

  // ---------- Manual analyze ----------

  /// POST /analyze/xauusd for the given mode. Does NOT clear the chart.
  Future<AlertSignal?> analyze({
    required String mode,
    String note = '',
  }) async {
    if (analyzing) return activeSignal;
    analyzing = true;
    analyzeError = null;
    _notify();
    try {
      final j = await _api.analyze(
        quantUrl: _settings.quantUrl,
        mode: mode,
        brokerOffset: _settings.brokerOffset,
        balance: _settings.balance,
        riskPct: _settings.riskPct,
        note: note,
      );
      final key = mode == 'intraday' ? 'intraday' : 'scalping';
      final planRaw = j[key];
      AlertSignal? sig;
      if (planRaw is Map) {
        final m = Map<String, dynamic>.from(planRaw);
        m['updated_at'] ??= j['analyzed_at'];
        sig = AlertSignal.tryParseOverlay(m);
      } else {
        final m = Map<String, dynamic>.from(j);
        m['updated_at'] ??= j['analyzed_at'];
        sig = AlertSignal.tryParseOverlay(m);
      }
      if (sig != null) {
        // Apply the SL buffer to the freshly created setup (manual analyze),
        // bypassing the history guard since it is a NEW active setup.
        final applied = _applySlBuffer(sig);
        activeSignal = applied;
        signalFetchedAt = DateTime.now();
        if (applied.actionable) {
          await _db.saveAlert(applied);
        }
      }
    } catch (e) {
      analyzeError = _friendlyError(e);
    } finally {
      analyzing = false;
      _notify();
    }
    return activeSignal;
  }

  Future<AlertSignal?> fetchOverlay() async {
    try {
      final sig = await _api.overlayLatest(_settings.quantUrl);
      if (sig != null) {
        activeSignal = _applySlBuffer(sig);
        signalFetchedAt = DateTime.now();
        if (sig.actionable) await _db.saveAlert(activeSignal!);
      }
    } catch (_) {}
    _notify();
    return activeSignal;
  }

  Future<List<AlertSignal>> syncServerAlerts() async {
    final list = await _api.alertsRecent(_settings.quantUrl, 20);
    if (list.isNotEmpty) {
      await _processIncomingAlerts(list);
      _notify();
    }
    return _recentAlerts;
  }

  Future<List<AlertSignal>> localHistory() async {
    final rows = await _db.recentAlerts(limit: 40);
    // Dedupe (and clean) already-stored rows by id + composite twin key so
    // duplicate cards (e.g. 2x SELL 3598.79 in the same minute) collapse.
    return _dedupeHistory(rows, const []);
  }

  Future<void> clearHistory() async {
    await _db.clearAlerts();
    _recentAlerts = const [];
    _notify();
  }

  void drawOnChart(AlertSignal sig) {
    activeSignal = _applySlBuffer(sig);
    signalFetchedAt = DateTime.now();
    _notify();
  }

  /// True when the setup has reached a terminal/completed state, so a new
  /// signal from polling/sync is allowed to replace it. TP1_HIT counts as
  /// replaceable once the position is taken off (per spec).
  static bool _isFinished(AlertSignal s) {
    final st = (s.normalizedStatus ?? '').toUpperCase();
    return st == 'SL_HIT' ||
        st == 'TP2_HIT' ||
        st == 'TP1_HIT' ||
        st == 'TP1_CLOSED' ||
        st == 'BEP_HIT' ||
        st == 'EXPIRED' ||
        st == 'DIGANTI' ||
        st == 'SUPERSEDED';
  }

  /// Whether an incoming overlay/sync payload [next] may replace the currently
  /// displayed [current] setup.
  ///
  /// Rules (per spec):
  ///  * current == null → allowed
  ///  * next.alertId == current.alertId → allowed (same setup, lifecycle
  ///    update in place)
  ///  * current status already finished (SL_HIT / TP1_CLOSED / TP2_HIT /
  ///    BEP_HIT / EXPIRED / SUPERSEDED) → allowed
  ///  * current is no longer overlay-active against [livePrice] → allowed
  ///    (SL/TP2 already hit, or stale by age → chart would be misleading)
  ///  * otherwise → NOT allowed (a still-ACTIVE different setup must not be
  ///    silently overwritten by polling/sync).
  ///
  /// Manual actions (`analyze()` / `drawOnChart()`) bypass this guard on
  /// purpose — the user explicitly asked for that setup to be shown.
  bool _canReplaceActive(AlertSignal? current, AlertSignal next, {double? livePrice}) {
    if (current == null) return true;
    final nextId = next.alertId?.trim() ?? '';
    final curId = current.alertId?.trim() ?? '';
    if (nextId.isNotEmpty && nextId == curId) return true;
    if (_isFinished(current)) return true;
    final effectiveLive = livePrice ?? this.livePrice;
    if (!current.isOverlayActive(livePrice: effectiveLive)) return true;
    return false;
  }

  /// Resolves which active signal to display for an incoming overlay.
  /// Keeps the current ACTIVE setup untouched when a different setup arrives;
  /// replaces only per [_canReplaceActive] rules. Manual `analyze()` still
  /// overrides.
  AlertSignal _resolveActiveOverlay(AlertSignal incoming) {
    final current = activeSignal;
    if (current == null) return _applySlBuffer(incoming);
    if (_canReplaceActive(current, incoming, livePrice: livePrice)) {
      return _applySlBuffer(incoming);
    }
    // Current setup is still ACTIVE and this is a different setup -> do not
    // overwrite it (prevents active setup state overwrite from polling/sync).
    return current;
  }

  /// Point-6 SL anti-wick buffer for XAUUSD.
  ///
  ///   spreadBuffer = max(0.60, spread * 2.5)
  ///   atrBuffer    = atr > 0 ? atr * 0.65 : 0.0
  ///   SCALP    : minSlDist = max(3.5, spreadBuffer + atrBuffer)
  ///   INTRADAY : minSlDist = max(6.5, spreadBuffer + atrBuffer * 1.4)
  ///
  /// If |entry - sl| < minSlDist the SL is shifted away from entry and TP1
  /// (>= 1.2R), TP2 (>= 2.0R) and BEP (0.8R-1.0R) are recomputed.
  ///
  /// Anti-historic guard: any card whose lifecycle status is already set to
  /// something other than ACTIVE (SL_HIT, TP1_HIT, TP2_HIT, TP1_CLOSED,
  /// BEP_HIT, EXPIRED, DIGANTI/SUPERSEDED, ...) is returned untouched so
  /// historical cards never have their prices mutated.
  AlertSignal _applySlBuffer(AlertSignal sig) {
    // Guard #1 (spec): historic cards must never be re-priced.
    final st = sig.normalizedStatus;
    if (st != null && st != 'ACTIVE') return sig;

    final plan = sig.plan;
    final entry = plan.entryRef;
    if (entry == null || plan.isWait) return sig;

    final isIntraday =
        (sig.mode ?? 'scalping').toLowerCase().startsWith('intra');

    final tickSpread = feed?.latest?.spread;
    final atr = snapshot?.timeframes[_activeTf]?.atr14;

    final spreadBuffer =
        (tickSpread != null && tickSpread > 0) ? math.max(0.60, tickSpread * 2.5) : 0.60;
    final atrBuffer = (atr != null && atr > 0) ? atr * 0.65 : 0.0;
    final minSlDist = isIntraday
        ? math.max(6.5, spreadBuffer + atrBuffer * 1.4)
        : math.max(3.5, spreadBuffer + atrBuffer);

    double newSl;
    if (plan.sl == null) {
      newSl = plan.isBuy ? entry - minSlDist : entry + minSlDist;
    } else {
      final dist = (entry - plan.sl!).abs();
      if (dist >= minSlDist) return sig; // already respects the buffer
      newSl = plan.isBuy ? entry - minSlDist : entry + minSlDist;
    }

    // Recompute targets from the widened risk.
    final newTp1 = plan.isBuy
        ? entry + math.max(minSlDist * 1.2,
            plan.tp1 != null ? (plan.tp1! - entry).abs() : 0.0)
        : entry - math.max(minSlDist * 1.2,
            plan.tp1 != null ? (entry - plan.tp1!).abs() : 0.0);
    final newTp2 = plan.isBuy
        ? entry + math.max(minSlDist * 2.0,
            plan.tp2 != null ? (plan.tp2! - entry).abs() : 0.0)
        : entry - math.max(minSlDist * 2.0,
            plan.tp2 != null ? (entry - plan.tp2!).abs() : 0.0);

    // BEP ~0.8R-1.0R of the new risk.
    double newBep;
    final bepDist = plan.bepTrigger != null && plan.tp1 != null
        ? (plan.isBuy
            ? (plan.bepTrigger! - entry).abs()
            : (entry - plan.bepTrigger!).abs())
        : 0.0;
    if (bepDist >= minSlDist * 0.8 && bepDist <= minSlDist * 1.0) {
      newBep = plan.bepTrigger!;
    } else {
      newBep = plan.isBuy
          ? entry + minSlDist // 1.0R fallback
          : entry - minSlDist;
    }

    final adjusted = TradePlan(
      decision: plan.decision,
      confidence: plan.confidence,
      setupName: plan.setupName,
      entryZoneMin: plan.entryZoneMin,
      entryZoneMax: plan.entryZoneMax,
      entryRef: entry,
      sl: newSl,
      tp1: newTp1,
      tp2: newTp2,
      slDistUsd: minSlDist,
      rrTp1: (newTp1 - entry).abs() / minSlDist,
      rrTp2: (newTp2 - entry).abs() / minSlDist,
      bepTrigger: newBep,
      trailingRule: plan.trailingRule,
      invalidation: plan.invalidation,
      reason: plan.reason,
      oandaEntryRef: plan.oandaEntryRef,
      brokerOffsetApplied: plan.brokerOffsetApplied,
      lotCalc: plan.lotCalc,
      gateOverrides: plan.gateOverrides,
    );

    return AlertSignal(
      updatedAt: sig.updatedAt,
      symbol: sig.symbol,
      mode: sig.mode,
      trigger: sig.trigger,
      provider: sig.provider,
      plan: adjusted,
      supports: sig.supports,
      resistances: sig.resistances,
      alertId: sig.alertId,
      event: sig.event,
      status: sig.status,
      statusNote: sig.statusNote,
      statusUpdatedAt: sig.statusUpdatedAt,
      tp1Notified: sig.tp1Notified,
      livePrice: sig.livePrice,
      votesFor: sig.votesFor,
      votesTotal: sig.votesTotal,
      grade: sig.grade,
      qualityGrade: sig.qualityGrade,
      votesSummary: sig.votesSummary,
      consensusVoters: sig.consensusVoters,
      agreeCount: sig.agreeCount,
      totalVoters: sig.totalVoters,
      agreeRatio: sig.agreeRatio,
      avgConfidence: sig.avgConfidence,
      failReasons: sig.failReasons,
      slBufferApplied: true,
      slDist: minSlDist,
    );
  }

  /// Composite twin key: mode + direction + entry/sl/tp1 (2 decimals) +
  /// 2-minute time bucket. Two identical cards (e.g. 2x SELL 3598.79 in the
  /// same minute) collapse under this key even when their alert ids differ.
  static String _twinKey(AlertSignal s) {
    final p = s.plan;
    final mode = (s.mode ?? 'scalp').toLowerCase().startsWith('intra')
        ? 'intraday'
        : 'scalp';
    final bucket = s.updatedAtMs > 0 ? (s.updatedAtMs ~/ 120000) : 0;
    return '${mode}_${p.decision ?? 'WAIT'}_${(p.entryRef ?? 0).toStringAsFixed(2)}'
        '_${(p.sl ?? 0).toStringAsFixed(2)}_${(p.tp1 ?? 0).toStringAsFixed(2)}_$bucket';
  }

  /// Point-5 dedup key for history/sync: prefer the unique alert `id` (so a
  /// status update updates the existing card in place); fall back to the
  /// composite `${mode}_${decision}_${entry}_${sl}_${tp1}` + a 2-minute time
  /// bucket so identical twins collapse when no id is present.
  static String historyDedupeKey(AlertSignal s) {
    final id = s.alertId?.trim() ?? '';
    if (id.isNotEmpty) return id;
    return _twinKey(s);
  }

  /// Dedupe existing and incoming alerts so twin cards collapse into a single
  /// entry whose status is updated in-place. Returns newest-first. Duplicates
  /// with the same alert id collapse (in-place status update); duplicates with
  /// different ids but identical composite+2-min bucket (true twins from
  /// repeated fetches) collapse keeping the newest.
  List<AlertSignal> _dedupeHistory(List<AlertSignal> existing, List<AlertSignal> incoming) {
    // Sort oldest -> newest so a status update overwrites the same card in
    // place and the newest state always wins (last write wins).
    final all = <AlertSignal>[...existing, ...incoming]
      ..sort((a, b) => a.updatedAtMs.compareTo(b.updatedAtMs));

    final out = <String, AlertSignal>{};
    final twinOwner = <String, String>{};
    for (final s in all) {
      // historyDedupeKey is used on EVERY load/sync path so duplicates from
      // local storage and the API collapse identically.
      final key = historyDedupeKey(s);
      final tk = _twinKey(s);
      final owner = twinOwner[tk];
      if (owner == null) {
        twinOwner[tk] = key;
        out[key] = s;
      } else if (owner == key) {
        out[key] = s; // in-place status update for the same setup
      } else {
        // A different id that is a twin of the owner -> the newest wins.
        out.remove(owner);
        out[key] = s;
        twinOwner[tk] = key;
      }
    }

    final merged = out.values.toList(growable: false);
    merged.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return merged;
  }

  /// Emits an in-app floating test banner (works fully offline, no backend).
  void emitTestBanner() {
    if (_bannerStream.isClosed) return;
    final sample = AlertSignal.tryParseOverlay({
      'id': 'test_notif_${DateTime.now().millisecondsSinceEpoch}',
      'event': 'NEW_SIGNAL',
      'status': 'ACTIVE',
      'mode': 'scalping',
      'decision': 'BUY',
      'setup_name': 'Tes Notifikasi Internal',
      'reason': 'Banner in-app & notifikasi lokal Android berjalan normal.',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    if (sample != null) {
      _bannerStream.add(sample);
    }
  }

  void _beginSync() {
    _syncTasks++;
    if (!_isSyncing) {
      _isSyncing = true;
      _notify();
    }
  }

  void _endSync() {
    if (_syncTasks > 0) _syncTasks--;
    if (_syncTasks == 0) _isSyncing = false;
    _notify();
  }

  List<AlertSignal> dedupeForDisplay(List<AlertSignal> list) {
    return _dedupeHistory(const [], list);
  }

  String _friendlyError(Object e) {
    if (e is HttpException) {
      if (e.statusCode != null) return 'HTTP ${e.statusCode}';
      return e.message;
    }
    final msg = e.toString().toLowerCase();
    if (msg.contains('timeout')) return 'Timeout (server lambat)';
    if (msg.contains('failed host lookup')) return 'DNS / tidak ada internet';
    if (msg.contains('connection refused') ||
        msg.contains('network is unreachable') ||
        msg.contains('socketexception') ||
        msg.contains('clientexception')) {
      return 'Koneksi gagal — cek URL/jaringan';
    }
    return 'Server tidak dapat dijangkau';
  }

  Future<void> disposeAsync() async {
    stop();
    await _db.close();
  }

  @override
  void dispose() {
    _disposed = true;
    _running = false;
    _isConnecting = false;
    _isSyncing = false;
    _cancelTimers();
    unawaited(_bannerStream.close());
    if (_observerRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _observerRegistered = false;
    }
    _api.dispose();
    super.dispose();
  }
}
