import 'package:devotrade/core/app_theme.dart';
import 'package:devotrade/widgets/candlestick_chart.dart';
import 'package:devotrade/widgets/gate_strip.dart';
import 'package:devotrade/widgets/price_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('skeleton widgets render without layout errors', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          backgroundColor: kAppBg,
          body: SizedBox(
            width: 360,
            child: Column(
              children: [
                PriceHeader(
                  feed: null,
                  sessionName: '',
                  connLabel: 'OFFLINE',
                  ageSec: null,
                  secondsToBarClose: 30,
                  brokerOffset: 0,
                  isConnecting: false,
                  isSyncing: false,
                  retryCountdownSec: 4,
                  onRefresh: () {},
                ),
                const SizedBox(
                  height: 44,
                  child: GateStrip(snapshot: null, shimmer: true),
                ),
                const Expanded(child: ChartSkeleton()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(ChartSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
