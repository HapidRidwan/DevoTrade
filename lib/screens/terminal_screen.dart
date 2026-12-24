import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/constants.dart';
import '../../core/formatters.dart';
import '../../providers/terminal_controller.dart';
import '../../providers/settings_controller.dart';
import '../../providers/journal_controller.dart';
import '../../widgets/price_header.dart';
import '../../widgets/candlestick_chart.dart';
import '../../widgets/gate_strip.dart';
import '../../widgets/journal_form_sheet.dart';
import '../../models/alert_signal.dart';
import '../../widgets/chart_overlay_painter.dart';
import '../../widgets/quant_ask_sheet.dart';
import '../../widgets/signal_card.dart';

class TerminalScreen extends StatefulWidget {
  final VoidCallback? onOpenSettings;

  const TerminalScreen({super.key, this.onOpenSettings});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  String _tf = '1m';
  String _mode = 'scalping';
  bool _showEma = true;
  bool _showSRL = true;
  bool _showPivot = true;
  bool _fitSignal = false;
  bool _showSignal = true;
  bool _showSmcOverlay = true;
  ChartOverlayLayerConfig _overlayConfig =
      const ChartOverlayLayerConfig().copyWith(
    showProjection: false,
    showAnnotation: false,
  );

  @override
  Widget build(BuildContext context) {
    final term = context.watch<TerminalController>();
    final settings = context.read<SettingsController>().settings;

    final candles = term.candlesFor(_tf);
    final ema20 = term.ema20For(_tf);
    final ema50 = term.ema50For(_tf);

    final overlay = _showSignal ? term.activeSignal : null;
    final signal = overlay?.plan;
    final supports = term.activeSignal?.supports ??
        term.snapshot?.timeframes[_tf]?.swings.supports ??
        const <double>[];
    final resistances = term.activeSignal?.resistances ??
        term.snapshot?.timeframes[_tf]?.swings.resistances ??
        const <double>[];

    final tfSec = Cfg.tfSec[_tf] ?? 60;

    final session = term.snapshot?.session.name ?? '';
    final secondsToClose = term.feed?.secondsToClose(tfSec) ?? 0;
    final showBroker = settings.brokerOffset != 0;
    final brokerPrice = term.livePrice != null
        ? term.livePrice! + settings.brokerOffset
        : null;
    final overlayBundle = term.overlayBundleFor(_tf);
    final activeOverlays =
        [_showEma, _showSRL, _showPivot, _showSignal].where((e) => e).length +
            (_showSmcOverlay ? _overlayConfig.activeCount : 0);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // ---- Compact price header panel ----
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            decoration: const BoxDecoration(
              color: kSurface,
              border: Border(
                bottom: BorderSide(color: kBorder, width: 1),
              ),
            ),
            child: PriceHeader(
              feed: term.feed,
              snapshot: term.snapshot,
              sessionName: session,
              connLabel: term.conn.label,
              ageSec: term.conn.ageSec,
              secondsToBarClose: secondsToClose,
              brokerOffset: settings.brokerOffset,
              brokerPrice: brokerPrice,
              showBrokerPrice: showBroker,
              isConnecting: term.isConnecting,
              isSyncing: term.isSyncing,
              retryCountdownSec: term.retryCountdownSec,
              onRefresh: term.forceReconnect,
              onTapStatus: () => _showConnInfo(term, settings.engineUrl),
            ),
          ),

          // ---- Timeframe tabs + single compact indicator button ----
          Container(
            height: 38,
            color: kAppBg,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final t in Cfg.timeframes)
                  _tfTab(t, t == _tf, () {
                    setState(() {
                      _tf = t;
                      _fitSignal = false;
                    });
                    term.setTimeframe(t);
                  }),
                const Spacer(),
                _indicatorButton(activeOverlays),
              ],
            ),
          ),

          // ---- Chart canvas / loading / offline empty state ----
          Expanded(
            child: ColoredBox(
              color: kAppBg,
              child: CandlestickChart(
                candles: candles,
                ema20: ema20,
                ema50: ema50,
                signal: signal,
                overlay: overlay,
                livePrice: term.livePrice,
                supports: supports,
                resistances: resistances,
                pivotHigh: term.snapshot?.pivotsDaily?.pdh,
                pivotLow: term.snapshot?.pivotsDaily?.pdl,
                pivot: term.snapshot?.pivotsDaily?.pivot,
                fitSignal: _fitSignal,
                tf: _tf,
                tfSec: tfSec,
                showEma: _showEma,
                showSRL: _showSRL,
                showPivot: _showPivot,
                showSmcOverlay: _showSmcOverlay,
                overlayBundle: overlayBundle,
                overlayConfig: _overlayConfig,
                placeholder: _chartPlaceholder(term, settings.engineUrl),
              ),
            ),
          ),

          // ---- Bottom controls: gate summary + action bar ----
          Container(
            decoration: const BoxDecoration(
              color: kSurface,
              border: Border(
                top: BorderSide(color: kBorder, width: 1),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                  child: GateStrip(
                    snapshot: term.snapshot,
                    shimmer: term.snapshot == null &&
                        (term.isConnecting || term.initialLoading),
                    feed: term.feed,
                    connLabel: term.conn.label,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: Row(
                    children: [
                      _modeSwitch(),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 42,
                        height: 42,
                        child: Material(
                          color: kElevated,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _openQuantSheet(term),
                            child: const Tooltip(
                              message: 'Tanya analisa chart',
                              child: Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 17,
                                color: kTextSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: ElevatedButton(
                            onPressed: term.analyzing
                                ? null
                                : () async {
                                    await term.analyze(mode: _mode);
                                    if (!context.mounted) return;
                                    final err = term.analyzeError;
                                    if (err != null && err.isNotEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Cek Setup gagal: $err',
                                              style: const TextStyle(fontSize: 12)),
                                        ),
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kAccent,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  kAccent.withValues(alpha: 0.4),
                              disabledForegroundColor: Colors.white70,
                              elevation: 0,
                              shadowColor: Colors.transparent,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                            child: term.analyzing
                                ? const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Text('Menganalisis…'),
                                    ],
                                  )
                                : const Text('Cek Setup'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ---- Collapsible signal card (default 1-row summary) ----
          if (term.activeSignal != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 5, 12, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (term.activeSignal!.gradeBadge != null ||
                      term.activeSignal!.votingSummary != null ||
                      term.activeSignal!.consensusVoters.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: _consensusStrip(term.activeSignal!),
                    ),
                  SignalCard(
                mode: term.activeSignal!.mode ?? _mode,
                plan: term.activeSignal!.plan,
                status: term.activeSignal!.normalizedStatus,
                statusNote: term.activeSignal!.statusNote,
                brokerOffset: settings.brokerOffset,
                balance: settings.balance,
                riskPct: settings.riskPct,
                leverage: settings.leverage,
                provider: term.activeSignal?.provider,
                collapsible: true,
                initiallyExpanded: false,
                onCopy: (text) {
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Disalin ke clipboard',
                            style: TextStyle(fontSize: 12))),
                  );
                },
                onDraw: () => setState(() {
                  _showSignal = true;
                  _fitSignal = true;
                }),
                onJournal: () {
                  final entry = context
                      .read<JournalController>()
                      .fromSignal(term.activeSignal!.plan);
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => JournalFormSheet(prefill: entry),
                    ),
                  );
                },
                analyzingMsg: term.analyzing
                    ? 'Menunggu konsensus AI (max 65 detik)…'
                    : null,
              ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showConnInfo(TerminalController term, String engineUrl) {
    final c = term.conn;
    final src = term.feed?.activeSource ?? '—';
    final serverAge = term.feed?.lastTickAgeSec;
    final lastRecv = term.lastTickReceivedAt;
    final recvText = lastRecv == null
        ? '—'
        : '${unixToWibFull(lastRecv.millisecondsSinceEpoch ~/ 1000)} '
            '(${c.localAgeSec?.toStringAsFixed(1) ?? '—'}s lalu)';
    final color = c.label == 'LIVE'
        ? kBull
        : (c.label == 'DELAY' ? kAmber : kBear);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: kBorder),
        ),
        title: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
            const SizedBox(width: 8),
            Text(
              'Status Feed: ${c.label}',
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('Sumber', src),
            _infoRow('Server Age', ageSec(serverAge)),
            _infoRow('Tick Diterima', recvText),
            _infoRow('Engine', engineUrl),
            if (term.lastError != null && term.lastError!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: kBear.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: kBear.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'Error terakhir: ${term.lastError}',
                  style: const TextStyle(
                    color: kBear,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup', style: TextStyle(color: kTextSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              term.forceReconnect();
            },
            child: const Text('Coba Ulang',
                style: TextStyle(color: kInfo, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 86,
            child: Text(
              label,
              style: const TextStyle(color: kTextSecondary, fontSize: 11),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: kTextPrimary,
                fontSize: 11,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartPlaceholder(TerminalController term, String engineUrl) {
    final loading = term.isConnecting || term.initialLoading;
    if (loading) return const ChartSkeleton();
    return Stack(
      fit: StackFit.expand,
      children: [
        const ChartSkeleton(active: false),
        Positioned(
          top: 8,
          left: 10,
          right: 10,
          child: _OfflineBanner(
            retryCountdownSec: term.retryCountdownSec,
            engineUrl: engineUrl,
            lastError: term.lastError,
            onOpenSettings: widget.onOpenSettings,
          ),
        ),
      ],
    );
  }

  Widget _tfTab(String tf, bool active, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: active ? kActiveBg : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          tf,
          style: TextStyle(
            color: active ? Colors.white : kTextSecondary,
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: kTabularFigures,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  Widget _indicatorButton(int activeCount) {
    final active = activeCount > 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _showIndicatorSheet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: kElevated,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.tune_rounded,
              size: 13,
              color: active ? kInfo : kMuted,
            ),
            const SizedBox(width: 4),
            const Text(
              'Indikator',
              style: TextStyle(
                color: kTextPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
            const SizedBox(width: 3),
            Text(
              '($activeCount)',
              style: TextStyle(
                color: active ? kInfo : kMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: kTabularFigures,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showIndicatorSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            void toggle(VoidCallback update) {
              setState(update);
              setSheetState(() {});
            }

            final term = context.read<TerminalController>();
            final smcBundle = term.overlayBundleFor(_tf);
            final srcTag = smcBundle == null
                ? 'Menunggu'
                : (smcBundle.isLocalFallback ? 'Lokal SMC' : 'Server SMC');
            final classicCount =
                [_showEma, _showSRL, _showPivot, _showSignal]
                    .where((e) => e)
                    .length;
            final smcCount = _showSmcOverlay ? _overlayConfig.activeCount : 0;

            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Indikator & Layer SMC',
                              style: TextStyle(
                                color: kTextPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '${classicCount + smcCount}/10 aktif',
                            style: const TextStyle(
                              color: kMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Overlay klasik & Smart Money Concepts ($srcTag).',
                        style: const TextStyle(color: kTextSecondary, fontSize: 11),
                      ),
                      const SizedBox(height: 6),
                      _indicatorOption(
                        'EMA',
                        'Garis tren cepat EMA 20 & 50.',
                        _showEma,
                        (v) => toggle(() => _showEma = v),
                      ),
                      _indicatorOption(
                        'S/R',
                        'Level support & resistance swing.',
                        _showSRL,
                        (v) => toggle(() => _showSRL = v),
                      ),
                      _indicatorOption(
                        'Pivot',
                        'Pivot harian: PDH, PDL, pivot.',
                        _showPivot,
                        (v) => toggle(() => _showPivot = v),
                      ),
                      _indicatorOption(
                        'Sinyal',
                        'Zona entry, SL, TP, dan BEP.',
                        _showSignal,
                        (v) => toggle(() => _showSignal = v),
                      ),
                      const Divider(height: 16, color: kBorder),
                      _indicatorOption(
                        'Layer SMC (Master)',
                        'Tampilkan semua anotasi institusional & Quant.',
                        _showSmcOverlay,
                        (v) => toggle(() => _showSmcOverlay = v),
                      ),
                      if (_showSmcOverlay) ...[
                        _indicatorOption(
                          'Volume Profile',
                          'Histogram beli/jual + POC, VAH, VAL.',
                          _overlayConfig.showVolumeProfile,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showVolumeProfile: v)),
                        ),
                        _indicatorOption(
                          'Zona Demand / Supply / FVG',
                          'Order block & imbalance terdekat.',
                          _overlayConfig.showZones,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showZones: v)),
                        ),
                        _indicatorOption(
                          'Struktur Pasar',
                          'Label HH/HL/LH/LL, BOS & CHoCH.',
                          _overlayConfig.showStructures,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showStructures: v)),
                        ),
                        _indicatorOption(
                          'Likuiditas (BSL / SSL)',
                          'Target pool buy-side & sell-side liquidity.',
                          _overlayConfig.showLiquidity,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showLiquidity: v)),
                        ),
                        _indicatorOption(
                          'Proyeksi Arah',
                          'Panah skenario retest menuju likuiditas.',
                          _overlayConfig.showProjection,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showProjection: v)),
                        ),
                        _indicatorOption(
                          'Kartu Anotasi Quant',
                          'Ringkasan terbaru dari Tanya Quant di sudut chart.',
                          _overlayConfig.showAnnotation,
                          (v) => toggle(() => _overlayConfig =
                              _overlayConfig.copyWith(showAnnotation: v)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _indicatorOption(
    String title,
    String description,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: kTextPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: kInfo,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openQuantSheet(TerminalController term) async {
    await QuantAskSheet.show(context, controller: term, tf: _tf);
  }

  Widget _consensusStrip(AlertSignal sig) {
    final g = sig.gradeBadge;
    final vs = sig.votingSummary;
    final hasVoters = sig.consensusVoters.isNotEmpty;
    final gradeColor = g == 'A+' ? kBull : (g == 'A' ? kTextPrimary : kAmber);
    final summaryText = (vs != null && vs.trim().isNotEmpty)
        ? vs
            .replaceAll(
              'Komite sepakat WAIT (belum ada konfluensi)',
              'belum ada konfluensi',
            )
            .replaceAll('Hard Gate Anti-Gambling', 'menunggu konfirmasi')
        : 'Pendapat ${sig.consensusVoters.length} AI';

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => _showConsensusSheet(sig),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: [
            if (g != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: gradeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  g,
                  style: TextStyle(
                    color: gradeColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                summaryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kTextSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (hasVoters || sig.failReasons.isNotEmpty) ...[
              const Text(
                'Detail',
                style: TextStyle(
                  color: kMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 15, color: kMuted),
            ],
          ],
        ),
      ),
    );
  }

  void _showConsensusSheet(AlertSignal sig) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Detail Voting AI',
                        style: TextStyle(
                          color: kTextPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (sig.gradeBadge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: kBull.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          'GRADE ${sig.gradeBadge}',
                          style: const TextStyle(
                            color: kBull,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (sig.votingSummary != null) sig.votingSummary!,
                    if (sig.avgConfidence != null)
                      'Avg ${(sig.avgConfidence! * 100).round()}%',
                    if (sig.slBufferApplied == true) 'SL Buffer Anti-Wick Aktif',
                  ].join(' • '),
                  style: const TextStyle(color: kTextSecondary, fontSize: 11),
                ),
                if (sig.failReasons.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: kAmber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kAmber.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Alasan Filter:',
                          style: TextStyle(
                            color: kAmber,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        for (final r in sig.failReasons)
                          Text(
                            '• $r',
                            style: const TextStyle(color: kTextPrimary, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (sig.consensusVoters.isEmpty)
                  const Text(
                    'Belum ada rincian voter individual dari backend untuk sinyal ini.',
                    style: TextStyle(color: kMuted, fontSize: 11.5),
                  )
                else
                  for (final v in sig.consensusVoters)
                    Container(
                      margin: const EdgeInsets.only(bottom: 7),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: kElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  v.model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: kTextPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${v.decision} ${(v.confidence * 100).round()}%',
                                style: TextStyle(
                                  color: v.decision == 'BUY'
                                      ? kBull
                                      : (v.decision == 'SELL' ? kBear : kAmber),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: kTabularFigures,
                                ),
                              ),
                            ],
                          ),
                          if (v.reason.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              v.reason,
                              style: const TextStyle(
                                color: kTextSecondary,
                                fontSize: 11,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeSwitch() {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: kElevated,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _modeSegment('SCALP', 'scalping'),
          _modeSegment('INTRADAY', 'intraday'),
        ],
      ),
    );
  }

  Widget _modeSegment(String label, String value) {
    final active = _mode == value;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _mode = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: active ? kSegmentActive : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : kMuted,
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

const Color _kOfflineSoft = Color(0xFFE59A9A);

/// Minimal offline banner shown at the top of an empty chart area while the
/// controller is waiting for the next automatic reconnect attempt.
class _OfflineBanner extends StatelessWidget {
  final int retryCountdownSec;
  final String engineUrl;
  final String? lastError;
  final VoidCallback? onOpenSettings;

  const _OfflineBanner({
    required this.retryCountdownSec,
    required this.engineUrl,
    required this.lastError,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final detail = retryCountdownSec > 0
        ? 'Offline · mencoba ulang dalam ${retryCountdownSec}s...'
        : 'Offline · mencoba ulang...';

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
      decoration: BoxDecoration(
        color: kSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: kBorder.withValues(alpha: 0.9),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Tooltip(
            message: lastError ?? 'Tidak ada koneksi ke server',
            child: Container(
              width: 12,
              height: 12,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _kOfflineSoft.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
              child: Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: _kOfflineSoft,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kTextPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  engineUrl,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kMuted,
                    fontSize: 10,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenSettings,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Text(
                'Ubah Server',
                style: TextStyle(
                  color: kInfo,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
