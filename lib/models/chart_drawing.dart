import '../core/formatters.dart';

/// Manual chart drawings stored in SQLite, one row each.
class ChartDrawing {
  final int id;
  final String tf; // 1m/5m/15m/1h/4h
  final String type; // hline | trendline | box
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final int createdUnix;

  const ChartDrawing({
    required this.id,
    required this.tf,
    required this.type,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.createdUnix,
  });

  Map<String, dynamic> toRow() => {
        'tf': tf,
        'type': type,
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        'created_unix': createdUnix,
      };

  factory ChartDrawing.fromRow(Map<String, dynamic> r) => ChartDrawing(
        id: (toDoubleOrNull(r['id']) ?? 0).round(),
        tf: r['tf'] as String,
        type: r['type'] as String,
        x1: toDoubleOrNull(r['x1']) ?? 0,
        y1: toDoubleOrNull(r['y1']) ?? 0,
        x2: toDoubleOrNull(r['x2']) ?? 0,
        y2: toDoubleOrNull(r['y2']) ?? 0,
        createdUnix: (toDoubleOrNull(r['created_unix']) ?? 0).round(),
      );
}
