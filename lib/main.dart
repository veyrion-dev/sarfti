import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/controller.dart';
import 'src/l10n.dart';
import 'src/notifications.dart';
import 'src/store.dart';

Future<void> main() async {
  // Global safety net (local only — no external crash reporting, per the
  // offline/no-account promise): an unexpected error must surface as a
  // recoverable screen, never silent death or a crash loop.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  ui.PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Sarfti uncaught platform error: $error');
    return true;
  };
  ErrorWidget.builder = (details) => const Material(
    child: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'حصلت مشكلة غير متوقعة. اقفل التطبيق وافتحه تاني.\n'
          'Something unexpected happened. Please restart the app.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );

  await runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      final documents = await getApplicationDocumentsDirectory();
      final reminders = LocalReminderService();
      final controller = AppController(
        store: DataStore(documents),
        reminders: reminders,
      );
      // load() never throws: corrupted/future-schema data lands on the
      // recovery screen via controller.loadError.
      await controller.load();
      // Reconcile reminders from stored intent on every launch. A plugin
      // failure here must never block or crash startup.
      final deviceArabic =
          WidgetsBinding.instance.platformDispatcher.locale.languageCode ==
          'ar';
      final AppStrings strings = controller.stringsFor(deviceArabic);
      if (controller.settings.onboarded && controller.loadError == null) {
        try {
          await reminders.reconcile(controller.data, strings);
        } catch (e) {
          debugPrint('Sarfti reminder reconcile failed: $e');
        }
      }
      runApp(
        ProviderScope(
          overrides: [controllerProvider.overrideWith((ref) => controller)],
          child: const SarftiApp(),
        ),
      );
    },
    (error, stack) {
      debugPrint('Sarfti uncaught zone error: $error');
    },
  );
}
