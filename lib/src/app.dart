library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:local_auth/local_auth.dart';

import 'controller.dart';
import 'l10n.dart';
import 'models.dart';
import 'ui/add_transaction.dart';
import 'ui/budget_screen.dart';
import 'ui/home_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/reports_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/theme.dart';
import 'ui/transactions_screen.dart';

final controllerProvider = ChangeNotifierProvider<AppController>(
  (ref) => throw UnimplementedError('overridden in main'),
);

class SarftiApp extends ConsumerStatefulWidget {
  const SarftiApp({super.key});
  @override
  ConsumerState<SarftiApp> createState() => _SarftiAppState();
}

class _SarftiAppState extends ConsumerState<SarftiApp>
    with WidgetsBindingObserver {
  bool _unlocked = false;
  int _tab = 0;
  final _localAuth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Relock when the app leaves the foreground.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_unlocked) setState(() => _unlocked = false);
    }
  }

  Future<bool> _biometric(AppStrings strings) async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      return await _localAuth.authenticate(
        localizedReason: strings.t('app_lock'),
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(controllerProvider);
    final deviceArabic =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar';
    final strings = controller.stringsFor(deviceArabic);
    final themeMode = switch (controller.settings.themeChoice) {
      ThemeChoice.auto => ThemeMode.system,
      ThemeChoice.light => ThemeMode.light,
      ThemeChoice.dark => ThemeMode.dark,
    };

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: strings.appName,
      debugShowCheckedModeBanner: false,
      theme: sarftiTheme(Brightness.light),
      darkTheme: sarftiTheme(Brightness.dark),
      themeMode: themeMode,
      locale: Locale(strings.arabic ? 'ar' : 'en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: strings.arabic ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: _home(context, controller, strings),
    );
  }

  Widget _home(
    BuildContext context,
    AppController controller,
    AppStrings strings,
  ) {
    if (!controller.loaded) {
      return const Scaffold(
        body: AppBackground(child: Center(child: CircularProgressIndicator())),
      );
    }
    if (controller.loadError != null) {
      // Corrupted / future-schema store: fail closed with a recovery
      // choice instead of crash-looping or silently overwriting data.
      return Scaffold(
        body: AppBackground(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    strings.t('load_error_title'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    strings.t('load_error_body'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => controller.load(),
                    child: Text(strings.t('load_error_retry')),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => controller.startFreshAfterLoadError(),
                    child: Text(strings.t('load_error_fresh')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (!controller.settings.onboarded) {
      return OnboardingScreen(controller: controller, strings: strings);
    }
    if (controller.settings.lockEnabled && !_unlocked) {
      return LockScreen(
        controller: controller,
        strings: strings,
        onUnlocked: () => setState(() => _unlocked = true),
        onBiometric: () => _biometric(strings),
      );
    }

    final screens = [
      HomeScreen(
        controller: controller,
        strings: strings,
        onOpenSettings: () => _openSettings(controller, strings),
        onSeeAllTransactions: () => setState(() => _tab = 1),
      ),
      TransactionsScreen(controller: controller, strings: strings),
      BudgetScreen(controller: controller, strings: strings),
      ReportsScreen(controller: controller, strings: strings),
    ];

    return Scaffold(
      extendBody: true,
      body: AppBackground(
        child: SafeArea(
          bottom: false,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.025),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(key: ValueKey(_tab), child: screens[_tab]),
          ),
        ),
      ),
      bottomNavigationBar: Builder(
        builder: (context) => GlassBottomBar(
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
          onAdd: () => showAddTransaction(context, controller, strings),
          addLabel: strings.t('add'),
          items: [
            (Icons.home_rounded, strings.t('nav_home')),
            (Icons.receipt_long_rounded, strings.t('nav_transactions')),
            (Icons.pie_chart_rounded, strings.t('nav_budget')),
            (Icons.bar_chart_rounded, strings.t('nav_reports')),
          ],
        ),
      ),
    );
  }

  void _openSettings(AppController controller, AppStrings strings) {
    // Settings needs a Navigator context; use the root navigator via
    // the first frame's context stored by MaterialApp.
    final navigator = _navigatorKey.currentState;
    navigator?.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            SettingsScreen(controller: controller, strings: strings),
      ),
    );
  }
}

final _navigatorKey = GlobalKey<NavigatorState>();
