import 'dart:async';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../models/alert_signal.dart';
import 'api_client.dart';

/// Android foreground-service worker: polls `/overlay/latest` every 12s
/// while the app is minimized or the screen is off. Runs on the main
/// isolate so it shares the [ApiClient] and can fire notifications.
class BackgroundMonitor {
  static bool _running = false;
  static int _runId = 0;

  static Future<void> start({
    required ApiClient api,
    required String quantUrl,
    required Future<void> Function(AlertSignal sig) onSignal,
    required Future<void> Function() notifyTick,
  }) async {
    if (_running) return;
    _running = true;
    final myRun = ++_runId;

    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'xau_watch',
        channelName: 'DevoTrade Monitor',
        channelDescription: 'Pemantau sinyal XAUUSD latar belakang',
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
      ),
    );

    await FlutterForegroundTask.startService(
      notificationTitle: 'Memantau XAUUSD…',
      notificationText: 'Pemantau latar belakang aktif (12 dtk)',
    );

    await notifyTick();

    while (_running && _runId == myRun) {
      try {
        final sig = await api.overlayLatest(quantUrl);
        if (sig != null && sig.actionable) {
          await onSignal(sig);
        }
      } catch (_) {
        // network blip — keep looping
      }
      await Future.delayed(const Duration(seconds: 12));
    }
  }

  static Future<void> stop() async {
    _running = false;
    _runId++;
    await FlutterForegroundTask.stopService();
  }

  static bool get isRunning => _running;
}
