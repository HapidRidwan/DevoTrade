import 'package:flutter/foundation.dart';

import '../models/journal_entry.dart';
import '../models/trade_plan.dart';
import '../storage/local_db.dart';

class JournalController extends ChangeNotifier {
  final LocalDb _db = LocalDb();
  List<JournalEntry> _entries = [];
  bool _loaded = false;

  JournalController() {
    load();
  }

  bool get loaded => _loaded;
  List<JournalEntry> get entries => List.unmodifiable(_entries);

  Future<void> load() async {
    try {
      _entries = await _db.journal();
    } catch (_) {
      _entries = [];
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> add(JournalEntry e) async {
    await _db.addJournal(e);
    await load();
  }

  Future<void> update(JournalEntry e) async {
    await _db.updateJournal(e);
    await load();
  }

  Future<void> remove(int id) async {
    await _db.deleteJournal(id);
    await load();
  }

  Future<void> clearAll() async {
    await _db.clearJournal();
    await load();
  }

  /// Summary computed from closed entries only.
  JournalSummary get summary {
    var wins = 0,
        losses = 0,
        beps = 0,
        total = 0;
    double pnlSum = 0, rSum = 0, rCount = 0, peak = 0, dd = 0, running = 0;
    for (final e in _entries) {
      if (!e.isClosed || e.pnl == null) continue;
      total++;
      final pnl = e.pnl!;
      pnlSum += pnl;
      if (pnl > 0) {
        wins++;
      } else if (pnl < 0) {
        losses++;
      } else {
        beps++;
      }
      final r = _approxR(e);
      if (r != null) {
        rSum += r;
        rCount++;
      }
      running += pnl;
      if (running > peak) peak = running;
      if (peak - running > dd) dd = peak - running;
    }
    final closed = wins + losses + beps;
    final winRate = closed == 0 ? 0.0 : wins / closed;
    final gp = _grossProfit();
    final gl = _grossLoss().abs();
    final profitFactor = gl == 0 ? (gp > 0 ? 99.0 : 0.0) : gp / gl;
    return JournalSummary(
      totalTrades: total,
      winRate: winRate,
      totalPnl: pnlSum,
      avgR: rCount == 0 ? null : rSum / rCount,
      profitFactor: profitFactor,
      maxDrawdown: dd,
    );
  }

  double _grossProfit() =>
      _entries.where((e) => e.isClosed && (e.pnl ?? 0) > 0).fold(0.0,
          (s, e) => s + e.pnl!);
  double _grossLoss() =>
      _entries.where((e) => e.isClosed && (e.pnl ?? 0) < 0).fold(0.0,
          (s, e) => s + e.pnl!);

  double? _approxR(JournalEntry e) {
    final entry = e.entry;
    final sl = e.sl;
    if (entry == null || sl == null || sl == entry) return null;
    final slDist = (entry - sl).abs();
    if (slDist == 0) return null;
    final pnl = e.pnl ?? 0;
    final lot = e.lot ?? 0.01;
    final usdPerPoint = lot * 100;
    final pointMove = pnl / usdPerPoint;
    return pointMove / slDist;
  }

  /// Auto-fill a new journal row from the latest signal.
  JournalEntry fromSignal(TradePlan p) {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    return JournalEntry(
      createdUnix: now,
      side: p.isBuy ? 'BUY' : 'SELL',
      type: 'SCALP',
      entry: p.entryRef,
      sl: p.sl,
      tp: p.tp1,
      lot: p.lotCalc?.suggestedLot,
      status: 'OPEN',
      note: p.setupName,
    );
  }

  LocalDb get db => _db;
}

class JournalSummary {
  final int totalTrades;
  final double winRate;
  final double totalPnl;
  final double? avgR;
  final double profitFactor;
  final double maxDrawdown;

  const JournalSummary({
    required this.totalTrades,
    required this.winRate,
    required this.totalPnl,
    required this.avgR,
    required this.profitFactor,
    required this.maxDrawdown,
  });
}
