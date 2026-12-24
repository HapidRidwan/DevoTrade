import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../providers/settings_controller.dart';

/// Full-screen PIN lock shown before the shell is unlocked.
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key});

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final _pinCtrl = TextEditingController();
  final _focus = FocusNode();
  String? _err;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_focus);
    });
  }

  Future<void> _submit() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4) {
      setState(() => _err = 'PIN minimal 4 digit');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    // PIN verification is handled by SettingsController.unlockPin.
    // This widget simply reports the entered PIN via the controller.
    final sc = context.read<SettingsController>();
    final ok = await sc.unlockPin(pin);
    if (!mounted) return;
    if (ok) {
      // Unlocked — the parent HomeShell will re-build and show the tabs.
    } else {
      setState(() {
        _busy = false;
        _err = 'PIN salah. Coba lagi.';
      });
      _pinCtrl.clear();
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAppBg,
      body: Center(
        child: Container(
          width: 280,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: kSurface,
            border: Border.all(color: kBorder, width: 1),
            borderRadius: BorderRadius.circular(kRadius),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('DevoTrade',
                  style: TextStyle(
                      color: kTextPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Masukkan PIN untuk membuka akses',
                  style: TextStyle(color: kTextSecondary, fontSize: 12)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _pinCtrl,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                obscuringCharacter: '•',
                style: const TextStyle(
                    color: kTextPrimary, fontSize: 18, letterSpacing: 6),
                maxLength: 6,
                decoration: InputDecoration(
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusSm),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusSm),
                    borderSide: const BorderSide(color: kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusSm),
                    borderSide: const BorderSide(color: kInfo),
                  ),
                ),
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_err != null) ...[
                const SizedBox(height: 8),
                Text(_err!,
                    style:
                        const TextStyle(color: kBear, fontSize: 12, height: 1.4)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kElevated,
                    foregroundColor: kTextPrimary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(kRadiusSm)),
                  ),
                  child:
                      const Text('Buka', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
