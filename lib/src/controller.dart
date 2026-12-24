/// App state and use-cases. One ChangeNotifier exposed through Riverpod;
/// persistence and reminders sit behind interfaces so tests can inject
/// fakes and a fixed clock.
library;

import 'package:flutter/foundation.dart' hide Category;

import 'l10n.dart';
import 'logic.dart';
import 'models.dart';
import 'store.dart';

abstract class ReminderService {
  Future<void> reconcile(AppData data, AppStrings strings);
  Future<void> showBudgetAlert({
    required String title,
    required String body,
    required int id,
  });
  Future<bool> requestPermission();
}

class NoopReminderService implements ReminderService {
  @override
  Future<void> reconcile(AppData data, AppStrings strings) async {}
  @override
  Future<void> showBudgetAlert({
    required String title,
    required String body,
    required int id,
  }) async {}
  @override
  Future<bool> requestPermission() async => false;
}

class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this.reminders,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DataStore store;
  final ReminderService reminders;
  final DateTime Function() _clock;

  AppData data = AppData();
  bool loaded = false;
  Object? loadError;

  DateTime get now => _clock();
  DateTime get today => dateOnly(now);
  Settings get settings => data.settings;
  PaydayCycle get cycle => cycleFor(today, settings.paydayDay);

  AppStrings stringsFor(bool deviceArabic) {
    return switch (settings.languageMode) {
      LanguageMode.arabic => const AppStrings(true),
      LanguageMode.english => const AppStrings(false),
      LanguageMode.auto => AppStrings(deviceArabic),
    };
  }

  Future<void> load() async {
    try {
      data = await store.load() ?? seedData();
      loaded = true;
      loadError = null;
    } catch (e) {
      loadError = e;
      data = seedData();
      loaded = true;
    }
    notifyListeners();
  }

  /// Explicit user choice on the load-error recovery screen: discard the
  /// unreadable store and start from seed data. Never called implicitly,
  /// so a corrupted file is never silently overwritten.
  Future<void> startFreshAfterLoadError() async {
    data = seedData();
    loadError = null;
    loaded = true;
    await store.save(data);
    notifyListeners();
  }

  Future<void> _persist({
    bool reconcileReminders = false,
    AppStrings? strings,
  }) async {
    // While a load error is unresolved the on-disk data must not be
    // overwritten by the in-memory seed fallback.
    if (loadError != null) return;
    await store.save(data);
    notifyListeners();
    if (reconcileReminders && strings != null) {
      await reminders.reconcile(data, strings);
    }
  }

  // -- Settings -------------------------------------------------------------
  Future<void> updateSettings(
    void Function(Settings) change, {
    AppStrings? strings,
  }) async {
    change(settings);
    await _persist(reconcileReminders: true, strings: strings);
  }

  Future<void> completeOnboarding({
    required String currencyCode,
    required int paydayDay,
    required Map<String, int> openingBalances,
    AppStrings? strings,
  }) async {
    settings.currencyCode = currencyCode;
    settings.paydayDay = paydayDay.clamp(1, 31);
    settings.onboarded = true;
    for (final account in data.accounts) {
      final opening = openingBalances[account.id];
      if (opening != null) account.openingMinor = opening;
    }
    await _persist(reconcileReminders: true, strings: strings);
  }

  // -- Transactions ---------------------------------------------------------
  Future<Tx> addTransaction(Tx tx, {AppStrings? strings}) async {
    data.transactions.add(tx);
    await _persist();
    if (strings != null) await _maybeBudgetAlert(tx, strings);
    return tx;
  }

  Future<void> updateTransaction(Tx updated) async {
    final index = data.transactions.indexWhere((t) => t.id == updated.id);
    if (index < 0) return;
    final old = data.transactions[index];
    _adjustGoalForTxChange(old, updated);
    updated.updatedAtMs = now.millisecondsSinceEpoch;
    data.transactions[index] = updated;
    await _persist();
  }

  /// Deletes and returns the transaction so the UI can offer undo.
  Future<Tx?> deleteTransaction(String id) async {
    final index = data.transactions.indexWhere((t) => t.id == id);
    if (index < 0) return null;
    final removed = data.transactions.removeAt(index);
    if (removed.goalId != null) {
      final goal = _goalById(removed.goalId);
      if (goal != null) {
        goal.savedMinor = (goal.savedMinor - removed.amountMinor).clamp(
          0,
          1 << 62,
        );
      }
    }
    await _persist();
    return removed;
  }

  Future<void> restoreTransaction(Tx tx) async {
    if (data.transactions.any((t) => t.id == tx.id)) return;
    data.transactions.add(tx);
    if (tx.goalId != null) {
      final goal = _goalById(tx.goalId);
      if (goal != null) goal.savedMinor += tx.amountMinor;
    }
    await _persist();
  }

  void _adjustGoalForTxChange(Tx old, Tx updated) {
    if (old.goalId != null) {
      final goal = _goalById(old.goalId);
      if (goal != null) {
        goal.savedMinor = (goal.savedMinor - old.amountMinor).clamp(0, 1 << 62);
      }
    }
    if (updated.goalId != null) {
      final goal = _goalById(updated.goalId);
      if (goal != null) goal.savedMinor += updated.amountMinor;
    }
  }

  Goal? _goalById(String? id) {
    for (final g in data.goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  Future<void> _maybeBudgetAlert(Tx tx, AppStrings strings) async {
    if (!settings.budgetAlertsEnabled) return;
    if (tx.type != TxType.expense || tx.categoryId == null) return;
    final rootId = rootCategoryId(data, tx.categoryId);
    final budget =
        data.budgetForCategory(rootId) ??
        data.budgetForCategory(tx.categoryId!);
    if (budget == null) return;
    final status = budgetStatus(data, budget, cycle);
    if (!status.isNearLimit && !status.isOver) return;
    final category = data.categoryById(budget.categoryId);
    final categoryName = category == null
        ? strings.t('uncategorized')
        : strings.displayName(category.name, category.nameKey);
    final currency = settings.currency;
    String fmt(int minor) =>
        '${minor ~/ currency.minorPerMajor} ${currency.symbol(strings.arabic)}';
    await reminders.showBudgetAlert(
      id: budget.id.hashCode & 0x7fffffff,
      title: strings.t(
        status.isOver ? 'budget_over_title' : 'budget_alert_title',
      ),
      body: strings
          .t('budget_alert_body')
          .replaceAll('{category}', categoryName)
          .replaceAll('{spent}', fmt(status.spentMinor))
          .replaceAll('{limit}', fmt(status.limitMinor)),
    );
  }

  // -- Accounts & categories --------------------------------------------------
  Future<void> saveAccount(Account account) async {
    final index = data.accounts.indexWhere((a) => a.id == account.id);
    if (index < 0) {
      account.sortOrder = data.accounts.length;
      data.accounts.add(account);
    } else {
      data.accounts[index] = account;
    }
    await _persist();
  }

  Future<void> deleteAccount(String id) async {
    data.accounts.removeWhere((a) => a.id == id);
    data.transactions.removeWhere(
      (t) => t.accountId == id || t.toAccountId == id,
    );
    for (final c in data.commitments) {
      if (c.accountId == id) c.accountId = null;
    }
    await _persist();
  }

  Future<void> saveCategory(Category category) async {
    final index = data.categories.indexWhere((c) => c.id == category.id);
    if (index < 0) {
      category.sortOrder = data.categories.length;
      data.categories.add(category);
    } else {
      data.categories[index] = category;
    }
    await _persist();
  }

  Future<void> deleteCategory(String id) async {
    data.categories.removeWhere((c) => c.id == id);
    for (final c in data.categories) {
      if (c.parentId == id) c.parentId = null;
    }
    for (final tx in data.transactions) {
      if (tx.categoryId == id) tx.categoryId = null;
    }
    data.budgets.removeWhere((b) => b.categoryId == id);
    for (final c in data.commitments) {
      if (c.categoryId == id) c.categoryId = null;
    }
    await _persist();
  }

  // -- Budgets, commitments, goals -------------------------------------------
  Future<void> saveBudget(Budget budget) async {
    final index = data.budgets.indexWhere((b) => b.id == budget.id);
    if (index < 0) {
      // One budget per category: replace any existing one.
      data.budgets.removeWhere((b) => b.categoryId == budget.categoryId);
      data.budgets.add(budget);
    } else {
      data.budgets[index] = budget;
    }
    await _persist();
  }

  Future<void> deleteBudget(String id) async {
    data.budgets.removeWhere((b) => b.id == id);
    await _persist();
  }

  Future<void> saveCommitment(
    Commitment commitment, {
    AppStrings? strings,
  }) async {
    final index = data.commitments.indexWhere((c) => c.id == commitment.id);
    if (index < 0) {
      data.commitments.add(commitment);
    } else {
      data.commitments[index] = commitment;
    }
    await _persist(reconcileReminders: true, strings: strings);
  }

  Future<void> deleteCommitment(String id, {AppStrings? strings}) async {
    data.commitments.removeWhere((c) => c.id == id);
    await _persist(reconcileReminders: true, strings: strings);
  }

  /// Records payment/receipt of the next occurrence: creates the
  /// transaction and advances installment bookkeeping.
  Future<Tx?> payCommitment(
    Commitment commitment, {
    required String accountId,
    AppStrings? strings,
  }) async {
    final due = nextOccurrence(
      commitment,
      today.subtract(const Duration(days: 3660)),
    );
    if (due == null) return null;
    final tx = Tx(
      id: newId(),
      type: commitment.isIncoming ? TxType.income : TxType.expense,
      amountMinor: commitment.amountMinor,
      accountId: accountId,
      categoryId: commitment.categoryId,
      date: dateKey(today),
      note: commitment.title,
      commitmentId: commitment.id,
      createdAtMs: now.millisecondsSinceEpoch,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
    commitment.lastPaidDate = dateKey(due);
    if (commitment.totalInstallments != null) {
      commitment.paidInstallments += 1;
    }
    if (commitment.frequency == Frequency.once) {
      commitment.active = false;
    }
    data.transactions.add(tx);
    await _persist(reconcileReminders: true, strings: strings);
    return tx;
  }

  Future<void> saveGoal(Goal goal) async {
    final index = data.goals.indexWhere((g) => g.id == goal.id);
    if (index < 0) {
      data.goals.add(goal);
    } else {
      data.goals[index] = goal;
    }
    await _persist();
  }

  Future<void> deleteGoal(String id) async {
    data.goals.removeWhere((g) => g.id == id);
    for (final tx in data.transactions) {
      if (tx.goalId == id) tx.goalId = null;
    }
    await _persist();
  }

  /// Adds a saving contribution: an expense from [accountId] tagged with
  /// the goal (and the savings category when present), so balances and
  /// goal progress always agree.
  Future<void> contributeToGoal(
    Goal goal, {
    required int amountMinor,
    required String accountId,
  }) async {
    Category? savingsCategory;
    for (final c in data.categories) {
      if (c.nameKey == 'cat_savings') savingsCategory = c;
    }
    final tx = Tx(
      id: newId(),
      type: TxType.expense,
      amountMinor: amountMinor,
      accountId: accountId,
      categoryId: savingsCategory?.id,
      date: dateKey(today),
      note: goal.name,
      goalId: goal.id,
      createdAtMs: now.millisecondsSinceEpoch,
      updatedAtMs: now.millisecondsSinceEpoch,
    );
    goal.savedMinor += amountMinor;
    data.transactions.add(tx);
    await _persist();
  }

  // -- Backup / restore --------------------------------------------------------
  Future<String> makeBackup(String password) async =>
      compute(_encryptBackupJob, (data, password));

  Future<void> restoreBackup(
    String envelope,
    String password, {
    AppStrings? strings,
  }) async {
    final restored = await compute(_decryptBackupJob, (envelope, password));
    data = restored;
    await _persist(reconcileReminders: true, strings: strings);
  }

  // -- PIN ---------------------------------------------------------------------
  Future<void> setPin(String pin) async {
    final hashed = await compute(hashPin, pin);
    settings.pinSalt = hashed.salt;
    settings.pinHash = hashed.hash;
    settings.lockEnabled = true;
    await _persist();
  }

  Future<bool> verifyPinCode(String pin) async {
    final salt = settings.pinSalt;
    final hash = settings.pinHash;
    if (salt == null || hash == null) return false;
    return compute(_verifyPinJob, (pin, salt, hash));
  }

  Future<void> disableLock() async {
    settings.lockEnabled = false;
    settings.biometricEnabled = false;
    settings.pinSalt = null;
    settings.pinHash = null;
    await _persist();
  }
}

String _encryptBackupJob((AppData, String) args) =>
    encryptBackup(args.$1, args.$2);

AppData _decryptBackupJob((String, String) args) =>
    decryptBackup(args.$1, args.$2);

bool _verifyPinJob((String, String, String) args) =>
    verifyPin(args.$1, args.$2, args.$3);
