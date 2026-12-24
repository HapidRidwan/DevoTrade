import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/formatters.dart';
import '../../models/alert_signal.dart';
import '../../models/quant_snapshot.dart';
import '../../models/trade_plan.dart';
import '../../providers/journal_controller.dart';
import '../../providers/settings_controller.dart';
import '../../providers/terminal_controller.dart';
import '../../widgets/gate_strip.dart';
import '../../widgets/journal_form_sheet.dart';
import '../../widgets/news_strip.dart';
import '../../widgets/signal_card.dart';
import '../../widgets/skeleton_shimmer.dart';

class AlertsScreen extends StatefulWidget {
  final VoidCallback? onJumpToTerminal;

  const AlertsScreen({super.key, this.onJumpToTerminal});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  String _filter = 'Semua';
  List<AlertSignal> _localDbHistory = [];
  bool _initialLoading = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final term = context.read<TerminalController>();
    try {
      final rows = await term.localHistory();
      if (!mounted) return;
      setState(() {
        _localDbHistory = rows;
        _initialLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _initialLoading = false);
    }
  }

  Future<void> _sync() async {
    if (_loading) return;
    setState(() => _loading = true);
    final sw = Stopwatch()..start();
    try {
      await context.read<TerminalController>().syncServerAlerts();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memuat sinyal: $e')),
        );
      }
    }
    await _loadLocal();
    // Keep the refresh ring spinning smoothly on manual pull (~350ms min).
    final elapsed = sw.elapsedMilliseconds;
    if (elapsed < 350) {
      await Future<void>.delayed(Duration(milliseconds: 350 - elapsed));
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: kBorder),
        ),
        title: const Text(
          'Hapus Riwayat Sinyal?',
          style: TextStyle(
            color: kTextPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: const Text(
          'Semua riwayat sinyal lokal akan dihapus. Sinyal baru tetap akan masuk otomatis.',
          style: TextStyle(color: kTextSecondary, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: kTextSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Hapus',
              style: TextStyle(color: kBear, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<TerminalController>().clearHistory();
    await _loadLocal();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Riwayat sinyal dihapus')),
    );
  }

  List<AlertSignal> _combined(TerminalController term) {
    // Dedupe by id + composite twin key so duplicate cards (e.g. 2x
    // SELL 3598.79 in the same minute) collapse; incoming wins in-place.
    final merged = term.dedupeForDisplay(
      [..._localDbHistory, ...term.recentAlerts],
    );
    final list = merged
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    return list;
  }

  List<AlertSignal> _filtered(List<AlertSignal> all) {
    switch (_filter) {
      case 'Scalping':
        return all.where((s) => s.mode == 'scalping').toList();
      case 'Intraday':
        return all.where((s) => s.mode == 'intraday').toList();
      case 'BUY':
        return all.where((s) => s.plan.isBuy).toList();
      case 'SELL':
        return all.where((s) => s.plan.isSell).toList();
      default:
        return all;
    }
  }

  Color _statusColor(AlertSignal s) {
    switch (s.normalizedStatus) {
      case 'TP1_HIT':
      case 'TP2_HIT':
        return kBull;
      case 'SL_HIT':
        return kBear;
      case 'EXPIRED':
        return kAmber;
      case 'ACTIVE':
      default:
        return kInfo;
    }
  }

  @override
  Widget build(BuildContext context) {
    final term = context.watch<TerminalController>();
    final settings = context.read<SettingsController>().settings;
    final journal = context.read<JournalController>();
    final snap = term.snapshot;
    final active = term.activeSignal;
    final items = _filtered(_combined(term));
    final showSkeleton = _initialLoading && items.isEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // news strip
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: NewsStrip(
              news: snap?.news ??
                  const NewsInfo(
                    status: 'CLEAR',
                    note: 'Berita USD: Tidak ada jadwal high-impact',
                    activeBlock: false,
                    upcoming: [],
                    sourceOk: true,
                  ),
            ),
          ),
          // gate strip
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: GateStrip(
              snapshot: snap,
              shimmer: snap == null && (term.isConnecting || term.initialLoading),
              feed: term.feed,
              connLabel: term.conn.label,
            ),
          ),
          // active signal card (collapsible to keep list roomy)
          if (active != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: SignalCard(
                mode: active.mode ?? 'scalping',
                plan: active.plan,
                status: active.normalizedStatus,
                statusNote: active.statusNote,
                brokerOffset: settings.brokerOffset,
                balance: settings.balance,
                riskPct: settings.riskPct,
                leverage: settings.leverage,
                provider: active.provider,
                collapsible: true,
                initiallyExpanded: false,
                onCopy: (text) {
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Sinyal disalin ke clipboard')),
                  );
                },
                onDraw: () {
                  term.drawOnChart(active);
                  widget.onJumpToTerminal?.call();
                },
                onJournal: () => _journalFromSignal(context, journal, active.plan),
              ),
            ),
          // filter chips + actions
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in const [
                          'Semua',
                          'Scalping',
                          'Intraday',
                          'BUY',
                          'SELL',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: _chip(
                              f,
                              _filter == f,
                              () => setState(() => _filter = f),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: kInfo,
                      ),
                    ),
                  )
                else
                  _iconBtn(Icons.sync_rounded, _sync, 'Sync'),
                _iconBtn(Icons.delete_outline_rounded, _clear, 'Hapus'),
              ],
            ),
          ),
          // history list with RefreshIndicator
          Expanded(
            child: RefreshIndicator(
              color: const Color(0xFF3B82F6),
              backgroundColor: const Color(0xFF1A222E),
              strokeWidth: 2.5,
              displacement: 36,
              onRefresh: () async {
                HapticFeedback.lightImpact();
                await _sync();
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: showSkeleton
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                        children: const [
                          SignalCardSkeleton(),
                          SignalCardSkeleton(),
                          SignalCardSkeleton(),
                          SignalCardSkeleton(),
                        ],
                      )
                    : items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(24, 56, 24, 24),
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                size: 40,
                                color: kTextSecondary.withValues(alpha: 0.45),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Belum ada sinyal',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: kTextPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Tarik ke bawah untuk memuat ulang sinyal.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: kTextSecondary,
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                            itemCount: items.length,
                            itemBuilder: (_, i) => _historyItem(
                              items[i],
                              journal,
                              settings.brokerOffset,
                            ),
                          ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? kElevated : kSurface,
          border: Border.all(color: active ? kInfo : kBorder, width: 1),
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? kInfo : kTextSecondary,
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: kTextSecondary),
              Text(
                label,
                style: const TextStyle(color: kTextSecondary, fontSize: 8.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyItem(
    AlertSignal s,
    JournalController journal,
    double brokerOffset,
  ) {
    final p = s.plan;
    final stColor = _statusColor(s);
    final accent = _accentColor(s);
    final stUpper = (s.normalizedStatus ?? '').toUpperCase();
    final modeLabel = (s.mode ?? '').toLowerCase().startsWith('intra')
        ? 'INTRADAY'
        : ((s.mode ?? '').isEmpty ? '—' : 'SCALP');
    final timeStr = s.statusUpdatedAt ?? s.updatedAt;
    final timeDisplay =
        (timeStr != null && timeStr.isNotEmpty) ? isoToWib(timeStr) : '';

    // Point distances & R-multiples from entry (tabular figures).
    final entry = p.entryRef;
    double? delta(double? v) =>
        (v == null || entry == null) ? null : v - entry;
    final slDelta = delta(p.sl);
    final tp1Delta = delta(p.tp1);
    final tp2Delta = delta(p.tp2);
    final rr1 = p.effectiveRrTp1;
    final rr2 = p.effectiveRrTp2;
    String? slSub = stUpper == 'SL_HIT' ? 'SL TERSENTUH' : null;
    String? tp1Sub =
        (stUpper == 'TP1_HIT' || stUpper == 'TP1_CLOSED') ? 'TP1 CLOSED' : null;
    String? tp2Sub = stUpper == 'TP2_HIT' ? 'TP2 CLOSED' : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 3px vertical accent strip (BUY/TP green, SELL/SL red, BEP amber)
            Container(width: 3, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1) Header: direction pill + status pill + mode + conf + WIB
                    Row(
                      children: [
                        _badge(p.decision ?? 'WAIT', accent),
                        const SizedBox(width: 5),
                        _badge(s.statusLabel, stColor, fontSize: 9.0),
                        const SizedBox(width: 5),
                        Text(
                          modeLabel,
                          style: const TextStyle(
                            color: kTextSecondary,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                        if (p.confidence != null) ...[
                          const SizedBox(width: 5),
                          Text(
                            '${(p.confidence! * 100).round()}%',
                            style: const TextStyle(
                              color: kInfo,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ],
                        if (s.gradeBadge != null) ...[
                          const SizedBox(width: 5),
                          _badge(s.gradeBadge!, kBull, fontSize: 9.0),
                        ],
                        if (s.votingSummary != null) ...[
                          const SizedBox(width: 5),
                          _badge(s.votingSummary!, kInfo, fontSize: 9.0),
                        ],
                        const Spacer(),
                        if (timeDisplay.isNotEmpty)
                          Flexible(
                            child: Text(
                              timeDisplay,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kMuted,
                                fontSize: 9,
                                fontFeatures: kTabularFigures,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 9),

                    // 2) 2x2 price grid (flat, no nested boxes)
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _priceCell('Entry', off(entry),
                                  kTextPrimary, null, null),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _priceCell('SL', off(p.sl), kBear,
                                  slDelta, null, sub: slSub),
                            ),
                          ],
                        ),
                        const Divider(height: 14, color: kBorder),
                        Row(
                          children: [
                            Expanded(
                              child: _priceCell('TP1', off(p.tp1), kBull,
                                  tp1Delta, rr1, sub: tp1Sub),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _priceCell('TP2', off(p.tp2), kBull,
                                  tp2Delta, rr2, sub: tp2Sub),
                            ),
                          ],
                        ),
                      ],
                    ),

                    // 3) Soft-tinted result strip
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: stColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Text(
                            s.statusLabel,
                            style: TextStyle(
                              color: stColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              (s.statusNote != null &&
                                      s.statusNote!.trim().isNotEmpty)
                                  ? s.statusNote!
                                  : (p.setupName ??
                                      'Menunggu eksekusi level berikutnya'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kTextSecondary,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 3 action buttons (min 38px, 8px gap)
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _actionBtn(
                          Icons.candlestick_chart_outlined,
                          'Draw',
                          () {
                            context.read<TerminalController>().drawOnChart(s);
                            widget.onJumpToTerminal?.call();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Sinyal ditampilkan di chart')),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        _actionBtn(
                          Icons.copy_rounded,
                          'Copy',
                          () {
                            final text = s.brokerCopyTextLocal(
                              brokerOffset,
                              p.lotCalc?.suggestedLot ?? 0.01,
                            );
                            Clipboard.setData(ClipboardData(text: text));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Sinyal disalin ke clipboard')),
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        _actionBtn(
                          Icons.bookmark_add_outlined,
                          'Jurnal',
                          () => _journalFromSignal(context, journal, p),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Left accent strip color per direction/status.
  Color _accentColor(AlertSignal s) {
    final st = (s.normalizedStatus ?? '').toUpperCase();
    if (st == 'SL_HIT') return kBear;
    if (st == 'BEP_HIT') return kAmber;
    if (st == 'TP1_HIT' ||
        st == 'TP1_CLOSED' ||
        st == 'TP2_HIT' ||
        st == 'TP2_CLOSED') {
      return kBull;
    }
    return s.plan.isBuy ? kBull : (s.plan.isSell ? kBear : kAmber);
  }

  String off(double? v) => (v ?? 0.0).toStringAsFixed(2);

  /// One 2x2 price cell: label, bold tabular price, and signed point distance
  /// (plus optional R-multiple) relative to entry.
  Widget _priceCell(
    String label,
    String price,
    Color color,
    double? delta,
    double? rr, {
    String? sub,
  }) {
    final sign = (delta == null || delta.abs() < 0.005) ? '' : (delta > 0 ? '+' : '-');
    var sub2 = sub ?? '';
    if (delta != null) {
      final body = '$sign${delta.abs().toStringAsFixed(2)} pt';
      sub2 = sub2.isEmpty ? body : '$body • $sub2';
    }
    if (rr != null) {
      final body = '1:${rr.toStringAsFixed(1)}R';
      sub2 = sub2.isEmpty ? body : '$body • $sub2';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: kMuted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            price,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              fontFeatures: kTabularFigures,
            ),
          ),
          if (sub2.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                sub2,
                style: TextStyle(
                  color: sub2.contains('TERSENTUH')
                      ? kBear
                      : (sub2.contains('CLOSED') ? kBull : kMuted),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionBtn(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSm),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 14, color: kTextSecondary),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: const TextStyle(
                      color: kTextPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(String text, Color color, {double fontSize = 10.0}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
      ),
    );
  }

  void _journalFromSignal(
    BuildContext context,
    JournalController journal,
    TradePlan p,
  ) {
    final entry = journal.fromSignal(p);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => JournalFormSheet(prefill: entry),
      ),
    );
  }
}
