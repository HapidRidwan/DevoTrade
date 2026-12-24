import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_theme.dart';
import 'providers/journal_controller.dart';
import 'providers/settings_controller.dart';
import 'providers/terminal_controller.dart';
import 'screens/home_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DevotradeApp());
}

class DevotradeApp extends StatelessWidget {
  const DevotradeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsController()..init()),
        ChangeNotifierProvider(create: (_) => JournalController()),
        ChangeNotifierProvider(
          create: (_) => TerminalController(),
          lazy: false,
        ),
      ],
      child: MaterialApp(
        title: 'XAU Terminal',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _BootstrapGate(),
      ),
    );
  }
}

/// Waits for [SettingsController.init] to complete, then syncs the
/// terminal controller's settings and mounts the shell.
class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate();

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  bool _applied = false;

  @override
  Widget build(BuildContext context) {
    final sc = context.watch<SettingsController>();
    if (!sc.loaded) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B0E11),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF3B82F6)),
        ),
      );
    }
    if (!_applied) {
      _applied = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<TerminalController>().applySettings(sc.settings);
        }
      });
    }
    return const HomeShell();
  }
}
