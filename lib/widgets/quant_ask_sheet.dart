import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/chart_overlay.dart';
import '../providers/terminal_controller.dart';

class QuantAskSheet extends StatefulWidget {
  final TerminalController controller;
  final String tf;

  const QuantAskSheet({
    super.key,
    required this.controller,
    required this.tf,
  });

  static Future<QuantAskResponse?> show(
    BuildContext context, {
    required TerminalController controller,
    required String tf,
  }) {
    return showModalBottomSheet<QuantAskResponse>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kSurface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => QuantAskSheet(controller: controller, tf: tf),
    );
  }

  @override
  State<QuantAskSheet> createState() => _QuantAskSheetState();
}

class _QuantAskSheetState extends State<QuantAskSheet> {
  static const List<String> _quickPrompts = [
    'Bias struktur sekarang?',
    'Dimana zona entry terbaik?',
    'Ada liquidity sweep / BOS?',
    'Cek risiko & validasi SL',
  ];

  final TextEditingController _input = TextEditingController();
  bool _loading = false;
  QuantAskResponse? _result;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit([String? preset]) async {
    final q = (preset ?? _input.text).trim();
    if (q.isEmpty || _loading) return;
    if (preset != null) _input.text = preset;

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.controller.askQuant(q, tf: widget.tf);
      if (!mounted) return;
      setState(() {
        _result = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memproses pertanyaan: $e';
        _loading = false;
      });
    }
  }

  Color _biasColor(String bias) {
    switch (bias.toUpperCase()) {
      case 'BUY':
        return kBull;
      case 'SELL':
        return kBear;
      default:
        return kAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bundle = widget.controller.overlayBundleFor(widget.tf);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: kInfo, size: 18),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tanya Quant (SMC)',
                      style: TextStyle(
                        color: kTextPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: kElevated,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: kBorder),
                    ),
                    child: Text(
                      '${widget.tf.toUpperCase()} • ${(bundle?.isLocalFallback ?? true) ? 'Lokal' : 'Server'}',
                      style: const TextStyle(
                        color: kTextSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Jawaban memakai konteks Volume Profile, zona SMC, likuiditas & otomatis ditempel ke chart.',
                style: TextStyle(color: kTextSecondary, fontSize: 11, height: 1.3),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in _quickPrompts)
                    ActionChip(
                      label: Text(
                        p,
                        style: const TextStyle(fontSize: 11, color: kTextPrimary),
                      ),
                      backgroundColor: kElevated,
                      side: const BorderSide(color: kBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      visualDensity: VisualDensity.compact,
                      onPressed: _loading ? null : () => _submit(p),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      enabled: !_loading,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submit(),
                      style: const TextStyle(color: kTextPrimary, fontSize: 12.5),
                      decoration: const InputDecoration(
                        hintText: 'Contoh: Apakah area demand aman untuk BUY?',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 42,
                    width: 44,
                    child: ElevatedButton(
                      onPressed: _loading ? null : () => _submit(),
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: kPrimary,
                        disabledBackgroundColor: kPrimary.withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _loading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: kBear.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: kBear.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: kBear, fontSize: 11.5),
                  ),
                ),
              ],
              if (_result != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: kElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _biasColor(_result!.bias).withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'BIAS: ${_result!.bias}',
                              style: TextStyle(
                                color: _biasColor(_result!.bias),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _result!.provider,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: kMuted, fontSize: 10),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _result!.answer,
                        style: const TextStyle(
                          color: kTextPrimary,
                          fontSize: 12.2,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Row(
                        children: [
                          Icon(Icons.push_pin_outlined, size: 12, color: kInfo),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Anotasi ditempel ke chart. Tutup sheet untuk melihatnya.',
                              style: TextStyle(color: kInfo, fontSize: 10.2),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}