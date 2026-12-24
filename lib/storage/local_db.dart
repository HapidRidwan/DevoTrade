import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/formatters.dart';
import '../models/alert_signal.dart';
import '../models/chart_drawing.dart';
import '../models/journal_entry.dart';
import '../models/trade_plan.dart';

/// SQLite layer: `alerts`, `chart_drawings`, `journal_entries`.
class LocalDb {
  LocalDb();
  static final LocalDb instance = LocalDb();

  static const String dbPathName = 'devotrade.db';
  Database? _db;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    final path = p.join(dir, dbPathName);
    _db = await openDatabase(
      path,
      version: 2,
      onCreate: (db, _) async {
        await db.execute('''
CREATE TABLE IF NOT EXISTS alerts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  updated_at TEXT UNIQUE NOT NULL,
  alert_id TEXT,
  event TEXT,
  status TEXT,
  status_note TEXT,
  status_updated_at TEXT,
  tp1_notified INTEGER DEFAULT 0,
  live_price REAL,
  mode TEXT,
  decision TEXT,
  setup_name TEXT,
  entry_ref REAL,
  sl REAL,
  tp1 REAL,
  tp2 REAL,
  bep REAL,
  confidence REAL,
  reason TEXT,
  broker_offset_applied REAL,
  created_unix INTEGER NOT NULL
)
''');
        await db.execute('''
CREATE TABLE IF NOT EXISTS chart_drawings (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  tf TEXT NOT NULL,
  type TEXT NOT NULL,
  x1 REAL NOT NULL,
  y1 REAL NOT NULL,
  x2 REAL NOT NULL,
  y2 REAL NOT NULL,
  created_unix INTEGER NOT NULL
)
''');
        await db.execute('''
CREATE TABLE IF NOT EXISTS journal_entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  created_unix INTEGER NOT NULL,
  side TEXT NOT NULL,
  type TEXT NOT NULL,
  entry REAL,
  sl REAL,
  tp REAL,
  lot REAL,
  status TEXT NOT NULL DEFAULT 'OPEN',
  close_price REAL,
  pnl REAL,
  note TEXT
)
''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          for (final sql in const [
            'ALTER TABLE alerts ADD COLUMN alert_id TEXT',
            'ALTER TABLE alerts ADD COLUMN event TEXT',
            'ALTER TABLE alerts ADD COLUMN status TEXT',
            'ALTER TABLE alerts ADD COLUMN status_note TEXT',
            'ALTER TABLE alerts ADD COLUMN status_updated_at TEXT',
            'ALTER TABLE alerts ADD COLUMN tp1_notified INTEGER DEFAULT 0',
            'ALTER TABLE alerts ADD COLUMN live_price REAL',
          ]) {
            try {
              await db.execute(sql);
            } catch (_) {}
          }
        }
      },
    );
    return _db!;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  // ---------- alerts ----------

  Future<int> saveAlert(AlertSignal s) async {
    final db = await _open();
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final key = s.alertId?.trim().isNotEmpty == true
        ? s.dedupeKey
        : (s.updatedAt ?? s.dedupeKey);
    return await db.insert(
        'alerts',
        {
          'updated_at': key,
          'alert_id': s.alertId,
          'event': s.event,
          'status': s.status,
          'status_note': s.statusNote,
          'status_updated_at': s.statusUpdatedAt,
          'tp1_notified': s.tp1Notified ? 1 : 0,
          'live_price': s.livePrice,
          'mode': s.mode,
          'decision': s.plan.decision,
          'setup_name': s.plan.setupName,
          'entry_ref': s.plan.entryRef,
          'sl': s.plan.sl,
          'tp1': s.plan.tp1,
          'tp2': s.plan.tp2,
          'bep': s.plan.displayBep,
          'confidence': s.plan.confidence,
          'reason': s.plan.reason,
          'broker_offset_applied': s.plan.brokerOffsetApplied,
          'created_unix': s.updatedAtMs > 0 ? s.updatedAtMs ~/ 1000 : now,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<AlertSignal>> recentAlerts({int limit = 30}) async {
    final db = await _open();
    final rows = await db.query('alerts',
        limit: limit, orderBy: 'created_unix DESC');
    return rows.map(_alertFromRow).toList(growable: false);
  }

  AlertSignal _alertFromRow(Map<String, dynamic> r) {
    final decision = (r['decision'] as String?) ?? 'WAIT';
    final rawUpdated = r['status_updated_at'] as String? ??
        r['updated_at'] as String?;
    return AlertSignal(
      alertId: r['alert_id'] as String?,
      event: r['event'] as String?,
      status: r['status'] as String?,
      statusNote: r['status_note'] as String?,
      statusUpdatedAt: r['status_updated_at'] as String?,
      tp1Notified: (r['tp1_notified'] as int? ?? 0) == 1,
      livePrice: toDoubleOrNull(r['live_price']),
      updatedAt: rawUpdated,
      symbol: 'XAUUSD',
      mode: r['mode'] as String?,
      trigger: null,
      provider: null,
      plan: TradePlan(
        decision: decision,
        confidence: toDoubleOrNull(r['confidence']),
        setupName: r['setup_name'] as String?,
        entryZoneMin: toDoubleOrNull(r['entry_ref']),
        entryZoneMax: toDoubleOrNull(r['entry_ref']),
        entryRef: toDoubleOrNull(r['entry_ref']),
        sl: toDoubleOrNull(r['sl']),
        tp1: toDoubleOrNull(r['tp1']),
        tp2: toDoubleOrNull(r['tp2']),
        slDistUsd: null,
        rrTp1: null,
        rrTp2: null,
        bepTrigger: toDoubleOrNull(r['bep']),
        trailingRule: null,
        invalidation: null,
        reason: r['reason'] as String?,
        oandaEntryRef: toDoubleOrNull(r['entry_ref']),
        brokerOffsetApplied: toDoubleOrNull(r['broker_offset_applied']),
        lotCalc: null,
        gateOverrides: const [],
      ),
      supports: const [],
      resistances: const [],
    );
  }

  Future<void> clearAlerts() async {
    final db = await _open();
    await db.delete('alerts');
  }

  // ---------- chart_drawings ----------

  Future<int> addDrawing(ChartDrawing d) async {
    final db = await _open();
    return await db.insert('chart_drawings', d.toRow());
  }

  Future<List<ChartDrawing>> drawingsForTf(String tf) async {
    final db = await _open();
    final rows =
        await db.query('chart_drawings', where: 'tf = ?', whereArgs: [tf]);
    return rows.map(ChartDrawing.fromRow).toList(growable: false);
  }

  Future<int> deleteDrawing(int id) async {
    final db = await _open();
    return await db.delete('chart_drawings',
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearDrawingsForTf(String tf) async {
    final db = await _open();
    await db.delete('chart_drawings', where: 'tf = ?', whereArgs: [tf]);
  }

  Future<void> deleteAllDrawings() async {
    final db = await _open();
    await db.delete('chart_drawings');
  }

  // ---------- journal ----------

  Future<int> addJournal(JournalEntry e) async {
    final db = await _open();
    return await db.insert('journal_entries', e.toRow());
  }

  Future<int> updateJournal(JournalEntry e) async {
    final db = await _open();
    return await db.update('journal_entries', e.toRow(),
        where: 'id = ?', whereArgs: [e.id]);
  }

  Future<List<JournalEntry>> journal({int limit = 200}) async {
    final db = await _open();
    final rows = await db.query('journal_entries',
        limit: limit, orderBy: 'created_unix DESC');
    return rows.map(JournalEntry.fromRow).toList(growable: false);
  }

  Future<int> deleteJournal(int id) async {
    final db = await _open();
    return await db.delete('journal_entries',
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearJournal() async {
    final db = await _open();
    await db.delete('journal_entries');
  }

  // ---------- wipe ----------

  Future<void> resetAll() async {
    final db = await _open();
    await db.delete('alerts');
    await db.delete('chart_drawings');
    await db.delete('journal_entries');
  }

  // ---------- JSON backup ----------

  Future<String> journalBackupJson() async {
    final list = await journal();
    return jsonEncode(list.map((e) => e.toRow()).toList());
  }
}
