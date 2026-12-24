import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../core/constants.dart';

/// High-priority local Android notifications (100% internal, no external apps)
/// + tap deep-link callback to jump directly to the Sinyal tab.
class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void>? _initFuture;

  /// Optional callback invoked when the user taps a local notification.
  void Function(Map<String, dynamic>? payload)? onTapNotification;

  /// Idempotent initialization safe to call at startup and before every show().
  Future<void> init({bool throwOnError = false}) async {
    if (_initialized) return;
    _initFuture ??= _doInit();
    try {
      await _initFuture;
    } catch (_) {
      _initFuture = null;
      if (throwOnError) rethrow;
    }
  }

  Future<void> _doInit() async {
    const android = AndroidInitializationSettings('@drawable/ic_notif');
    const settings = InitializationSettings(
      android: android,
      iOS: null,
      linux: null,
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        Map<String, dynamic>? data;
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          try {
            final decoded = jsonDecode(payload);
            if (decoded is Map) {
              data = Map<String, dynamic>.from(decoded);
            }
          } catch (_) {}
        }
        onTapNotification?.call(data);
      },
    );
    await _ensureChannel();
    _initialized = true;
  }

  Future<void> _ensureChannel() async {
    if (!Platform.isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        Cfg.channelSignal,
        'Sinyal XAUUSD DevoTrade',
        description: 'Notifikasi sinyal BUY/SELL dan update TP/SL di dalam DevoTrade',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        enableLights: true,
      ),
    );
  }

  /// Requests Android 13+ notification permission. Returns true if granted
  /// or not required on this OS version.
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    final enabled = await android.areNotificationsEnabled();
    if (enabled == true) return true;
    final granted = await android.requestNotificationsPermission();
    return granted ?? (enabled ?? false);
  }

  /// Sends a test notification without swallowing errors so the UI can report
  /// real permission or plugin failures clearly. Works fully offline.
  Future<void> testOrThrow() async {
    await init(throwOnError: true);
    await _ensureChannel();
    await _showInternal(
      id: Cfg.notifTestId,
      title: 'DevoTrade — Tes Notifikasi',
      body: 'Channel ${Cfg.channelSignal} aktif. Suara, getar & pop-up siap.',
      payload: const {'tab': 1, 'test': true},
    );
  }

  Future<void> test() async {
    try {
      await testOrThrow();
    } catch (_) {}
  }

  Future<void> showSignal({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    await show(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  Future<void> show({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    try {
      await init(throwOnError: true);
      await _ensureChannel();
      await _showInternal(
        id: id,
        title: title,
        body: body,
        payload: payload,
      );
    } catch (_) {
      // Keep polling loop resilient if notifications are blocked on this device.
    }
  }

  Future<void> _showInternal({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic>? payload,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        Cfg.channelSignal,
        'Sinyal XAUUSD DevoTrade',
        channelDescription:
            'Notifikasi sinyal BUY/SELL dan update TP/SL di dalam DevoTrade',
        importance: Importance.max,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
        enableLights: true,
        icon: '@drawable/ic_notif',
      ),
    );

    final encodedPayload = payload != null ? jsonEncode(payload) : null;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: encodedPayload,
    );
  }
}
