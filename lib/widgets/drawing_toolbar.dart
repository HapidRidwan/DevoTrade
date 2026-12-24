import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Toolbar chips for manual drawing tools + undo/clear.
class DrawingToolbar extends StatelessWidget {
  final String? activeTool; // null | 'hline' | 'trendline' | 'box'
  final ValueChanged<String?> onToolChanged;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final bool canUndo;

  const DrawingToolbar({
    super.key,
    required this.activeTool,
    required this.onToolChanged,
    required this.onUndo,
    required this.onClear,
    required this.canUndo,
  });

  static const tools = [
    ('hline', Icons.horizontal_rule, 'H-Line'),
    ('trendline', Icons.trending_up, 'Trend'),
    ('box', Icons.crop, 'Box'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final t in tools)
                      Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: _toolChip(
                          label: t.$3,
                          icon: t.$2,
                          active: activeTool == t.$1,
                          onTap: () =>
                              onToolChanged(activeTool == t.$1 ? null : t.$1),
                        ),
                      ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _toolChip(
                      label: 'Undo',
                      icon: Icons.undo,
                      active: false,
                      onTap: canUndo ? onUndo : () {},
                      disabled: !canUndo,
                    ),
                    const SizedBox(width: 5),
                    _toolChip(
                      label: 'Clear',
                      icon: Icons.delete_outline,
                      active: false,
                      onTap: onClear,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _toolChip({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
    bool disabled = false,
  }) {
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: active ? kTextPrimary.withValues(alpha: 0.10) : kSurface,
          border: Border.all(
            color: active ? kTextSecondary : kBorder,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(kRadiusSm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: active
                  ? kTextPrimary
                  : (disabled ? kMuted : kTextSecondary),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active
                    ? kTextPrimary
                    : (disabled ? kMuted : kTextSecondary),
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
