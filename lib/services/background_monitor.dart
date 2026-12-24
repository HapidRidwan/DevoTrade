import 'package:flutter/services.dart';

/// Wrapper ke foreground service native Android (AlertPollService.kt).
/// Service native polling /alerts/recent?dedupe=false tiap 15 detik dan
/// menampilkan notifikasi sistem walau aplikasi ditutup dari recent apps,
/// karena ia tidak bergantung pada isolate UI Flutter.
class BackgroundMonitor {
  static const _channel = MethodChannel('devotrade/background');
  static bool _running = false;

  static Future<bool> start() async {
    try {
      final ok = await _channel.invokeMethod<bool>('start') ?? false;
      _running = ok;
      return ok;
    } catch (_) {
      _running = false;
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
    _running = false;
  }

  static bool get isRunning => _running;
}
