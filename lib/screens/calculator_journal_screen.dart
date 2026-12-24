import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/constants.dart';
import '../../models/app_settings.dart';
import '../../models/journal_entry.dart';
import '../../providers/journal_controller.dart';
import '../../providers/settings_controller.dart';
import '../../providers/terminal_controller.dart';
import '../../services/lot_calculator.dart';
import '../widgets/journal_form_sheet.dart';
import '../widgets/skeleton_shimmer.dart';

class CalculatorJournalScreen extends StatefulWidget {
  const CalculatorJournalScreen({super.key});

  @override
  State<CalculatorJournalScreen> createState() =>
      _CalculatorJournalScreenState();
}

class _CalculatorJournalScreenState extends State<CalculatorJournalScreen> {
  final _balanceCtrl = TextEditingController();
  final _riskCtrl = TextEditingController();
  final _entryCtrl = TextEditingController();
  final _slCtrl = TextEditingController();
  final _tp1Ctrl = TextEditingController();

  int _leverage = Cfg.defaultLeverage;
  bool _hasSyncedDefaults = false;
  bool _dirtyBalance = false;
  bool _dirtyRisk = false;
  bool _dirtyLeverage = false;
  double? _lastDefaultBalance;
  double? _lastDefaultRisk;
  int? _lastDefaultLeverage;

  @override
  void dispose() {
    _balanceCtrl.dispose();
    _riskCtrl.dispose();
    _entryCtrl.dispose();
    _slCtrl.dispose();
    _tp1Ctrl.dispose();
    super.dispose();
  }

  double? _parseNum(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  String _fmtBalance(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  String _fmtRisk(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(1) : v.toString();

  /// Reactively synchronizes default Balance, Risk %, and Leverage from
  /// [SettingsController] whenever they load or change in Pengaturan,
  /// while preserving temporary simulation edits made by the user.
  void _syncDefaultsFromSettings(AppSettings s) {
    final settingsChanged = !_hasSyncedDefaults ||
        _lastDefaultBalance != s.balance ||
        _lastDefaultRisk != s.riskPct ||
        _lastDefaultLeverage != s.leverage;
    if (!settingsChanged) return;

    final balChanged = _lastDefaultBalance != s.balance;
    final riskChanged = _lastDefaultRisk != s.riskPct;
    final levChanged = _lastDefaultLeverage != s.leverage;

    if (!_hasSyncedDefaults || (balChanged && !_dirtyBalance)) {
      _balanceCtrl.text = _fmtBalance(s.balance);
      _dirtyBalance = false;
    }
    if (!_hasSyncedDefaults || (riskChanged && !_dirtyRisk)) {
      _riskCtrl.text = _fmtRisk(s.riskPct);
      _dirtyRisk = false;
    }
    if (!_hasSyncedDefaults || (levChanged && !_dirtyLeverage)) {
      _leverage = Cfg.leverageOptions.contains(s.leverage)
          ? s.leverage
          : Cfg.defaultLeverage;
      _dirtyLeverage = false;
    }

    _lastDefaultBalance = s.balance;
    _lastDefaultRisk = s.riskPct;
    _lastDefaultLeverage = s.leverage;
    _hasSyncedDefaults = true;
  }

  bool _isDifferentFromDefaults(AppSettings s) {
    final bal = _parseNum(_balanceCtrl.text);
    final risk = _parseNum(_riskCtrl.text);
    return (bal != null && (bal - s.balance).abs() > 0.001) ||
        (risk != null && (risk - s.riskPct).abs() > 0.001) ||
        _leverage != s.leverage;
  }

  void _resetToDefaults(AppSettings s) {
    setState(() {
      _balanceCtrl.text = _fmtBalance(s.balance);
      _riskCtrl.text = _fmtRisk(s.riskPct);
      _leverage = Cfg.leverageOptions.contains(s.leverage)
          ? s.leverage
          : Cfg.defaultLeverage;
      _dirtyBalance = false;
      _dirtyRisk = false;
      _dirtyLeverage = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Default disinkronkan dari Pengaturan')),
    );
  }

  LotCalculator? _compute(AppSettings s) {
    final entry = _parseNum(_entryCtrl.text);
    final sl = _parseNum(_slCtrl.text);
    final tp1 = _parseNum(_tp1Ctrl.text);
    final bal = _parseNum(_balanceCtrl.text) ?? s.balance;
    final risk = _parseNum(_riskCtrl.text) ?? s.riskPct;
    if (entry == null || sl == null || entry <= 0 || sl <= 0 || entry == sl) {
      return null;
    }
    if (bal <= 0 || risk <= 0) return null;
    return LotCalculator(
      balance: bal,
      riskPct: risk,
      leverage: _leverage,
      entry: entry,
      sl: sl,
      tp1: tp1,
      brokerOffset: 0,
    );
  }

  void _useLive() {
    final term = context.read<TerminalController>();
    final p = term.activeSignal?.plan;
    final livePx = term.livePrice;

    double? entry = p?.entryRef ?? livePx;
    double? sl = p?.sl;
    double? tp1 = p?.tp1;

    if (entry == null && sl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Harga live sedang dimuat...'),
        ),
      );
      return;
    }

    setState(() {
      if (entry != null) _entryCtrl.text = entry.toStringAsFixed(2);
      if (sl != null) _slCtrl.text = sl.toStringAsFixed(2);
      if (tp1 != null) _tp1Ctrl.text = tp1.toStringAsFixed(2);
    });

    final msg = (p?.entryRef != null && p?.sl != null)
        ? 'Entry, SL & TP1 diisi dari sinyal aktif'
        : 'Entry diisi dari harga live (${entry!.toStringAsFixed(2)}). SL belum ada sinyal.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _confirmClearAll(JournalController journal) async {
    if (journal.entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jurnal sudah kosong')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: kBorder),
        ),
        title: const Text(
          'Hapus Semua Jurnal?',
          style: TextStyle(
            color: kTextPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Semua ${journal.entries.length} catatan trade lokal akan dihapus permanen.',
          style: const TextStyle(color: kTextSecondary, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: kTextSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Hapus Semua',
              style: TextStyle(color: kBear, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await journal.clearAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Semua trade di jurnal telah dihapus')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<SettingsController>();
    final journal = context.watch<JournalController>();
    final s = sc.settings;

    if (sc.loaded) {
      _syncDefaultsFromSettings(s);
    }

    final isLoading = !sc.loaded || !journal.loaded;
    final summary = journal.summary;
    final calc = _compute(s);
    final diffFromDefaults = sc.loaded && _isDifferentFromDefaults(s);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: const Color(0xFF3B82F6),
        backgroundColor: const Color(0xFF1A222E),
        strokeWidth: 2.5,
        displacement: 36,
        onRefresh: () async {
          HapticFeedback.lightImpact();
          // Recompute/reload journal stats & refresh live price from terminal
          final term = context.read<TerminalController>();
          if (sc.loaded) _syncDefaultsFromSettings(s);
          await term.refreshNow();
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: isLoading
                ? _buildSkeleton()
                : ListView(
                    key: const ValueKey('calc_content'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                    children: [
                    // ---------- Kalkulator ----------
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Kalkulator Lot & Margin (1 lot = 100 oz)',
                            style: TextStyle(
                              color: kTextPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        if (diffFromDefaults)
                          TextButton.icon(
                            onPressed: () => _resetToDefaults(s),
                            icon: const Icon(Icons.restart_alt_rounded, size: 14),
                            label: const Text(
                              'Reset Default',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: kInfo,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kSurface,
                        borderRadius: BorderRadius.circular(kRadiusSm),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _numField(
                                  'Balance (\$)',
                                  _balanceCtrl,
                                  hint: _fmtBalance(s.balance),
                                  onChanged: (_) {
                                    setState(() => _dirtyBalance = true);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _numField(
                                  'Risk (%)',
                                  _riskCtrl,
                                  hint: _fmtRisk(s.riskPct),
                                  onChanged: (_) {
                                    setState(() => _dirtyRisk = true);
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _leverageRow(s),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _numField(
                                  'Entry',
                                  _entryCtrl,
                                  hint: 'mis. 3618.50',
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _numField(
                                  'SL',
                                  _slCtrl,
                                  hint: 'mis. 3612.00',
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: _numField(
                                  'TP1 (opsional)',
                                  _tp1Ctrl,
                                  hint: 'mis. 3628.00',
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Material(
                                  color: kElevated,
                                  borderRadius:
                                      BorderRadius.circular(kRadiusSm),
                                  child: InkWell(
                                    borderRadius:
                                        BorderRadius.circular(kRadiusSm),
                                    onTap: _useLive,
                                    child: Container(
                                      height: 40,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      alignment: Alignment.center,
                                      child: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.bolt_outlined,
                                              size: 14,
                                              color: kTextSecondary,
                                            ),
                                            SizedBox(width: 4),
                                            Text(
                                              'Pakai Harga Live',
                                              style: TextStyle(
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
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Entry = harga masuk · SL = batas rugi · TP = target untung. Isi Entry & SL berbeda untuk menghitung lot.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: kMuted,
                              fontSize: 9.5,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Divider(height: 0.7, color: kBorder),
                          const SizedBox(height: 10),
                          if (calc == null)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                'Isi Entry & SL yang berbeda untuk melihat kalkulasi lot dan margin.',
                                style: TextStyle(
                                  color: kTextSecondary,
                                  fontSize: 11.5,
                                  height: 1.3,
                                ),
                              ),
                            )
                          else
                            _calcResultCard(calc),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ---------- Jurnal ----------
                    _section('Jurnal Trade Lokal'),
                    Container(
                      decoration: BoxDecoration(
                        color: kSurface,
                        borderRadius: BorderRadius.circular(kRadiusSm),
                      ),
                      child: Column(
                        children: [
                          // 2x3 statistics grid — flat cells, hairline divider
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _statTile(
                                    'Win Rate',
                                    '${(summary.winRate * 100).toStringAsFixed(0)}%',
                                    summary.totalTrades == 0
                                        ? kTextSecondary
                                        : (summary.winRate >= 0.5
                                            ? kBull
                                            : kAmber),
                                  ),
                                ),
                                Expanded(
                                  child: _statTile(
                                    'Total Trade',
                                    '${summary.totalTrades}',
                                    kTextPrimary,
                                  ),
                                ),
                                Expanded(
                                  child: _statTile(
                                    'PnL Bersih',
                                    '${summary.totalPnl >= 0 ? '+' : '-'}\$${summary.totalPnl.abs().toStringAsFixed(2)}',
                                    summary.totalPnl > 0
                                        ? kBull
                                        : (summary.totalPnl < 0
                                            ? kBear
                                            : kTextPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 0.7, color: kBorder),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _statTile(
                                    'Avg R',
                                    summary.avgR?.toStringAsFixed(2) ?? '—',
                                    kTextPrimary,
                                  ),
                                ),
                                Expanded(
                                  child: _statTile(
                                    'Profit Factor',
                                    summary.profitFactor.toStringAsFixed(2),
                                    summary.totalTrades == 0
                                        ? kTextSecondary
                                        : (summary.profitFactor >= 1
                                            ? kBull
                                            : kAmber),
                                  ),
                                ),
                                Expanded(
                                  child: _statTile(
                                    'Max DD',
                                    '\$${summary.maxDrawdown.toStringAsFixed(2)}',
                                    summary.maxDrawdown > 0
                                        ? kBear
                                        : kTextPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 0.7, color: kBorder),
                          // Beginner glossary — one short line, not a paragraph
                          const Padding(
                            padding: EdgeInsets.fromLTRB(12, 7, 12, 0),
                            child: Text(
                              'Win Rate = % trade profit · PF ≥ 1 = untung · Max DD = penurunan terbesar',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: kMuted,
                                fontSize: 9.5,
                                height: 1.3,
                              ),
                            ),
                          ),
                          const Divider(height: 14, color: kBorder),
                          // Uniform action row: one primary CTA + neutral secondaries
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _journalPrimaryBtn(
                                    icon: Icons.add_rounded,
                                    label: 'Tambah',
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => const JournalFormSheet(),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _journalActionBtn(
                                    icon: Icons.bolt_outlined,
                                    label: 'Isi dari Sinyal',
                                    onTap: () {
                                      final p = context
                                          .read<TerminalController>()
                                          .activeSignal
                                          ?.plan;
                                      if (p == null || p.entryRef == null) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Belum ada sinyal aktif untuk diisi ke jurnal.',
                                            ),
                                          ),
                                        );
                                        return;
                                      }
                                      final entry = journal.fromSignal(p);
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              JournalFormSheet(prefill: entry),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _journalActionBtn(
                                    icon: Icons.delete_outline_rounded,
                                    label: 'Hapus Semua',
                                    onTap: () => _confirmClearAll(journal),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Journal items or clean empty state
                    if (journal.entries.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 28,
                        ),
                        decoration: BoxDecoration(
                          color: kSurface,
                          borderRadius: BorderRadius.circular(kRadiusSm),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 30,
                              color: kTextSecondary.withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Belum ada trade di jurnal',
                              style: TextStyle(
                                color: kTextPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'Tekan + Tambah atau Isi dari Sinyal untuk mencatat trade.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: kMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final e in journal.entries) _journalRow(e, journal),
                  ],
                ),
        ),
      ),
      ),
    );
  }

  Widget _buildSkeleton() {
    return SkeletonShimmer(
      key: const ValueKey('calc_skeleton'),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: const [
          StatsGridSkeleton(),
          SizedBox(height: 14),
          SignalCardSkeleton(),
        ],
      ),
    );
  }

  Widget _calcResultCard(LotCalculator calc) {
    final riskLabel =
        '\$${calc.riskUsd.toStringAsFixed(2)} (${calc.riskPct.toStringAsFixed(1)}%)';
    final marginColor = calc.marginExceedsBalance ? kBear : kTextPrimary;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Rekomendasi Lot',
                  style: TextStyle(
                    color: kTextSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${calc.safeLot.toStringAsFixed(2)} lot',
                style: TextStyle(
                  color: calc.belowMinLot ? kAmber : kBull,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _out('Raw Lot', calc.rawLot.toStringAsFixed(4)),
          _out('Jarak SL', '\$${calc.slDistUsd.toStringAsFixed(2)}'),
          _out('Risiko', riskLabel),
          _out(
            'Margin Dibutuhkan (1:$_leverage)',
            '\$${calc.requiredMargin.toStringAsFixed(2)}',
            valueColor: marginColor,
          ),
          if (calc.tp1 != null) ...[
            _out('Estimasi R:R TP1', calc.rrTp1 != null ? '${calc.rrTp1!.toStringAsFixed(2)}R' : '—',
                valueColor: kInfo),
            _out('Estimasi Profit TP1', '+\$${calc.estProfitTp1.toStringAsFixed(2)}',
                valueColor: kBull),
          ],
          if (calc.belowMinLot) ...[
            const SizedBox(height: 6),
            _alertBanner(
              'Raw lot < 0.01 — risiko terlalu kecil untuk lot minimum.',
              kAmber,
            ),
          ],
          if (calc.marginExceedsBalance) ...[
            const SizedBox(height: 6),
            _alertBanner(
              'Margin \$${calc.requiredMargin.toStringAsFixed(2)} melebihi balance \$${calc.balance.toStringAsFixed(2)} pada leverage 1:$_leverage.',
              kBear,
            ),
          ],
        ],
      ),
    );
  }

  Widget _leverageRow(AppSettings s) {
    final opts = List<int>.from(Cfg.leverageOptions);
    if (!opts.contains(_leverage)) opts.add(_leverage);
    opts.sort();

    return Row(
      children: [
        const Text(
          'Leverage',
          style: TextStyle(
            color: kTextSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: kElevated.withValues(alpha: 0.55),
              border: Border.all(color: kBorder, width: 1),
              borderRadius: BorderRadius.circular(kRadiusSm),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _leverage,
                isExpanded: true,
                dropdownColor: kElevated,
                iconEnabledColor: kTextSecondary,
                items: [
                  for (final l in opts)
                    DropdownMenuItem(
                      value: l,
                      child: Text(
                        '1:$l${l == s.leverage ? ' (default)' : ''}',
                        style: const TextStyle(
                          color: kTextPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _leverage = v;
                    _dirtyLeverage = v != s.leverage;
                  });
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _journalPrimaryBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14),
            const SizedBox(width: 4),
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _journalActionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: kElevated,
      borderRadius: BorderRadius.circular(kRadiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadiusSm),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: kTextSecondary),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: kTextPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _journalRow(JournalEntry e, JournalController journal) {
    final isBuy = e.side == 'BUY';
    final sideColor = isBuy ? kBull : kBear;
    final stUpper = e.status.toUpperCase();
    final stColor = stUpper == 'WIN'
        ? kBull
        : (stUpper == 'LOSS' ? kBear : (stUpper == 'BEP' ? kAmber : kInfo));
    final pnl = e.pnl;
    final pnlColor = pnl == null
        ? kTextSecondary
        : (pnl > 0 ? kBull : (pnl < 0 ? kBear : kTextPrimary));

    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _miniBadge(e.side, sideColor),
              const SizedBox(width: 5),
              _miniBadge(stUpper, stColor),
              const SizedBox(width: 6),
              Text(
                e.type,
                style: const TextStyle(
                  color: kTextSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                pnl != null
                    ? '${pnl >= 0 ? '+' : '-'}\$${pnl.abs().toStringAsFixed(2)}'
                    : '—',
                style: TextStyle(
                  color: pnlColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    _kv('E', e.entry?.toStringAsFixed(2) ?? '—'),
                    _kv('SL', e.sl?.toStringAsFixed(2) ?? '—'),
                    _kv('TP', e.tp?.toStringAsFixed(2) ?? '—'),
                    _kv('Lot', e.lot?.toStringAsFixed(2) ?? '—'),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined, size: 16, color: kInfo),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => JournalFormSheet(prefill: e),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                tooltip: 'Hapus',
                icon: const Icon(Icons.delete_outline_rounded,
                    size: 16, color: kBear),
                onPressed: () => _confirmDeleteRow(e, journal),
              ),
            ],
          ),
          if (e.note != null && e.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              e.note!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kMuted, fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDeleteRow(JournalEntry e, JournalController journal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: kBorder),
        ),
        content: const Text(
          'Hapus trade ini dari jurnal?',
          style: TextStyle(color: kTextPrimary, fontSize: 13),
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
    if (ok != true || e.id == null) return;
    await journal.remove(e.id!);
  }

  Widget _miniBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _kv(String label, String value) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 11, fontFeatures: kTabularFigures),
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(color: kMuted, fontWeight: FontWeight.w500),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(
              color: kTextPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: const TextStyle(
          color: kTextPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _numField(
    String label,
    TextEditingController c, {
    String? hint,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: kTextSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: c,
          onChanged: onChanged,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            color: kTextPrimary,
            fontSize: 13,
            fontFeatures: kTabularFigures,
          ),
          decoration: _deco(hint ?? ''),
        ),
      ],
    );
  }

  Widget _out(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: kTextSecondary, fontSize: 11.5),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? kTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }

  Widget _alertBanner(String msg, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: Text(
        msg,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
    );
  }

  Widget _statTile(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: kTextSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
  }

  InputDecoration _deco(String hint) {
    return InputDecoration(
      hintText: hint.isEmpty ? null : hint,
      hintStyle: const TextStyle(color: kMuted, fontSize: 12),
      isCollapsed: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      filled: true,
      fillColor: kElevated.withValues(alpha: 0.45),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kBorder, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kBorder, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadiusSm),
        borderSide: const BorderSide(color: kInfo, width: 1.1),
      ),
    );
  }
}
