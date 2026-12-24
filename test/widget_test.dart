import 'package:devotrade/core/app_theme.dart';
import 'package:devotrade/models/trade_plan.dart';
import 'package:devotrade/providers/settings_controller.dart';
import 'package:devotrade/services/api_client.dart';
import 'package:devotrade/widgets/signal_card.dart';
import 'package:devotrade/widgets/skeleton_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ApiClient.joinUrl prevents double slashes', () {
    expect(
      ApiClient.joinUrl('https://devochat.go.altare.global/engine/', '/'),
      'https://devochat.go.altare.global/engine/',
    );
    expect(
      ApiClient.joinUrl('https://devochat.go.altare.global/quant/', '/overlay/latest'),
      'https://devochat.go.altare.global/quant/overlay/latest',
    );
    expect(
      ApiClient.joinUrl('https://devochat.go.altare.global/quant', 'alerts/recent?limit=20'),
      'https://devochat.go.altare.global/quant/alerts/recent?limit=20',
    );
  });

  test('SettingsController.isLocalUrl detects only local/emulator URLs', () {
    expect(SettingsController.isLocalUrl('https://devochat.go.altare.global/engine'), isFalse);
    expect(SettingsController.isLocalUrl('http://127.0.0.1:8006'), isTrue);
    expect(SettingsController.isLocalUrl('http://localhost:8005'), isTrue);
    expect(SettingsController.isLocalUrl('http://10.0.2.2:8005'), isTrue);
  });

  testWidgets('SignalCard formats SL distance cleanly without literal placeholders',
      (tester) async {
    const plan = TradePlan(
      decision: 'BUY',
      confidence: 0.78,
      setupName: 'Pullback EMA20',
      entryZoneMin: 3652.00,
      entryZoneMax: 3654.00,
      entryRef: 3653.36,
      sl: 3647.00,
      tp1: 3662.00,
      tp2: 3670.00,
      slDistUsd: 6.36,
      rrTp1: 1.4,
      rrTp2: 2.6,
      bepTrigger: 3659.72,
      trailingRule: null,
      invalidation: 'Break below 3647.00',
      reason: 'Struktur bullish valid.',
      oandaEntryRef: 3653.36,
      brokerOffsetApplied: 0,
      lotCalc: null,
      gateOverrides: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: SignalCard(
              mode: 'scalping',
              plan: plan,
              status: 'ACTIVE',
              brokerOffset: 0,
              balance: 100,
              riskPct: 1.0,
              leverage: 1000,
              onCopy: (_) {},
              onDraw: () {},
              onJournal: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining(r'($dist)'), findsNothing);
    expect(find.textContaining(r'${'), findsNothing);
    expect(find.text('SL'), findsOneWidget);
    expect(find.text('3647.00 (-\$6.36)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SkeletonShimmer helpers render cleanly on 360dp width', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(
          body: SizedBox(
            width: 360,
            child: SkeletonShimmer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SkeletonBar(widthFactor: 0.7, height: 12),
                  SizedBox(height: 8),
                  SkeletonCard(height: 86, lines: 3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(SkeletonCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
