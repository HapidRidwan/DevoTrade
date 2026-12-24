import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../services/api_client.dart';
import '../storage/prefs_storage.dart';

/// Wraps [AppSettings] persistence + the shared [ApiClient].
class SettingsController extends ChangeNotifier {
  final ApiClient _api = ApiClient();
  AppSettings _s = AppSettings.defaults();
  bool _loaded = false;
  bool _pinUnlocked = false;

  SettingsController();

  /// Load persisted settings once.
  Future<void> init() async {
    if (_loaded) return;
    _s = await PrefsStorage.load();
    _loaded = true;
    _pinUnlocked = _s.pinHash == null;
    notifyListeners();
  }

  bool get loaded => _loaded;
  bool get pinUnlocked => _pinUnlocked;
  bool get pinEnabled => _s.pinHash != null;

  AppSettings get settings => _s;

  Future<bool> unlockPin(String pin) async {
    final ok = await PrefsStorage.verifyPin(pin);
    if (ok) {
      _pinUnlocked = true;
      notifyListeners();
    }
    return ok;
  }

  Future<void> update(AppSettings next) async {
    _s = next.copyWith(
      engineUrl: next.engineUrl,
      quantUrl: next.quantUrl,
      brokerOffset: next.brokerOffset,
      balance: next.balance,
      riskPct: next.riskPct,
      leverage: next.leverage,
      pollSec: next.pollSec,
      notifySignals: next.notifySignals,
      backgroundMonitor: next.backgroundMonitor,
      applyLocalOffset: next.applyLocalOffset,
    );
    await PrefsStorage.save(_s);
    notifyListeners();
  }

  Future<void> resetDefaults() async {
    _s = AppSettings.defaults();
    await PrefsStorage.save(_s);
    notifyListeners();
  }

  static bool isLocalUrl(String url) {
    final low = url.trim().toLowerCase();
    return low.contains('127.0.0.1') ||
        low.contains('localhost') ||
        low.contains('10.0.2.2');
  }

  /// Independent connection test for Engine (`GET /`) and Quant API
  /// (`GET /overlay/latest`), each with a 5s timeout and no double-slash.
  Future<Map<String, dynamic>> testConnections({
    String? engineUrl,
    String? quantUrl,
  }) async {
    final engBase = (engineUrl ?? _s.engineUrl).trim();
    final qntBase = (quantUrl ?? _s.quantUrl).trim();
    final engTarget = ApiClient.joinUrl(engBase, '/');
    final qntTarget = ApiClient.joinUrl(qntBase, '/overlay/latest');

    final results = await Future.wait([
      _api.probeEndpoint(engTarget, timeout: const Duration(seconds: 5)),
      _api.probeEndpoint(qntTarget, timeout: const Duration(seconds: 5)),
    ]);

    final eng = results[0];
    final qnt = results[1];
    final anyLocal = isLocalUrl(engBase) || isLocalUrl(qntBase);

    return {
      'ok': eng.ok && qnt.ok,
      'engine': {
        'ok': eng.ok,
        'statusCode': eng.statusCode,
        'latencyMs': eng.latencyMs,
        'error': eng.error,
        'url': engTarget,
      },
      'quant': {
        'ok': qnt.ok,
        'statusCode': qnt.statusCode,
        'latencyMs': qnt.latencyMs,
        'error': qnt.error,
        'url': qntTarget,
      },
      'isLocal': anyLocal,
    };
  }

  Future<String?> setPin(String pin) async {
    final hash = await PrefsStorage.setPin(pin);
    _s = _s.copyWith(pinHash: hash);
    await PrefsStorage.save(_s);
    _pinUnlocked = true;
    notifyListeners();
    return hash;
  }

  Future<void> removePin() async {
    await PrefsStorage.clearPin();
    _s = _s.copyWith(pinHash: null);
    await PrefsStorage.save(_s);
    _pinUnlocked = true;
    notifyListeners();
  }

  ApiClient get api => _api;

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }
}
