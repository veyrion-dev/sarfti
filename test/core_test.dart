import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sarfti/src/controller.dart';
import 'package:sarfti/src/l10n.dart';
import 'package:sarfti/src/logic.dart';
import 'package:sarfti/src/models.dart';
import 'package:sarfti/src/money.dart';
import 'package:sarfti/src/store.dart';

void main() {
  final egp = currencyByCode('EGP');
  final kwd = currencyByCode('KWD');

  group('money parsing and formatting', () {
    test('parses major units to exact minor units', () {
      expect(parseAmountToMinor('12.34', egp), 1234);
      expect(parseAmountToMinor('0.1', egp), 10);
      expect(parseAmountToMinor('1,234.5', egp), 123450);
      expect(parseAmountToMinor('١٢٫٥', egp), 1250); // Arabic-Indic digits
      expect(parseAmountToMinor('7', egp), 700);
      expect(parseAmountToMinor('1.234', kwd), 1234);
    });

    test('rounds half-up beyond currency precision', () {
      expect(parseAmountToMinor('1.005', egp), 101);
      expect(parseAmountToMinor('1.004', egp), 100);
    });

    test('rejects invalid input', () {
      expect(parseAmountToMinor('', egp), isNull);
      expect(parseAmountToMinor('abc', egp), isNull);
      expect(parseAmountToMinor('1.2.3', egp), isNull);
    });

    test('formats with grouping and trimmed zeros', () {
      expect(formatMinor(123450, egp), '1,234.5');
      expect(formatMinor(100000, egp), '1,000');
      expect(formatMinor(-505, egp), '-5.05');
      expect(formatMinor(1234, kwd), '1.234');
      expect(formatMinor(0, egp), '0');
    });

    test('calculator is exact decimal arithmetic', () {
      expect(evaluateExpression('0.1+0.2').toMinor(egp), 30);
      expect(evaluateExpression('120+35.5×2').toMinor(egp), 19100);
      expect(evaluateExpression('(50+25)/3').toMinor(egp), 2500);
      expect(evaluateExpression('100÷3').toMinor(egp), 3333);
      expect(() => evaluateExpression('1/0'), throwsFormatException);
      expect(() => evaluateExpression('1+'), throwsFormatException);
    });
  });

  group('payday cycle', () {
    test('cycle starts on payday', () {
      final cycle = cycleFor(DateTime(2026, 12, 24), 25);
      expect(cycle.start, DateTime(2026, 11, 25));
      expect(cycle.endExclusive, DateTime(2026, 12, 25));
      expect(cycle.daysLeftIncluding(DateTime(2026, 12, 24)), 1);
    });

    test('payday itself starts a new cycle', () {
      final cycle = cycleFor(DateTime(2026, 12, 25), 25);
      expect(cycle.start, DateTime(2026, 12, 25));
      expect(cycle.endExclusive, DateTime(2027, 1, 25));
    });

    test('payday 31 clamps in February', () {
      final cycle = cycleFor(DateTime(2026, 3, 1), 31);
      expect(cycle.start, DateTime(2026, 2, 28));
      expect(cycle.endExclusive, DateTime(2026, 3, 31));
    });
  });

  AppData sampleData() {
    final data = seedData();
    data.settings.paydayDay = 25;
    final cash = data.accounts.first;
    cash.openingMinor = 1000000; // 10,000 EGP
    final food = data.categories.firstWhere((c) => c.nameKey == 'cat_food');
    final now = DateTime(2026, 12, 24).millisecondsSinceEpoch;
    data.transactions.add(
      Tx(
        id: 't1',
        type: TxType.expense,
        amountMinor: 20000,
        accountId: cash.id,
        categoryId: food.id,
        date: '2026-12-20',
        createdAtMs: now,
        updatedAtMs: now,
      ),
    );
    return data;
  }

  group('balances and budgets', () {
    test('account balance applies expenses and transfers', () {
      final data = sampleData();
      final cash = data.accounts[0];
      final bank = data.accounts[1];
      expect(accountBalance(data, cash.id), 980000);
      final now = DateTime.now().millisecondsSinceEpoch;
      data.transactions.add(
        Tx(
          id: 't2',
          type: TxType.transfer,
          amountMinor: 100000,
          accountId: cash.id,
          toAccountId: bank.id,
          date: '2026-12-21',
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      expect(accountBalance(data, cash.id), 880000);
      expect(accountBalance(data, bank.id), 100000);
      // Transfer does not change total or count as expense.
      expect(totalBalance(data), 980000);
      expect(
        expenseInRange(data, DateTime(2026, 12, 1), DateTime(2027, 1, 1)),
        20000,
      );
    });

    test('budget status rolls subcategories into parent', () {
      final data = sampleData();
      final food = data.categories.firstWhere((c) => c.nameKey == 'cat_food');
      final coffee = Category(
        id: 'coffee',
        name: 'Coffee',
        kind: CategoryKind.expense,
        parentId: food.id,
      );
      data.categories.add(coffee);
      final now = DateTime.now().millisecondsSinceEpoch;
      data.transactions.add(
        Tx(
          id: 't3',
          type: TxType.expense,
          amountMinor: 5000,
          accountId: data.accounts.first.id,
          categoryId: coffee.id,
          date: '2026-12-22',
          createdAtMs: now,
          updatedAtMs: now,
        ),
      );
      final budget = Budget(id: 'b1', categoryId: food.id, limitMinor: 30000);
      final cycle = cycleFor(DateTime(2026, 12, 24), 25);
      final status = budgetStatus(data, budget, cycle);
      expect(status.spentMinor, 25000);
      expect(status.isNearLimit, isTrue); // 83% >= 80%
      expect(status.isOver, isFalse);
      expect(status.remainingMinor, 5000);
    });
  });

  group('recurring commitments', () {
    test('monthly occurrence clamps to month length', () {
      final c = Commitment(
        id: 'c1',
        title: 'Rent',
        type: CommitmentType.bill,
        amountMinor: 300000,
        firstDueDate: '2026-01-31',
      );
      final occ = occurrencesBetween(
        c,
        DateTime(2026, 2, 1),
        DateTime(2026, 4, 1),
      );
      expect(occ, [DateTime(2026, 2, 28), DateTime(2026, 3, 31)]);
    });

    test('installments stop at total count', () {
      final c = Commitment(
        id: 'c2',
        title: 'Phone',
        type: CommitmentType.installment,
        amountMinor: 100000,
        firstDueDate: '2026-10-15',
        totalInstallments: 3,
        paidInstallments: 3,
      );
      expect(nextOccurrence(c, DateTime(2026, 12, 24)), isNull);
      c.paidInstallments = 2;
      c.lastPaidDate = '2026-11-15';
      expect(nextOccurrence(c, DateTime(2026, 12, 24)), DateTime(2026, 12, 15));
    });

    test('weekly and once scheduling', () {
      final weekly = Commitment(
        id: 'c3',
        title: 'Gameya',
        type: CommitmentType.gameya,
        amountMinor: 50000,
        frequency: Frequency.weekly,
        firstDueDate: '2026-12-04', // Friday
      );
      expect(
        nextOccurrence(weekly, DateTime(2026, 12, 24)),
        DateTime(2026, 12, 25),
      );
      final once = Commitment(
        id: 'c4',
        title: 'Debt',
        type: CommitmentType.debtIOwe,
        amountMinor: 70000,
        frequency: Frequency.once,
        firstDueDate: '2026-12-10',
      );
      expect(isOverdue(once, DateTime(2026, 12, 24)), isTrue);
      once.lastPaidDate = '2026-12-10';
      expect(nextOccurrence(once, DateTime(2026, 12, 24)), isNull);
    });
  });

  group('safe to spend', () {
    test('reserves commitments due before payday', () {
      final data = sampleData(); // balance 9,800 EGP, payday 25
      data.commitments.add(
        Commitment(
          id: 'c1',
          title: 'Internet',
          type: CommitmentType.bill,
          amountMinor: 80000, // 800 EGP due Dec 24, before payday Dec 25
          firstDueDate: '2026-11-24',
        ),
      );
      final result = safeToSpend(data, DateTime(2026, 12, 24));
      expect(result.liquidMinor, 980000);
      expect(result.reservedCommitmentsMinor, 80000);
      expect(result.daysLeft, 1);
      expect(result.dailyMinor, 900000);
    });

    test('daily amount floors so it never overshoots', () {
      final data = seedData();
      data.settings.paydayDay = 1;
      data.accounts.first.openingMinor = 10001; // 100.01 EGP
      // Dec 22 -> cycle Dec 1..Jan 1, 10 days left including today.
      final result = safeToSpend(data, DateTime(2026, 12, 22));
      expect(result.daysLeft, 10);
      expect(result.dailyMinor, 1000);
      expect(
        result.dailyMinor * result.daysLeft <= result.availableMinor,
        isTrue,
      );
    });

    test('goal reserve spreads remaining over months', () {
      final goal = Goal(
        id: 'g1',
        name: 'Laptop',
        targetMinor: 3000000,
        savedMinor: 600000,
        targetDate: '2027-06-24',
      );
      // 24,000 EGP remaining over 6 months -> 4,000/month.
      expect(goalMonthlyReserve(goal, DateTime(2026, 12, 24)), 400000);
    });
  });

  group('backup encryption and PIN', () {
    test('round trip preserves data', () {
      final data = sampleData();
      final envelope = encryptBackup(data, 'correct horse');
      final restored = decryptBackup(envelope, 'correct horse');
      expect(restored.transactions.length, data.transactions.length);
      expect(restored.settings.paydayDay, 25);
      expect(totalBalance(restored), totalBalance(data));
    });

    test('wrong password and tampering fail closed', () {
      final envelope = encryptBackup(sampleData(), 'right');
      expect(() => decryptBackup(envelope, 'wrong'), throwsFormatException);
      final tampered = envelope.replaceFirst('a', 'b');
      expect(() => decryptBackup(tampered, 'right'), throwsA(anything));
    });

    test('pin hash verifies only the right pin', () {
      final hashed = hashPin('1234');
      expect(verifyPin('1234', hashed.salt, hashed.hash), isTrue);
      expect(verifyPin('9999', hashed.salt, hashed.hash), isFalse);
    });
  });

  group('export and localization', () {
    test('csv and excel export contain transactions', () {
      final data = sampleData();
      const s = AppStrings(false);
      final csv = exportCsv(data, s);
      expect(csv, contains('2026-12-20'));
      expect(csv, contains('-200.00'));
      final xls = exportExcelXml(data, s);
      expect(xls, contains('ss:Type="Number"'));
      expect(xls, contains('-200.00'));
    });

    test('arabic and english strings have identical keys', () {
      expect(arabicStrings.keys.toSet(), englishStrings.keys.toSet());
      expect(const AppStrings(true).appName, 'صرفتي');
      expect(const AppStrings(false).appName, 'Sarfti');
    });

    test('future schema version is rejected', () {
      expect(
        () => AppData.fromJson({'schemaVersion': 999}),
        throwsFormatException,
      );
    });
  });

  group('corrupted store recovery', () {
    test(
      'load error fails closed and never overwrites until user chooses',
      () async {
        final dir = await Directory.systemTemp.createTemp('sarfti_corrupt');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/sarfti_data.json');
        await file.writeAsString('{not json');
        final controller = AppController(
          store: DataStore(dir),
          reminders: NoopReminderService(),
        );
        await controller.load();
        expect(controller.loadError, isNotNull);
        // A settings change must not overwrite the unreadable file.
        await controller.updateSettings((s) => s.paydayDay = 10);
        expect(await file.readAsString(), '{not json');
        // Only the explicit recovery choice replaces it.
        await controller.startFreshAfterLoadError();
        expect(controller.loadError, isNull);
        expect(await file.readAsString(), contains('schemaVersion'));
      },
    );
  });
}
