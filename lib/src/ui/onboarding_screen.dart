library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../money.dart';
import 'common.dart';
import 'theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
    required this.strings,
  });
  final AppController controller;
  final AppStrings strings;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;
  String _currencyCode = 'EGP';
  int _payday = 1;
  final Map<String, TextEditingController> _balances = {};

  @override
  void initState() {
    super.initState();
    for (final account in widget.controller.data.accounts) {
      _balances[account.id] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in _balances.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _finish() async {
    final currency = currencyByCode(_currencyCode);
    final opening = <String, int>{};
    for (final entry in _balances.entries) {
      opening[entry.key] = parseAmountToMinor(entry.value.text, currency) ?? 0;
    }
    await widget.controller.completeOnboarding(
      currencyCode: _currencyCode,
      paydayDay: _payday,
      openingBalances: opening,
      strings: widget.strings,
    );
    await widget.controller.reminders.requestPermission();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand mark echo: coin over pocket curve, drawn simply.
                Center(
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [SarftiColors.green, SarftiColors.deepGreen],
                      ),
                    ),
                    child: const Icon(
                      Icons.savings_rounded,
                      color: SarftiColors.amber,
                      size: 46,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  s.t('onb_welcome_title'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  s.t('onb_welcome_body'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _step ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: i == _step
                              ? SarftiColors.green
                              : SarftiColors.green.withValues(alpha: 0.25),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0.06, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: switch (_step) {
                      0 => _currencyStep(context),
                      1 => _paydayStep(context),
                      _ => _accountsStep(context),
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_step > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(() => _step--),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 56),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          child: Text(s.t('back')),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: PrimaryButton(
                        label: _step == 2 ? s.t('onb_finish') : s.t('next'),
                        icon: _step == 2
                            ? Icons.rocket_launch_rounded
                            : Icons.arrow_forward_rounded,
                        onPressed: () {
                          if (_step < 2) {
                            setState(() => _step++);
                          } else {
                            _finish();
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _currencyStep(BuildContext context) {
    final s = widget.strings;
    return ListView(
      key: const ValueKey('currency'),
      physics: const BouncingScrollPhysics(),
      children: [
        Text(
          s.t('onb_currency'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final currency in kCurrencies)
              ChoiceChip(
                label: Text(
                  '${currency.name(s.arabic)} (${currency.symbol(s.arabic)})',
                ),
                selected: _currencyCode == currency.code,
                onSelected: (_) =>
                    setState(() => _currencyCode = currency.code),
                selectedColor: SarftiColors.green.withValues(alpha: 0.18),
                labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
      ],
    );
  }

  Widget _paydayStep(BuildContext context) {
    final s = widget.strings;
    return ListView(
      key: const ValueKey('payday'),
      physics: const BouncingScrollPhysics(),
      children: [
        Text(s.t('onb_payday'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          s.t('onb_payday_hint'),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var day = 1; day <= 31; day++)
              ChoiceChip(
                label: Text('$day'),
                selected: _payday == day,
                onSelected: (_) => setState(() => _payday = day),
                selectedColor: SarftiColors.green.withValues(alpha: 0.18),
                labelStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
          ],
        ),
      ],
    );
  }

  Widget _accountsStep(BuildContext context) {
    final s = widget.strings;
    final currency = currencyByCode(_currencyCode);
    return ListView(
      key: const ValueKey('accounts'),
      physics: const BouncingScrollPhysics(),
      children: [
        Text(
          s.t('onb_accounts'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          s.t('onb_accounts_hint'),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (final account in widget.controller.data.accounts) ...[
          AppCard(
            child: Row(
              children: [
                IconAvatar(icon: account.icon, colorValue: account.colorValue),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s.displayName(account.name, account.nameKey),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: AmountField(
                    controller: _balances[account.id]!,
                    label: s.t('onb_opening_balance'),
                    suffix: currency.symbol(s.arabic),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// PIN pad lock screen. Biometric attempt is injected by the app shell.
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.controller,
    required this.strings,
    required this.onUnlocked,
    this.onBiometric,
  });

  final AppController controller;
  final AppStrings strings;
  final VoidCallback onUnlocked;
  final Future<bool> Function()? onBiometric;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _pin = '';
  String? _error;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller.settings.biometricEnabled &&
        widget.onBiometric != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  Future<void> _tryBiometric() async {
    final ok = await widget.onBiometric?.call() ?? false;
    if (ok && mounted) widget.onUnlocked();
  }

  Future<void> _digit(String digit) async {
    if (_checking || _pin.length >= 8) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length >= 4) {
      _checking = true;
      final ok = await widget.controller.verifyPinCode(_pin);
      _checking = false;
      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
      } else if (_pin.length >= 8) {
        setState(() {
          _error = widget.strings.t('pin_wrong');
          _pin = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: const LinearGradient(
                      colors: [SarftiColors.green, SarftiColors.deepGreen],
                    ),
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: SarftiColors.amber,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  s.appName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(s.t('enter_pin')),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 8; i++)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 13,
                        height: 13,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pin.length
                              ? SarftiColors.green
                              : SarftiColors.green.withValues(alpha: 0.2),
                        ),
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: SarftiColors.danger),
                  ),
                ],
                const Spacer(),
                for (final row in const [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                  ['', '0', '⌫'],
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final key in row)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: key.isEmpty
                                ? const SizedBox(width: 72, height: 64)
                                : PressScale(
                                    onTap: () {
                                      if (key == '⌫') {
                                        setState(() {
                                          if (_pin.isNotEmpty) {
                                            _pin = _pin.substring(
                                              0,
                                              _pin.length - 1,
                                            );
                                          }
                                        });
                                      } else {
                                        _digit(key);
                                      }
                                    },
                                    semanticLabel: key,
                                    child: GlassSurface(
                                      borderRadius: 999,
                                      child: SizedBox(
                                        width: 72,
                                        height: 64,
                                        child: Center(
                                          child: key == '⌫'
                                              ? const Icon(
                                                  Icons.backspace_outlined,
                                                )
                                              : Text(
                                                  key,
                                                  style: const TextStyle(
                                                    fontSize: 24,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                if (widget.controller.settings.biometricEnabled &&
                    widget.onBiometric != null)
                  TextButton.icon(
                    onPressed: _tryBiometric,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text(s.t('use_biometric')),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
