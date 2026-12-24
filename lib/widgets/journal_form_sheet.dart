import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../models/journal_entry.dart';
import '../../providers/journal_controller.dart';

/// Modal form to add/edit a journal trade. Pushed as full-screen route.
class JournalFormSheet extends StatefulWidget {
  final JournalEntry? prefill;
  const JournalFormSheet({super.key, this.prefill});

  @override
  State<JournalFormSheet> createState() => _JournalFormSheetState();
}

class _JournalFormSheetState extends State<JournalFormSheet> {
  late String _side;
  late String _type;
  late final TextEditingController _entry;
  late final TextEditingController _sl;
  late final TextEditingController _tp;
  late final TextEditingController _lot;
  late String _status;
  late final TextEditingController _close;
  late final TextEditingController _pnl;
  late final TextEditingController _note;
  late final JournalEntry? _editing;

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    _editing = p;
    _side = p?.side ?? 'BUY';
    _type = p?.type ?? 'SCALP';
    _status = p?.status ?? 'OPEN';
    _entry = TextEditingController(text: p?.entry?.toStringAsFixed(2));
    _sl = TextEditingController(text: p?.sl?.toStringAsFixed(2));
    _tp = TextEditingController(text: p?.tp?.toStringAsFixed(2));
    _lot = TextEditingController(text: p?.lot?.toStringAsFixed(2));
    _close =
        TextEditingController(text: p?.closePrice?.toStringAsFixed(2));
    _pnl = TextEditingController(text: p?.pnl?.toStringAsFixed(2));
    _note = TextEditingController(text: p?.note ?? '');
  }

  @override
  void dispose() {
    _entry.dispose();
    _sl.dispose();
    _tp.dispose();
    _lot.dispose();
    _close.dispose();
    _pnl.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final journal = context.read<JournalController>();
    final e = JournalEntry(
      id: _editing?.id,
      createdUnix: _editing?.createdUnix ??
          DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000,
      side: _side,
      type: _type,
      entry: double.tryParse(_entry.text),
      sl: double.tryParse(_sl.text),
      tp: double.tryParse(_tp.text),
      lot: double.tryParse(_lot.text),
      status: _status,
      closePrice: double.tryParse(_close.text),
      pnl: double.tryParse(_pnl.text),
      note: _note.text.isEmpty ? null : _note.text,
    );
    if (_editing?.id != null) {
      await journal.update(e);
    } else {
      await journal.add(e);
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAppBg,
      appBar: AppBar(
        backgroundColor: kAppBg,
        elevation: 0,
        title: Text(
          _editing?.id != null ? 'Edit Trade' : 'Tambah Trade',
          style: const TextStyle(
              color: kTextPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Batal',
              style: TextStyle(color: kTextSecondary, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: _save,
            child: const Text(
              'Simpan',
              style: TextStyle(
                  color: kBull,
                  fontSize: 13,
                  fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _row('Sisi', [
            _seg('BUY', _side == 'BUY', () => setState(() => _side = 'BUY')),
            _seg('SELL', _side == 'SELL', () => setState(() => _side = 'SELL')),
          ]),
          const SizedBox(height: 10),
          _row('Jenis', [
            _seg('SCALP', _type == 'SCALP',
                () => setState(() => _type = 'SCALP')),
            _seg('INTRADAY', _type == 'INTRADAY',
                () => setState(() => _type = 'INTRADAY')),
          ]),
          const SizedBox(height: 10),
          _row('Status', [
            for (final s in ['OPEN', 'WIN', 'LOSS', 'BEP'])
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _seg(s, _status == s, () => setState(() => _status = s)),
              ),
          ]),
          const SizedBox(height: 12),
          _f('Entry (\$)', _entry),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _f('SL', _sl)),
              const SizedBox(width: 8),
              Expanded(child: _f('TP', _tp)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _f('Lot', _lot)),
              const SizedBox(width: 8),
              Expanded(child: _f('Close Price', _close)),
            ],
          ),
          const SizedBox(height: 6),
          _f('PnL (\$)', _pnl),
          const SizedBox(height: 6),
          TextField(
            controller: _note,
            maxLines: 2,
            style: const TextStyle(color: kTextPrimary, fontSize: 13),
            decoration: _deco('Catatan / Evaluasi'),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, List<Widget> items) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(label,
                style: const TextStyle(color: kTextSecondary, fontSize: 12)),
          ),
          Expanded(child: Row(children: items)),
        ],
      ),
    );
  }

  Widget _seg(String label, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: on ? kElevated : kSurface,
          border: Border.all(color: on ? kInfo : kBorder, width: 1),
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: on ? kInfo : kTextSecondary,
            fontSize: 12,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _f(String label, TextEditingController c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style:
                const TextStyle(color: kTextSecondary, fontSize: 11)),
        const SizedBox(height: 4),
        TextField(
          controller: c,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
              color: kTextPrimary,
              fontSize: 13,
              fontFeatures: kTabularFigures),
          decoration: _deco(''),
        ),
      ],
    );
  }

  InputDecoration _deco(String label) {
    return InputDecoration(
      labelText: label.isEmpty ? null : label,
      isCollapsed: label.isEmpty,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
        borderSide: const BorderSide(color: kInfo, width: 1),
      ),
    );
  }
}
