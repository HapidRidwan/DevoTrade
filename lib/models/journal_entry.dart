import '../core/formatters.dart';

class JournalEntry {
  final int? id;
  final int createdUnix;
  final String side; // BUY / SELL
  final String type; // SCALP / INTRADAY
  final double? entry;
  final double? sl;
  final double? tp;
  final double? lot;
  final String status; // OPEN | WIN | LOSS | BEP
  final double? closePrice;
  final double? pnl;
  final String? note;

  const JournalEntry({
    this.id,
    required this.createdUnix,
    required this.side,
    required this.type,
    this.entry,
    this.sl,
    this.tp,
    this.lot,
    required this.status,
    this.closePrice,
    this.pnl,
    this.note,
  });

  bool get isClosed => status != 'OPEN';

  Map<String, dynamic> toRow() => {
        'created_unix': createdUnix,
        'side': side,
        'type': type,
        'entry': entry,
        'sl': sl,
        'tp': tp,
        'lot': lot,
        'status': status,
        'close_price': closePrice,
        'pnl': pnl,
        'note': note,
      };

  factory JournalEntry.fromRow(Map<String, dynamic> r) => JournalEntry(
        id: toDoubleOrNull(r['id'])?.round(),
        createdUnix: (toDoubleOrNull(r['created_unix']) ?? 0).round(),
        side: r['side'] as String? ?? 'BUY',
        type: r['type'] as String? ?? 'SCALP',
        entry: toDoubleOrNull(r['entry']),
        sl: toDoubleOrNull(r['sl']),
        tp: toDoubleOrNull(r['tp']),
        lot: toDoubleOrNull(r['lot']),
        status: r['status'] as String? ?? 'OPEN',
        closePrice: toDoubleOrNull(r['close_price']),
        pnl: toDoubleOrNull(r['pnl']),
        note: r['note'] as String?,
      );
}
