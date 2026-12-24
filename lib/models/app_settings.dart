import '../core/constants.dart';
import '../core/formatters.dart';

/// Everything persisted in SharedPreferences.
class AppSettings {
  final String engineUrl;
  final String quantUrl;
  final double brokerOffset;
  final double balance;
  final double riskPct;
  final int leverage;
  final int pollSec;
  final bool notifySignals;
  final bool backgroundMonitor;
  final bool applyLocalOffset;
  final String? pinHash;
  final String lastNotifiedTs;

  const AppSettings({
    required this.engineUrl,
    required this.quantUrl,
    required this.brokerOffset,
    required this.balance,
    required this.riskPct,
    required this.leverage,
    required this.pollSec,
    required this.notifySignals,
    required this.backgroundMonitor,
    required this.applyLocalOffset,
    required this.pinHash,
    required this.lastNotifiedTs,
  });

  static AppSettings defaults() => const AppSettings(
        engineUrl: Cfg.defaultEngineUrl,
        quantUrl: Cfg.defaultQuantUrl,
        brokerOffset: 0,
        balance: 100,
        riskPct: Cfg.defaultRiskPct,
        leverage: Cfg.defaultLeverage,
        pollSec: Cfg.defaultPollSec,
        notifySignals: true,
        backgroundMonitor: false,
        applyLocalOffset: false,
        pinHash: null,
        lastNotifiedTs: '',
      );

  AppSettings copyWith({
    String? engineUrl,
    String? quantUrl,
    double? brokerOffset,
    double? balance,
    double? riskPct,
    int? leverage,
    int? pollSec,
    bool? notifySignals,
    bool? backgroundMonitor,
    bool? applyLocalOffset,
    String? pinHash,
    String lastNotifiedTs = '',
  }) {
    return AppSettings(
      engineUrl: (engineUrl ?? this.engineUrl).trim().replaceAll(RegExp(r'/+$'), ''),
      quantUrl: (quantUrl ?? this.quantUrl).trim().replaceAll(RegExp(r'/+$'), ''),
      brokerOffset: brokerOffset ?? this.brokerOffset,
      balance: balance ?? this.balance,
      riskPct: riskPct ?? this.riskPct,
      leverage: leverage ?? this.leverage,
      pollSec: pollSec ?? this.pollSec,
      notifySignals: notifySignals ?? this.notifySignals,
      backgroundMonitor: backgroundMonitor ?? this.backgroundMonitor,
      applyLocalOffset: applyLocalOffset ?? this.applyLocalOffset,
      pinHash: pinHash ?? this.pinHash,
      lastNotifiedTs: lastNotifiedTs.isEmpty ? this.lastNotifiedTs : lastNotifiedTs,
    );
  }

  static AppSettings fromPrefs(dynamic p) {
    final d = defaults();
    return AppSettings(
      engineUrl: p?.engineUrl ?? d.engineUrl,
      quantUrl: p?.quantUrl ?? d.quantUrl,
      brokerOffset: toDoubleOrNull(p?.brokerOffset) ?? 0,
      balance: toDoubleOrNull(p?.balance) ?? d.balance,
      riskPct: toDoubleOrNull(p?.riskPct) ?? d.riskPct,
      leverage: toDoubleOrNull(p?.leverage)?.round() ?? d.leverage,
      pollSec: toDoubleOrNull(p?.pollSec)?.round() ?? d.pollSec,
      notifySignals: (p?.notifySignals ?? true),
      backgroundMonitor: (p?.backgroundMonitor ?? false),
      applyLocalOffset: (p?.applyLocalOffset ?? false),
      pinHash: p?.pinHash,
      lastNotifiedTs: p?.lastNotifiedTs ?? '',
    );
  }
}
