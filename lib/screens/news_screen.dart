import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/settings_controller.dart';
import '../services/api_client.dart';

/// Halaman News: kalender berita USD mendatang + analisis AI server tentang
/// arah dampaknya ke XAUUSD (bias, skenario, dan level yang perlu dijaga).
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  final _api = ApiClient();
  Map<String, dynamic>? _upcoming;
  Map<String, dynamic>? _analysis;
  bool _loading = true;
  bool _analyzing = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _api.dispose();
    super.dispose();
  }

  String get _quantUrl => context.read<SettingsController>().settings.quantUrl;

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final up = await _api.newsUpcoming(_quantUrl);
      if (!mounted) return;
      setState(() {
        _upcoming = up;
        _error = null;
        _loading = false;
      });
      unawaited(_loadAnalysis());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat berita dari server. Periksa koneksi lalu tarik untuk memuat ulang.';
        _loading = false;
      });
    }
  }

  Future<void> _loadAnalysis() async {
    if (_analyzing) return;
    setState(() => _analyzing = true);
    try {
      final a = await _api.newsAnalysis(_quantUrl);
      if (!mounted) return;
      setState(() => _analysis = a);
    } catch (_) {
      // Analisis AI opsional; daftar berita tetap ditampilkan.
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  int _confPct(dynamic v) {
    final c = num.tryParse('$v') ?? 0;
    return (c <= 1 ? c * 100 : c).round();
  }

  Color _impactColor(String impact) {
    switch (impact.toUpperCase()) {
      case 'HIGH':
      case 'RED':
        return kBear;
      case 'MEDIUM':
      case 'ORANGE':
        return kWarning;
      default:
        return kMuted;
    }
  }

  String _countdown(num? inMin) {
    if (inMin == null) return '';
    final m = inMin.round();
    if (m < 0) return '${-m} mnt lalu';
    if (m < 60) return '$m mnt lagi';
    if (m < 1440) return '${m ~/ 60}j ${m % 60}m lagi';
    return '${m ~/ 1440} hari lagi';
  }

  @override
  Widget build(BuildContext context) {
    final events = ((_upcoming?['events'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final analysis = _analysis?['analysis'] is Map
        ? Map<String, dynamic>.from(_analysis!['analysis'] as Map)
        : null;
    final bias = (analysis?['bias'] ?? '').toString().toUpperCase();

    return Scaffold(
      backgroundColor: kAppBg,
      appBar: AppBar(
        backgroundColor: kNavBg,
        elevation: 0,
        title: const Text('News & Dampak ke Emas',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: () => _load(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: [
            // Kartu analisis AI
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: kBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.psychology_outlined,
                          size: 18, color: kAccent),
                      const SizedBox(width: 8),
                      const Text('Analisis AI — Arah Dampak Berita',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (_analyzing)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (analysis == null)
                    Text(
                      _analyzing
                          ? 'AI sedang membaca kalender berita dan struktur harga…'
                          : 'Analisis belum tersedia. Tarik untuk memuat ulang.',
                      style: const TextStyle(color: kMuted, fontSize: 12.5),
                    )
                  else ...[
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (bias == 'BUY'
                                    ? kBull
                                    : bias == 'SELL'
                                        ? kBear
                                        : kWarning)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            bias.isEmpty ? 'WAIT' : 'Bias $bias',
                            style: TextStyle(
                              color: bias == 'BUY'
                                  ? kBull
                                  : bias == 'SELL'
                                      ? kBear
                                      : kWarning,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (analysis['confidence'] != null)
                          Text(
                            'Keyakinan ${_confPct(analysis['confidence'])}%',
                            style: const TextStyle(
                                color: kTextSecondary, fontSize: 12),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('${analysis['summary'] ?? ''}',
                        style: const TextStyle(
                            color: kTextPrimary, fontSize: 13, height: 1.45)),
                    if ((analysis['scenario_up'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('Skenario naik: ${analysis['scenario_up']}',
                          style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 12.5,
                              height: 1.4)),
                    ],
                    if ((analysis['scenario_down'] ?? '')
                        .toString()
                        .isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Skenario turun: ${analysis['scenario_down']}',
                          style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 12.5,
                              height: 1.4)),
                    ],
                    if ((analysis['watch'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('Yang dijaga: ${analysis['watch']}',
                          style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 12.5,
                              height: 1.4)),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Analisis AI bersifat probabilitas, bukan kepastian. Tetap tunggu konfirmasi struktur harga sebelum entry.',
                      style: TextStyle(color: kMuted, fontSize: 10.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Berita USD Mendatang',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
              'Waktu WIB. Berita High biasanya menggerakkan emas paling keras — hindari entry beberapa menit sebelum rilis.',
              style: TextStyle(color: kMuted, fontSize: 11.5, height: 1.35),
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: Text(_error!,
                    style: const TextStyle(color: kWarning, fontSize: 12.5)),
              )
            else if (events.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 32),
                child: Text(
                  'Tidak ada berita USD berdampak medium/tinggi dalam 7 hari ke depan menurut kalender server.',
                  style: TextStyle(color: kMuted, fontSize: 12.5),
                ),
              )
            else
              for (final e in events)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(top: 5),
                        decoration: BoxDecoration(
                          color: _impactColor('${e['impact'] ?? ''}'),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${e['title'] ?? 'Berita USD'}',
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    height: 1.3)),
                            const SizedBox(height: 3),
                            Text(
                              '${e['wib'] ?? ''} • ${_countdown(e['in_min'] as num?)}'
                              '${(e['forecast'] ?? '').toString().isNotEmpty ? ' • Forecast ${e['forecast']}' : ''}'
                              '${(e['previous'] ?? '').toString().isNotEmpty ? ' • Sebelumnya ${e['previous']}' : ''}',
                              style: const TextStyle(
                                  color: kTextSecondary, fontSize: 11.5),
                            ),
                            if ((e['gold_note'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text('${e['gold_note']}',
                                  style: const TextStyle(
                                      color: kMuted, fontSize: 11.5, height: 1.35)),
                            ],
                          ],
                        ),
                      ),
                      Text('${e['impact'] ?? ''}'.toUpperCase(),
                          style: TextStyle(
                              color: _impactColor('${e['impact'] ?? ''}'),
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
