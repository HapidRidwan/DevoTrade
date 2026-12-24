class Cfg {
  static const String symbol = 'XAUUSD';
  static const String appName = 'DevoTrade';
  static const String defaultEngineUrl = 'https://devochat.go.altare.global/engine';
  static const String defaultQuantUrl = 'https://devochat.go.altare.global/quant';

  static const int defaultBalance = 100;
  static const double defaultRiskPct = 1.0;
  static const int defaultLeverage = 100;
  static const int defaultPollSec = 1;

  static const List<String> timeframes = ['1m', '5m', '15m', '1h', '4h'];
  static const int tfSeconds = 0; // not used; per-tf seconds below
  static const Map<String, int> tfSec = {
    '1m': 60,
    '5m': 300,
    '15m': 900,
    '1h': 3600,
    '4h': 14400,
  };

  static const List<int> leverageOptions = [100, 200, 500, 1000, 2000];

  // Live merge cadence
  static const int tickPollMs = 600;
  static const int candlesRefreshSec = 12;
  static const int overlayPollSec = 3;
  static const int snapshotRefreshSec = 15;

  // API timeouts
  static const int timeoutFastMs = 3000;
  static const int timeoutAnalyzeMs = 35000;

  // Connection thresholds
  static const double liveLocalAgeSec = 4;
  static const double liveAgeSec = 10;
  static const double staleAgeSec = 15;

  // Alerts dedup cache
  static const int maxSeenAlertIds = 300;

  // Notification ids / channels
  static const String channelSignal = 'devotrade_signals_v2';
  static const int notifTestId = 9001;
}
