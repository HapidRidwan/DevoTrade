import 'package:shared_preferences/shared_preferences.dart';

import '../core/crypto_utils.dart';
import '../models/app_settings.dart';

/// SharedPreferences-backed settings: engine/quant URL, broker offset,
/// balance, risk %, leverage, PIN hash, last-notified timestamp.
class PrefsStorage {
  static const _kEngine = 'engine_url';
  static const _kQuant = 'quant_url';
  static const _kOffset = 'broker_offset';
  static const _kBalance = 'balance';
  static const _kRisk = 'risk_pct';
  static const _kLev = 'leverage';
  static const _kPoll = 'poll_sec';
  static const _kNotify = 'notify_signals';
  static const _kBg = 'background_monitor';
  static const _kApplyOffset = 'apply_local_offset';
  static const _kPin = 'pin_hash';
  static const _kLastNotified = 'last_notified_ts';
  static const _kSeenAlertIds = 'seen_alert_ids';
  static const _kSeenAlertsSeeded = 'seen_alert_ids_seeded';

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    final s = AppSettings(
      engineUrl: p.getString(_kEngine) ?? AppSettings.defaults().engineUrl,
      quantUrl: p.getString(_kQuant) ?? AppSettings.defaults().quantUrl,
      brokerOffset: (p.getDouble(_kOffset) ?? 0),
      balance: p.getDouble(_kBalance) ??
          AppSettings.defaults().balance,
      riskPct: p.getDouble(_kRisk) ?? AppSettings.defaults().riskPct,
      leverage: p.getInt(_kLev) ?? AppSettings.defaults().leverage,
      pollSec: p.getInt(_kPoll) ?? AppSettings.defaults().pollSec,
      notifySignals: p.getBool(_kNotify) ?? true,
      backgroundMonitor: p.getBool(_kBg) ?? false,
      applyLocalOffset: p.getBool(_kApplyOffset) ?? false,
      pinHash: p.getString(_kPin),
      lastNotifiedTs: p.getString(_kLastNotified) ?? '',
    );
    return s;
  }

  static Future<void> save(AppSettings s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kEngine, s.engineUrl);
    await p.setString(_kQuant, s.quantUrl);
    await p.setDouble(_kOffset, s.brokerOffset);
    await p.setDouble(_kBalance, s.balance);
    await p.setDouble(_kRisk, s.riskPct);
    await p.setInt(_kLev, s.leverage);
    await p.setInt(_kPoll, s.pollSec);
    await p.setBool(_kNotify, s.notifySignals);
    await p.setBool(_kBg, s.backgroundMonitor);
    await p.setBool(_kApplyOffset, s.applyLocalOffset);
    if (s.pinHash != null) {
      await p.setString(_kPin, s.pinHash!);
    } else {
      await p.remove(_kPin);
    }
    if (s.lastNotifiedTs.isNotEmpty) {
      await p.setString(_kLastNotified, s.lastNotifiedTs);
    } else {
      await p.remove(_kLastNotified);
    }
  }

  static Future<String> setPin(String pin) async {
    final hash = sha256Hex(pin);
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPin, hash);
    return hash;
  }

  static Future<void> clearPin() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_kPin);
  }

  static Future<bool> verifyPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    final stored = p.getString(_kPin);
    if (stored == null || stored.isEmpty) return true;
    return secureEquals(stored, sha256Hex(pin));
  }

  static Future<String> lastNotified() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kLastNotified) ?? '';
  }

  static Future<void> setLastNotified(String ts) async {
    final p = await SharedPreferences.getInstance();
    if (ts.isEmpty) {
      await p.remove(_kLastNotified);
    } else {
      await p.setString(_kLastNotified, ts);
    }
  }

  static Future<List<String>> loadSeenAlertIds() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kSeenAlertIds) ?? const <String>[];
  }

  static Future<void> saveSeenAlertIds(List<String> ids,
      {int maxItems = 50}) async {
    final p = await SharedPreferences.getInstance();
    final trimmed = ids.length > maxItems
        ? ids.sublist(ids.length - maxItems)
        : ids;
    await p.setStringList(_kSeenAlertIds, trimmed);
  }

  static Future<bool> isSeenAlertsSeeded() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kSeenAlertsSeeded) ?? false;
  }

  static Future<void> setSeenAlertsSeeded(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kSeenAlertsSeeded, value);
  }

  static Future<void> resetAll() async {
    final p = await SharedPreferences.getInstance();
    const keys = [
      _kEngine,
      _kQuant,
      _kOffset,
      _kBalance,
      _kRisk,
      _kLev,
      _kPoll,
      _kNotify,
      _kBg,
      _kApplyOffset,
      _kPin,
      _kLastNotified,
      _kSeenAlertIds,
      _kSeenAlertsSeeded,
    ];
    await Future.forEach(keys, p.remove);
  }
}
