import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../models/app_settings.dart';
import '../providers/journal_controller.dart';
import '../providers/settings_controller.dart';
import '../providers/terminal_controller.dart';
import '../services/notification_service.dart';
import '../widgets/skeleton_shimmer.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _engineCtrl = TextEditingController();
  final _quantCtrl = TextEditingController();
  final _offsetCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  final _riskCtrl = TextEditingController();

  int _leverage = Cfg.defaultLeverage;
  int _pollSec = Cfg.defaultPollSec;
  bool _hydrated = false;

  Map<String, dynamic>? _testResults;
  bool _testing = false;
  bool _testingNotif = false;

  @override
  void dispose() {
    _engineCtrl.dispose();
    _quantCtrl.dispose();
    _offsetCtrl.dispose();
    _balanceCtrl.dispose();
    _riskCtrl.dispose();
    super.dispose();
  }

  void _hydrateFrom(AppSettings s) {
    _engineCtrl.text = s.engineUrl;
    _quantCtrl.text = s.quantUrl;
    _offsetCtrl.text = s.brokerOffset.toStringAsFixed(2);
    _balanceCtrl.text = s.balance == s.balance.roundToDouble()
        ? s.balance.toStringAsFixed(0)
        : s.balance.toStringAsFixed(2);
    _riskCtrl.text = s.riskPct.toString();
    _leverage = Cfg.leverageOptions.contains(s.leverage)
        ? s.leverage
        : Cfg.defaultLeverage;
    _pollSec = const [1, 2, 3].contains(s.pollSec) ? s.pollSec : 1;
    _hydrated = true;
  }

  double? _parseNum(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final sc = context.read<SettingsController>();
    final prev = sc.settings;
    final next = prev.copyWith(
      engineUrl: _engineCtrl.text.trim(),
      quantUrl: _quantCtrl.text.trim(),
      brokerOffset: _parseNum(_offsetCtrl.text) ?? prev.brokerOffset,
      balance: _parseNum(_balanceCtrl.text) ?? prev.balance,
      riskPct: _parseNum(_riskCtrl.text) ?? prev.riskPct,
      leverage: _leverage,
      pollSec: _pollSec,
    );
    await sc.update(next);
    if (!mounted) return;
    context.read<TerminalController>().applySettings(sc.settings);
    _hydrateFrom(sc.settings);
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pengaturan disimpan & disinkronkan')),
    );
  }

  void _nudgeOffset(double delta) {
    final sc = context.read<SettingsController>();
    final s = sc.settings;
    final v = ((_parseNum(_offsetCtrl.text) ?? s.brokerOffset) + delta);
    final rounded = double.parse(v.toStringAsFixed(2));
    setState(() => _offsetCtrl.text = rounded.toStringAsFixed(2));
    sc.update(s.copyWith(brokerOffset: rounded));
  }

  bool get _usingLocalUrl =>
      SettingsController.isLocalUrl(_engineCtrl.text) ||
      SettingsController.isLocalUrl(_quantCtrl.text);

  Future<void> _testConnections() async {
    if (_testing) return;
    FocusScope.of(context).unfocus();
    setState(() => _testing = true);
    final sc = context.read<SettingsController>();
    final r = await sc.testConnections(
      engineUrl: _engineCtrl.text.trim(),
      quantUrl: _quantCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResults = r;
    });
  }

  Future<void> _testNotification() async {
    if (_testingNotif) return;
    setState(() => _testingNotif = true);
    try {
      final granted = await NotificationService().requestPermission();
      if (!mounted) return;
      if (!granted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 4),
            content: Text(
              'Izin notifikasi ditolak. Aktifkan notifikasi untuk DevoTrade di Pengaturan HP > Aplikasi.',
            ),
          ),
        );
        return;
      }

      await NotificationService().testOrThrow();
      if (!mounted) return;
      context.read<TerminalController>().emitTestBanner();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Notifikasi tes dikirim (banner + notifikasi Android)'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text('Gagal mengirim notifikasi: $e'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _testingNotif = false);
      }
    }
  }

  Future<void> _setPin() async {
    final c = TextEditingController();
    String? pin;
    try {
      pin = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: kElevated,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: kBorder),
          ),
          title: const Text(
            'Set PIN (4–6 digit)',
            style: TextStyle(
              color: kTextPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: TextField(
            controller: c,
            obscureText: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            style: const TextStyle(
              color: kTextPrimary,
              fontSize: 18,
              letterSpacing: 6,
              fontFeatures: kTabularFigures,
            ),
            decoration: _deco(''),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal', style: TextStyle(color: kTextSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text(
                'Simpan',
                style: TextStyle(
                  color: kBull,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    } finally {
      c.dispose();
    }
    if (pin == null || pin.length < 4 || !mounted) {
      if (pin != null && pin.isNotEmpty && pin.length < 4 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PIN minimal 4 digit')),
        );
      }
      return;
    }
    await context.read<SettingsController>().setPin(pin);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kunci PIN lokal diaktifkan')),
    );
  }

  Future<void> _confirmResetAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: kBorder),
        ),
        title: const Text(
          'Reset Semua Data Lokal?',
          style: TextStyle(
            color: kTextPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: const Text(
          'Pengaturan, riwayat sinyal lokal, gambar chart, dan jurnal akan dikembalikan ke awal.',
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
              'Reset',
              style: TextStyle(color: kBear, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final sc = context.read<SettingsController>();
    final journal = context.read<JournalController>();
    await journal.db.resetAll();
    await journal.load();
    await sc.resetDefaults();
    if (!mounted) return;
    _hydrateFrom(sc.settings);
    context.read<TerminalController>().applySettings(sc.settings);
    setState(() => _testResults = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Data lokal direset ke default')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<SettingsController>();
    final s = sc.settings;

    if (sc.loaded && !_hydrated) {
      _hydrateFrom(s);
    }

    return SafeArea(
      bottom: false,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: RefreshIndicator(
          color: const Color(0xFF3B82F6),
          backgroundColor: const Color(0xFF1A222E),
          strokeWidth: 2.5,
          displacement: 36,
          onRefresh: () async {
            HapticFeedback.lightImpact();
            await _testConnections();
            if (mounted) {
              _hydrateFrom(sc.settings);
            }
          },
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: !sc.loaded
                ? _buildSkeleton()
                : ListView(
                    key: const ValueKey('settings_content'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
                    children: [
                    // Backend URLs
                    _section('URL Backend'),
                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _urlField('Engine URL (8006)', _engineCtrl),
                          const SizedBox(height: 10),
                          _urlField('Quant API URL (8005)', _quantCtrl),
                          const SizedBox(height: 8),
                          Text(
                            _usingLocalUrl
                                ? 'Mode lokal terdeteksi: di HP fisik gunakan IP LAN atau `adb reverse` bila memakai 127.0.0.1 / localhost.'
                                : 'Domain HTTPS publik aktif — HP langsung terhubung tanpa adb reverse. Pastikan internet HP aktif dan service server berjalan.',
                            style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 10.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Broker offset
                    _section('Kalibrasi Broker (Offset)'),
                    _card(
                      child: Column(
                        children: [
                          Row(
                            children: [
                              _stepper('-0.10', () => _nudgeOffset(-0.10)),
                              _stepper('-0.05', () => _nudgeOffset(-0.05)),
                              _stepper('+0.05', () => _nudgeOffset(0.05)),
                              _stepper('+0.10', () => _nudgeOffset(0.10)),
                              const Spacer(),
                              SizedBox(
                                width: 78,
                                child: TextField(
                                  controller: _offsetCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: kTextPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: kTabularFigures,
                                  ),
                                  decoration: _deco('Offset'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Contoh: OANDA 3646.03 → Broker ${(3646.03 + s.brokerOffset).toStringAsFixed(2)}',
                            style: const TextStyle(
                              color: kTextSecondary,
                              fontSize: 11,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Trade defaults
                    _section('Default Trade'),
                    _card(
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _numField('Balance (\$)', _balanceCtrl),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _numField('Risk (%)', _riskCtrl),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _dropdownField<int>(
                                  label: 'Leverage',
                                  value: _leverage,
                                  items: Cfg.leverageOptions,
                                  itemLabel: (l) => '1:$l',
                                  onChanged: (v) =>
                                      setState(() => _leverage = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _dropdownField<int>(
                                  label: 'Interval Polling',
                                  value: _pollSec,
                                  items: const [1, 2, 3],
                                  itemLabel: (p) => '${p}s',
                                  onChanged: (v) =>
                                      setState(() => _pollSec = v),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Notifications & background
                    _section('Notifikasi & Latar Belakang'),
                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _toggle(
                            'Notifikasi Sinyal Otomatis',
                            s.notifySignals,
                            () async {
                              final next =
                                  s.copyWith(notifySignals: !s.notifySignals);
                              await sc.update(next);
                              if (next.notifySignals) {
                                await NotificationService()
                                    .requestPermission();
                              }
                              if (mounted) {
                                context
                                    .read<TerminalController>()
                                    .applySettings(next);
                              }
                            },
                          ),
                          Builder(
                            builder: (ctx) {
                              final term = ctx.watch<TerminalController>();
                              if (!s.notifySignals) {
                                return const SizedBox.shrink();
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Divider(height: 1, color: kBorder),
                                  _toggle(
                                    'Hanya Setup Grade A+ / A / B+',
                                    term.onlyHighGradeNotif,
                                    () => term.setNotifFilters(
                                      onlyHighGrade: !term.onlyHighGradeNotif,
                                    ),
                                  ),
                                  const Divider(height: 1, color: kBorder),
                                  _toggle(
                                    'Notif Lifecycle (BEP / TP / SL)',
                                    term.notifyLifecycle,
                                    () => term.setNotifFilters(
                                      lifecycle: !term.notifyLifecycle,
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      'Filter ini menahan grade di bawah B+; sinyal scalping B+ tetap dinotifikasi.',
                                      style: TextStyle(
                                        color: kMuted,
                                        fontSize: 10,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const Divider(height: 1, color: kBorder),
                          _toggle(
                            'Mode Pemantau Latar Belakang',
                            s.backgroundMonitor,
                            () async {
                              final next = s.copyWith(
                                backgroundMonitor: !s.backgroundMonitor,
                              );
                              await sc.update(next);
                              if (next.backgroundMonitor) {
                                await NotificationService()
                                    .requestPermission();
                              }
                              if (mounted) {
                                context
                                    .read<TerminalController>()
                                    .applySettings(next);
                              }
                            },
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Tips: set Baterai DevoTrade ke "Tanpa Batasan" dan aktifkan izin Pop-up / Layar Kunci.',
                            style: TextStyle(
                              color: kMuted,
                              fontSize: 10,
                              height: 1.35,
                            ),
                          ),
                          const Divider(height: 1, color: kBorder),
                          _listActionRow(
                            icon: Icons.notification_important_outlined,
                            title: 'Tes Notifikasi',
                            subtitle: 'Kirim banner & notifikasi tes sekali',
                            trailing: TextButton(
                              onPressed:
                                  _testingNotif ? null : _testNotification,
                              child: _testingNotif
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: kMuted,
                                      ),
                                    )
                                  : const Text(
                                      'Uji',
                                      style: TextStyle(
                                        color: kTextSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Security & data
                    _section('Keamanan & Data'),
                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _listActionRow(
                            icon: s.pinHash == null
                                ? Icons.lock_outline
                                : Icons.lock_open,
                            title: 'Kunci PIN Lokal',
                            subtitle: s.pinHash == null
                                ? 'Belum aktif — ketuk untuk atur PIN 4–6 digit'
                                : 'Aktif — ketuk untuk matikan',
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: kMuted,
                            ),
                            onTap: s.pinHash == null
                                ? _setPin
                                : () async {
                                    await sc.removePin();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Kunci PIN dimatikan'),
                                      ),
                                    );
                                  },
                          ),
                          _listActionRow(
                            icon: Icons.wifi_tethering,
                            title: 'Tes Koneksi Server',
                            subtitle: 'Cek latensi Engine & Quant API',
                            trailing: TextButton(
                              onPressed: _testing ? null : _testConnections,
                              child: _testing
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: kMuted,
                                      ),
                                    )
                                  : const Text(
                                      'Uji',
                                      style: TextStyle(
                                        color: kTextSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          if (_testResults != null) ...[
                            const SizedBox(height: 6),
                            _buildTestResultCard(_testResults!),
                          ],
                          const SizedBox(height: 4),
                          _listActionRow(
                            icon: Icons.file_copy_outlined,
                            title: 'Backup Jurnal',
                            subtitle: 'Salin JSON jurnal ke clipboard',
                            trailing: TextButton(
                              onPressed: () async {
                                final db =
                                    context.read<JournalController>().db;
                                final json = await db.journalBackupJson();
                                await Clipboard.setData(
                                  ClipboardData(text: json),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Backup JSON jurnal disalin ke clipboard',
                                    ),
                                  ),
                                );
                              },
                              child: const Text(
                                'Salin',
                                style: TextStyle(
                                  color: kTextSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          _listActionRow(
                            icon: Icons.delete_forever_outlined,
                            title: 'Reset Data Lokal',
                            subtitle: 'Kembalikan pengaturan, sinyal & jurnal',
                            trailing: TextButton(
                              onPressed: _confirmResetAll,
                              child: const Text(
                                'Reset',
                                style: TextStyle(
                                  color: kBear,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Single primary CTA per screen, not clipped
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        onPressed: _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kPrimary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(kRadiusSm),
                          ),
                        ),
                        child: const Text(
                          'Simpan Semua Pengaturan',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildTestResultCard(Map<String, dynamic> r) {
    final eng = r['engine'] as Map<String, dynamic>;
    final qnt = r['quant'] as Map<String, dynamic>;
    final isLocal = (r['isLocal'] as bool?) ?? false;
    final allOk = (r['ok'] as bool?) ?? false;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: kElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _serviceResultRow('Engine', eng),
          const SizedBox(height: 5),
          _serviceResultRow('Quant API', qnt),
          if (!allOk) ...[
            const SizedBox(height: 7),
            Text(
              isLocal
                  ? 'Mode lokal terdeteksi — di HP fisik gunakan IP LAN atau `adb reverse`.'
                  : 'Domain HTTPS publik aktif — HP langsung terhubung tanpa adb reverse. Pastikan internet HP aktif dan service server berjalan.',
              style: const TextStyle(
                color: kTextSecondary,
                fontSize: 10.2,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _serviceResultRow(String name, Map<String, dynamic> info) {
    final ok = (info['ok'] as bool?) ?? false;
    final code = info['statusCode'] as int?;
    final ms = (info['latencyMs'] as int?) ?? 0;
    final err = info['error'] as String?;

    final slow = ok && ms >= 1500;
    final color = ok ? (slow ? kAmber : kBull) : kBear;
    final detail = ok
        ? 'OK${code != null ? ' (HTTP $code)' : ''} • ${ms}ms'
        : (err ?? 'Gagal');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 11,
                fontFeatures: kTabularFigures,
                height: 1.3,
              ),
              children: [
                TextSpan(
                  text: '$name: ',
                  style: const TextStyle(
                    color: kTextPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text: detail,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSkeleton() {
    return SkeletonShimmer(
      key: const ValueKey('settings_skeleton'),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 108),
        children: const [
          SettingsSectionSkeleton(height: 150),
          SizedBox(height: 12),
          SettingsSectionSkeleton(height: 120),
          SizedBox(height: 12),
          SettingsSectionSkeleton(height: 160),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: child,
    );
  }

  Widget _dropdownField<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) itemLabel,
    required ValueChanged<T> onChanged,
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
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: kElevated.withValues(alpha: 0.45),
            border: Border.all(color: kBorder, width: 1),
            borderRadius: BorderRadius.circular(kRadiusSm),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              dropdownColor: kElevated,
              iconEnabledColor: kTextSecondary,
              items: [
                for (final item in items)
                  DropdownMenuItem(
                    value: item,
                    child: Text(
                      itemLabel(item),
                      style: const TextStyle(
                        color: kTextPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7, top: 2),
      child: Text(
        text,
        style: const TextStyle(
          color: kTextPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _urlField(String label, TextEditingController c) {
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
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: kTextPrimary, fontSize: 12.5),
          decoration: _deco(''),
        ),
      ],
    );
  }

  Widget _numField(String label, TextEditingController c) {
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
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            color: kTextPrimary,
            fontSize: 13,
            fontFeatures: kTabularFigures,
          ),
          decoration: _deco(''),
        ),
      ],
    );
  }

  Widget _toggle(String label, bool value, VoidCallback onTap) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: kTextPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Switch(
          value: value,
          onChanged: (_) => onTap(),
          activeThumbColor: kInfo,
        ),
      ],
    );
  }

  Widget _stepper(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadiusSm),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: kElevated,
            border: Border.all(color: kBorder, width: 1),
            borderRadius: BorderRadius.circular(kRadiusSm),
          ),
          child: Text(
            label,
            style: const TextStyle(
              color: kTextPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFeatures: kTabularFigures,
            ),
          ),
        ),
      ),
    );
  }

  /// Flat, border-free setting row with icon, title, subtitle, and optional
  /// trailing control. Tapping the whole row triggers [onTap] when provided.
  Widget _listActionRow({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final content = Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: kElevated,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: kTextSecondary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: kTextPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kMuted, fontSize: 10),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: content,
      ),
    );
  }

  InputDecoration _deco(String hint) {
    return InputDecoration(
      hintText: hint.isEmpty ? null : hint,
      hintStyle: const TextStyle(color: kMuted, fontSize: 11.5),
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
