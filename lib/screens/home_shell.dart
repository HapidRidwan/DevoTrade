import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/settings_controller.dart';
import '../providers/terminal_controller.dart';
import '../screens/alerts_screen.dart';
import '../screens/calculator_journal_screen.dart';
import '../screens/news_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/terminal_screen.dart';
import '../services/notification_service.dart';
import '../widgets/in_app_alert_banner.dart';
import '../widgets/pin_lock_screen.dart';

/// Home shell: bottom nav 4 tabs — Terminal, Sinyal, Kalkulator, Pengaturan.
/// Wraps the active screen with [InAppAlertBannerHost] and wires local
/// notification tap deep-links directly to the Sinyal tab.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    NotificationService().onTapNotification = (_) {
      if (mounted) {
        setState(() => _tab = 1);
      }
    };
  }

  @override
  void dispose() {
    NotificationService().onTapNotification = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final term = context.read<TerminalController>();

    // PIN lock gate
    if (settings.pinEnabled && !settings.pinUnlocked) {
      return const PinLockScreen();
    }

    return InAppAlertBannerHost(
      stream: term.alertBannerStream,
      onTapAlert: () => setState(() => _tab = 1),
      child: Scaffold(
        backgroundColor: kAppBg,
        body: _buildBody(),
        bottomNavigationBar: _bottomBar(),
      ),
    );
  }

  Widget _buildBody() {
    // IndexedStack: state chart/scroll tidak hilang saat pindah tab.
    return IndexedStack(
      index: _tab,
      children: [
        TerminalScreen(
          onOpenSettings: () => setState(() => _tab = 4),
        ),
        AlertsScreen(
          onJumpToTerminal: () => setState(() => _tab = 0),
        ),
        const CalculatorJournalScreen(),
        const NewsScreen(),
        const SettingsScreen(),
      ],
    );
  }

  Widget _bottomBar() {
    const labels = ['Terminal', 'Sinyal', 'Kalkulator', 'News', 'Pengaturan'];
    const icons = [
      Icons.candlestick_chart_outlined,
      Icons.notifications_outlined,
      Icons.calculate_outlined,
      Icons.newspaper_outlined,
      Icons.settings_outlined,
    ];
    const activeIcons = [
      Icons.candlestick_chart,
      Icons.notifications,
      Icons.calculate,
      Icons.newspaper,
      Icons.settings,
    ];
    return Container(
      decoration: const BoxDecoration(
        color: kNavBg,
        border: Border(
          top: BorderSide(color: kBorder, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 54,
          child: Row(
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: _navBtn(i, labels[i], icons[i], activeIcons[i]),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navBtn(int i, String label, IconData icon, IconData activeIcon) {
    final on = _tab == i;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _tab = i),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            on ? activeIcon : icon,
            size: 21,
            color: on ? kAccent : kMuted,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: on ? kTextPrimary : kMuted,
              fontSize: 10,
              fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: 0.1,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
