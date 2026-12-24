import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/trade_plan.dart';
import '../services/lot_calculator.dart';

/// Dense, cleanly formatted signal card. Supports a collapsible 1-row summary
/// mode (used on the Terminal screen so the candlestick chart gets maximum
/// vertical space) and an expanded view (used on the Sinyal tab).
class SignalCard extends StatefulWidget {
  final String mode; // scalping / intraday
  final TradePlan plan;
  final String? status; // ACTIVE | TP1_HIT | TP2_HIT | SL_HIT | EXPIRED
  final String? statusNote;
  final double brokerOffset;
  final double balance;
  final double riskPct;
  final int leverage;
  final String? provider;
  final void Function(String text) onCopy;
  final VoidCallback onDraw;
  final VoidCallback onJournal;
  final String? analyzingMsg;
  final bool collapsible;
  final bool initiallyExpanded;

  const SignalCard({
    super.key,
    required this.mode,
    required this.plan,
    this.status,
    this.statusNote,
    required this.brokerOffset,
    required this.balance,
    required this.riskPct,
    required this.leverage,
    this.provider,
    required this.onCopy,
    required this.onDraw,
    required this.onJournal,
    this.analyzingMsg,
    this.collapsible = false,
    this.initiallyExpanded = true,
  });

  @override
  State<SignalCard> createState() => _SignalCardState();
}

class _SignalCardState extends State<SignalCard> {
  late bool _expanded = widget.collapsible ? widget.initiallyExpanded : true;

  String get _statusLabel {
    switch ((widget.status ?? '').toUpperCase()) {
      case 'TP1_HIT':
        return 'TP1 HIT';
      case 'TP1_CLOSED':
        return 'TP1 CLOSED';
      case 'TP2_HIT':
        return 'TP2 HIT';
      case 'TP2_CLOSED':
        return 'TP2 CLOSED';
      case 'BEP_HIT':
        return 'BEP HIT';
      case 'SUPERSEDED':
      case 'DIGANTI':
        return 'DIGANTI';
      case 'SL_HIT':
        return 'SL HIT';
      case 'EXPIRED':
        return 'EXPIRED';
      case 'ACTIVE':
      default:
        return 'ACTIVE';
    }
  }

  Color get _statusColor {
    switch ((widget.status ?? '').toUpperCase()) {
      case 'TP1_HIT':
      case 'TP1_CLOSED':
      case 'TP2_HIT':
      case 'TP2_CLOSED':
        return kBull;
      case 'SL_HIT':
        return kBear;
      case 'BEP_HIT':
      case 'EXPIRED':
        return kAmber;
      case 'SUPERSEDED':
      case 'DIGANTI':
        return kMuted;
      case 'ACTIVE':
      default:
        return kInfo;
    }
  }

  /// Strips contradictory LLM R:R claims when local `rr_tp1` / `rr_tp2`
  /// differs meaningfully so the user never sees conflicting ratios.
  String _sanitizeReason(String raw, TradePlan p) {
    final rr1 = p.effectiveRrTp1;
    final rr2 = p.effectiveRrTp2;
    if (rr1 == null && rr2 == null) return raw;
    final pattern = RegExp(
      r'(?:r\s*[:/]\s*r\s*(?:1\s*[:/]\s*)?(\d+(?:\.\d+)?)|\b1\s*:\s*(\d+(?:\.\d+)?)\b)',
      caseSensitive: false,
    );
    var conflict = false;
    for (final m in pattern.allMatches(raw)) {
      final numStr = m.group(1) ?? m.group(2);
      final val = double.tryParse(numStr ?? '');
      if (val == null) continue;
      final near1 = rr1 != null && (val - rr1).abs() <= 0.35;
      final near2 = rr2 != null && (val - rr2).abs() <= 0.35;
      if (!near1 && !near2) {
        conflict = true;
        break;
      }
    }
    if (!conflict) return raw;
    return raw
        .replaceAll(RegExp(r'[^.,;\n]*\b(?:r\s*[:/]\s*r|1\s*:\s*\d+(?:\.\d+)?)[^.,;\n]*[.,;]?\s*',
            caseSensitive: false), '')
        .trim();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    if (p.isWait || p.entryRef == null) {
      return _waitCard();
    }

    final calc = LotCalculator(
      balance: widget.balance,
      riskPct: widget.riskPct,
      leverage: widget.leverage,
      entry: p.entryRef!,
      sl: p.sl ?? p.entryRef!,
      tp1: p.tp1,
      brokerOffset: widget.brokerOffset,
    );

    String off(double? v) => v == null ? '—' : (v + widget.brokerOffset).toStringAsFixed(2);
    final decisionColor = p.isBuy ? kBull : (p.isSell ? kBear : kAmber);
    final decisionText = p.decision ?? 'WAIT';
    final setupLabel = p.setupName ??
        (widget.mode == 'intraday' ? 'INTRADAY' : 'SCALP');
    final entryShort = off(p.entryRef!);
    final slDist = p.effectiveSlDistUsd;
    final rr1 = p.effectiveRrTp1;
    final rr2 = p.effectiveRrTp2;
    final sanitizedReason =
        p.reason != null ? _sanitizeReason(p.reason!, p) : null;

    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        borderRadius: BorderRadius.circular(kRadiusSm),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ---- Compact 1-row header (always visible, tappable when collapsible) ----
            InkWell(
              borderRadius: BorderRadius.circular(kRadius),
              onTap: widget.collapsible
                  ? () => setState(() => _expanded = !_expanded)
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: _expanded ? 9 : 8,
                ),
                child: Row(
                  children: [
                    _pill(decisionText, decisionColor, fontSize: 10.5),
                    const SizedBox(width: 5),
                    _pill(_statusLabel, _statusColor, fontSize: 9.0),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        setupLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kTextPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (p.confidence != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${(p.confidence! * 100).round()}%',
                        style: const TextStyle(
                          color: kInfo,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ],
                    if (!_expanded) ...[
                      const SizedBox(width: 7),
                      Text(
                        'E $entryShort',
                        style: const TextStyle(
                          color: kTextSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFeatures: kTabularFigures,
                        ),
                      ),
                    ],
                    if (widget.collapsible) ...[
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        duration: const Duration(milliseconds: 180),
                        turns: _expanded ? 0.5 : 0.0,
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: kMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (widget.analyzingMsg != null && !_expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: kInfo,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        widget.analyzingMsg!,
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

            // ---- Expanded body ----
            if (_expanded)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: widget.collapsible
                      ? MediaQuery.sizeOf(context).height * 0.36
                      : double.infinity,
                ),
                child: SingleChildScrollView(
                  physics: widget.collapsible
                      ? null
                      : const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Divider(height: 1, color: kBorder),
                      const SizedBox(height: 8),

                      // Clean 2-column x 3-row metric grid (never clips on 360px phones)
                      _metricsRow(
                        'Entry Zone',
                        '${off(p.entryZoneMin ?? p.entryRef!)} – ${off(p.entryZoneMax ?? p.entryRef!)}',
                        null,
                        'SL',
                        '${off(p.sl)}${slDist != null ? ' (-${usd2(slDist)})' : ''}',
                        kBear,
                      ),
                      const SizedBox(height: 6),
                      _metricsRow(
                        'TP1${rr1 != null ? ' (${rr1.toStringAsFixed(1)}R)' : ''}',
                        off(p.tp1),
                        kBull,
                        'TP2${rr2 != null ? ' (${rr2.toStringAsFixed(1)}R)' : ''}',
                        off(p.tp2),
                        kBull,
                      ),
                      const SizedBox(height: 6),
                      _metricsRow(
                        'BEP (+1R)',
                        off(p.displayBep),
                        kAmber,
                        'Lot Saran',
                        (p.lotCalc?.suggestedLot ?? calc.safeLot).toStringAsFixed(2),
                        kTextPrimary,
                      ),

                      if (widget.statusNote != null &&
                          widget.statusNote!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: _statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _statusColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            widget.statusNote!,
                            style: TextStyle(
                              color: _statusColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],

                      // Risk warnings
                      if (calc.belowMinLot) ...[
                        const SizedBox(height: 6),
                        _warningBox(
                          calc.lotCalc().note ??
                              'Raw lot < 0.01 — jangan paksa entry.',
                          kAmber,
                        ),
                      ],
                      if (calc.marginExceedsBalance) ...[
                        const SizedBox(height: 6),
                        _warningBox(
                          'Margin ${price2(calc.requiredMargin)} > balance ${price2(widget.balance)} pada ${widget.leverage}:1.',
                          kBear,
                        ),
                      ],

                      const SizedBox(height: 8),
                      if (p.invalidation != null &&
                          p.invalidation!.trim().isNotEmpty)
                        _oneLine('Invalidasi', p.invalidation!),
                      if (sanitizedReason != null &&
                          sanitizedReason.trim().isNotEmpty)
                        _oneLine('Alasan', sanitizedReason),
                      const SizedBox(height: 8),

                      // Action buttons
                      Row(
                        children: [
                          _actionBtn(
                            'Copy MT4/MT5',
                            Icons.copy_rounded,
                            () => widget.onCopy(
                              p.brokerCopyTextLocal(
                                  widget.brokerOffset, calc.safeLot),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _actionBtn('Draw', Icons.brush_outlined, widget.onDraw),
                          const SizedBox(width: 6),
                          _actionBtn(
                              'Jurnal', Icons.bookmark_outline, widget.onJournal),
                        ],
                      ),
                      if (widget.analyzingMsg != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: kInfo,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.analyzingMsg!,
                                style: const TextStyle(
                                  color: kTextSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _waitCard() {
    final p = widget.plan;
    final rawTitle = (p.setupName ?? '').trim();
    final title = rawTitle.isEmpty ||
            rawTitle.toUpperCase().contains('HARD GATE') ||
            rawTitle.toUpperCase().startsWith('NO TRADE')
        ? 'Belum ada setup — tunggu konfirmasi'
        : rawTitle;
    return Container(
      decoration: BoxDecoration(
        color: kSurface,
        border: Border.all(color: kBorder, width: 1),
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadius),
        onTap: widget.collapsible
            ? () => setState(() => _expanded = !_expanded)
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: kAmber.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'WAIT',
                      style: TextStyle(
                        color: kAmber,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kTextPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.collapsible)
                    AnimatedRotation(
                      duration: const Duration(milliseconds: 180),
                      turns: _expanded ? 0.5 : 0.0,
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: kMuted,
                      ),
                    ),
                ],
              ),
              if (_expanded && p.reason != null && p.reason!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  p.reason!,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kTextSecondary,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color, {double fontSize = 10}) {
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
          letterSpacing: 0.3,
          height: 1.1,
        ),
      ),
    );
  }

  Widget _metricsRow(
    String labelA,
    String valueA,
    Color? colorA,
    String labelB,
    String valueB,
    Color? colorB,
  ) {
    return Row(
      children: [
        Expanded(child: _metricCell(labelA, valueA, colorA)),
        const SizedBox(width: 8),
        Expanded(child: _metricCell(labelB, valueB, colorB)),
      ],
    );
  }

  Widget _metricCell(String label, String value, Color? color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: kElevated.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: color ?? kTextPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _warningBox(String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _oneLine(String label, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Text(
              label,
              style: const TextStyle(
                color: kTextSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: kTextPrimary,
                fontSize: 10.5,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(String label, IconData icon, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSm),
          onTap: onTap,
          child: Center(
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
                      fontSize: 11.5,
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
}
