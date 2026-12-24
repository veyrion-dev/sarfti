import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sarfti/src/app.dart';
import 'package:sarfti/src/controller.dart';
import 'package:sarfti/src/models.dart';
import 'package:sarfti/src/store.dart';

Future<AppController> makeController(
  Directory dir, {
  bool onboarded = true,
  LanguageMode language = LanguageMode.arabic,
}) async {
  final controller = AppController(
    store: DataStore(dir),
    reminders: NoopReminderService(),
    clock: () => DateTime(2026, 12, 24, 10),
  );
  await controller.load();
  controller.data.settings
    ..onboarded = onboarded
    ..languageMode = language
    ..paydayDay = 25;
  controller.data.accounts.first.openingMinor = 1000000;
  return controller;
}

Widget wrap(AppController controller) {
  return ProviderScope(
    overrides: [controllerProvider.overrideWith((ref) => controller)],
    child: const SarftiApp(),
  );
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sarfti_test');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('home renders Arabic RTL with safe-to-spend', (tester) async {
    final controller = (await tester.runAsync(() => makeController(dir)))!;
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('صرفتي'), findsWidgets);
    expect(find.text('تقدر تصرف النهاردة'), findsOneWidget);
    final direction = Directionality.of(
      tester.element(find.text('تقدر تصرف النهاردة')),
    );
    expect(direction, TextDirection.rtl);
  });

  testWidgets('home renders English LTR', (tester) async {
    final controller = (await tester.runAsync(
      () => makeController(dir, language: LanguageMode.english),
    ))!;
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text('Sarfti'), findsWidgets);
    expect(find.text('Safe to spend today'), findsOneWidget);
    final direction = Directionality.of(
      tester.element(find.text('Safe to spend today')),
    );
    expect(direction, TextDirection.ltr);
  });

  testWidgets('onboarding shows when not onboarded', (tester) async {
    final controller = (await tester.runAsync(
      () => makeController(dir, onboarded: false),
    ))!;
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();
    expect(find.text('أهلًا بيك في صرفتي'), findsOneWidget);
  });

  testWidgets('quick add saves an expense through the keypad', (tester) async {
    final controller = (await tester.runAsync(() => makeController(dir)))!;
    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    // Center add button.
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('مصروف جديد'), findsOneWidget);

    // .last: the amount display also shows the digit being typed.
    await tester.tap(find.text('5').last);
    await tester.tap(find.text('0').last);
    await tester.pumpAndSettle();

    // Pick the food category chip, then save.
    await tester.ensureVisible(find.text('أكل بره'));
    await tester.tap(find.text('أكل بره'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    // Saving persists to a real file; let real IO finish outside fake async.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();

    expect(controller.data.transactions.length, 1);
    expect(controller.data.transactions.first.amountMinor, 5000);
    expect(controller.data.transactions.first.type, TxType.expense);
  });
}
