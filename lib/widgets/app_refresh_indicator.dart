import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Standard pull-to-refresh across all tabs.
///
/// Uses the fintech dark palette so the indicator reads cleanly:
///   color         -> #3B82F6 (primary blue)
///   backgroundColor -> #1A222E (elevated surface)
///   strokeWidth   -> 2.5
///   displacement  -> 36
class AppRefreshIndicator extends StatelessWidget {
  final Widget child;
  final Future<void> Function() onRefresh;

  const AppRefreshIndicator({
    super.key,
    required this.child,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kPrimary,
      backgroundColor: kElevated,
      strokeWidth: 2.5,
      displacement: 36,
      onRefresh: onRefresh,
      child: child,
    );
  }
}
