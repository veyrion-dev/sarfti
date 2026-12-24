/// Pure domain logic: payday cycles, balances, budgets, safe-to-spend,
/// recurring commitments and report aggregation. Everything here is
/// deterministic and unit-tested; `now` is always injected.
library;

import 'models.dart';

// ---------------------------------------------------------------------------
// Payday cycle
// ---------------------------------------------------------------------------

class PaydayCycle {
  const PaydayCycle({required this.start, required this.endExclusive});

  /// First day of the cycle (a payday), inclusive.
  final DateTime start;

  /// Next payday, exclusive.
  final DateTime endExclusive;

  DateTime get lastDay => endExclusive.subtract(const Duration(days: 1));
  int get totalDays => endExclusive.difference(start).inDays;

  bool contains(DateTime d) {
    final day = dateOnly(d);
    return !day.isBefore(start) && day.isBefore(endExclusive);
  }

  /// Days remaining including today; at least 1 inside the cycle.
  int daysLeftIncluding(DateTime today) {
    final day = dateOnly(today);
    if (day.isBefore(start)) return totalDays;
    final left = endExclusive.difference(day).inDays;
    return left < 1 ? 1 : left;
  }

  int daysElapsedIncluding(DateTime today) {
    final day = dateOnly(today);
    if (day.isBefore(start)) return 0;
    final elapsed = day.difference(start).inDays + 1;
    return elapsed > totalDays ? totalDays : elapsed;
  }
}

int _clampDay(int year, int month, int day) {
  final last = DateTime(year, month + 1, 0).day;
  return day > last ? last : day;
}

/// The payday in a given month, clamped to the month's length
/// (payday 31 in February lands on Feb 28/29).
DateTime paydayInMonth(int year, int month, int paydayDay) =>
    DateTime(year, month, _clampDay(year, month, paydayDay));

/// Cycle containing [date] for a monthly payday on [paydayDay].
PaydayCycle cycleFor(DateTime date, int paydayDay) {
  final day = dateOnly(date);
  final thisMonthPayday = paydayInMonth(day.year, day.month, paydayDay);
  if (!day.isBefore(thisMonthPayday)) {
    final next = DateTime(day.year, day.month + 1, 1);
    return PaydayCycle(
      start: thisMonthPayday,
      endExclusive: paydayInMonth(next.year, next.month, paydayDay),
    );
  }
  final prev = DateTime(day.year, day.month - 1, 1);
  return PaydayCycle(
    start: paydayInMonth(prev.year, prev.month, paydayDay),
    endExclusive: thisMonthPayday,
  );
}

// ---------------------------------------------------------------------------
// Balances and ranges
// ---------------------------------------------------------------------------

int accountBalance(AppData data, String accountId) {
  final account = data.accountById(accountId);
  var balance = account?.openingMinor ?? 0;
  for (final tx in data.transactions) {
    if (tx.accountId == accountId) balance += tx.signedForAccount;
    if (tx.type == TxType.transfer && tx.toAccountId == accountId) {
      balance += tx.amountMinor;
    }
  }
  return balance;
}

int totalBalance(AppData data, {bool includeArchived = false}) {
  var sum = 0;
  for (final a in data.accounts) {
    if (!includeArchived && a.archived) continue;
    sum += accountBalance(data, a.id);
  }
  return sum;
}

bool _inRange(DateTime d, DateTime start, DateTime endExclusive) {
  final day = dateOnly(d);
  return !day.isBefore(dateOnly(start)) && day.isBefore(dateOnly(endExclusive));
}

int incomeInRange(AppData data, DateTime start, DateTime endExclusive) {
  var sum = 0;
  for (final tx in data.transactions) {
    if (tx.type == TxType.income &&
        _inRange(tx.dateTime, start, endExclusive)) {
      sum += tx.amountMinor;
    }
  }
  return sum;
}

int expenseInRange(AppData data, DateTime start, DateTime endExclusive) {
  var sum = 0;
  for (final tx in data.transactions) {
    if (tx.type == TxType.expense &&
        _inRange(tx.dateTime, start, endExclusive)) {
      sum += tx.amountMinor;
    }
  }
  return sum;
}

/// Category ids that roll up into [categoryId]: itself plus direct children.
Set<String> categoryWithChildren(AppData data, String categoryId) {
  final ids = <String>{categoryId};
  for (final c in data.categories) {
    if (c.parentId == categoryId) ids.add(c.id);
  }
  return ids;
}

/// Root (parent) category id for rollups; the category itself if top-level
/// or unknown.
String rootCategoryId(AppData data, String? categoryId) {
  if (categoryId == null) return '';
  final c = data.categoryById(categoryId);
  if (c == null) return categoryId;
  return c.parentId ?? c.id;
}

int categorySpentInRange(
  AppData data,
  String categoryId,
  DateTime start,
  DateTime endExclusive,
) {
  final ids = categoryWithChildren(data, categoryId);
  var sum = 0;
  for (final tx in data.transactions) {
    if (tx.type == TxType.expense &&
        tx.categoryId != null &&
        ids.contains(tx.categoryId) &&
        _inRange(tx.dateTime, start, endExclusive)) {
      sum += tx.amountMinor;
    }
  }
  return sum;
}

// ---------------------------------------------------------------------------
// Budgets
// ---------------------------------------------------------------------------

class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spentMinor});

  final Budget budget;
  final int spentMinor;

  int get limitMinor => budget.limitMinor;
  int get remainingMinor => limitMinor - spentMinor;
  double get ratio => limitMinor <= 0 ? 0 : spentMinor / limitMinor;
  bool get isOver => spentMinor > limitMinor;
  bool get isNearLimit =>
      !isOver && ratio * 100 >= budget.alertThresholdPercent;
}

BudgetStatus budgetStatus(AppData data, Budget budget, PaydayCycle cycle) {
  return BudgetStatus(
    budget: budget,
    spentMinor: categorySpentInRange(
      data,
      budget.categoryId,
      cycle.start,
      cycle.endExclusive,
    ),
  );
}

/// Actual fixed/flexible/savings expense totals for a range, by the root
/// category's bucket. Uncategorized expenses count as flexible.
Map<Bucket, int> bucketTotals(
  AppData data,
  DateTime start,
  DateTime endExclusive,
) {
  final totals = <Bucket, int>{for (final b in Bucket.values) b: 0};
  for (final tx in data.transactions) {
    if (tx.type != TxType.expense) continue;
    if (!_inRange(tx.dateTime, start, endExclusive)) continue;
    final root = data.categoryById(rootCategoryId(data, tx.categoryId));
    final bucket = root?.bucket ?? Bucket.flexible;
    totals[bucket] = totals[bucket]! + tx.amountMinor;
  }
  return totals;
}

// ---------------------------------------------------------------------------
// Recurring commitments
// ---------------------------------------------------------------------------

/// All occurrence dates of [c] in [start, endExclusive), ascending.
/// Respects endDate and remaining installments (occurrences after the
/// paid ones, capped by totalInstallments when set).
List<DateTime> occurrencesBetween(
  Commitment c,
  DateTime start,
  DateTime endExclusive,
) {
  final result = <DateTime>[];
  if (!c.active) return result;
  final first = parseDateKey(c.firstDueDate);
  final end = c.endDate == null ? null : parseDateKey(c.endDate!);
  final rangeStart = dateOnly(start);
  final rangeEnd = dateOnly(endExclusive);

  void consider(DateTime d, int index) {
    final day = dateOnly(d);
    if (day.isBefore(rangeStart) || !day.isBefore(rangeEnd)) return;
    if (end != null && day.isAfter(end)) return;
    if (c.totalInstallments != null && index >= c.totalInstallments!) return;
    result.add(day);
  }

  switch (c.frequency) {
    case Frequency.once:
      consider(first, 0);
    case Frequency.weekly:
      var index = 0;
      var d = first;
      // Fast-forward close to the range to avoid long loops.
      if (d.isBefore(rangeStart)) {
        final skipWeeks = rangeStart.difference(d).inDays ~/ 7;
        if (skipWeeks > 0) {
          d = d.add(Duration(days: skipWeeks * 7));
          index += skipWeeks;
        }
      }
      while (d.isBefore(rangeEnd)) {
        consider(d, index);
        index++;
        d = d.add(const Duration(days: 7));
        if (index > 10000) break;
      }
    case Frequency.monthly:
      var index = 0;
      var year = first.year;
      var month = first.month;
      while (true) {
        final d = DateTime(year, month, _clampDay(year, month, first.day));
        if (!d.isBefore(rangeEnd) && d.isAfter(rangeStart)) {
          // Past the range and moving forward: stop, but only after the
          // first date beyond rangeEnd.
          if (d.isAfter(rangeEnd) || d == rangeEnd) {
            consider(d, index);
            break;
          }
        }
        consider(d, index);
        index++;
        month++;
        if (month > 12) {
          month = 1;
          year++;
        }
        if (index > 1200) break;
        final next = DateTime(year, month, _clampDay(year, month, first.day));
        if (next.isAfter(rangeEnd) && next.difference(rangeEnd).inDays > 62) {
          break;
        }
      }
    case Frequency.yearly:
      var index = 0;
      var year = first.year;
      while (true) {
        final d = DateTime(
          year,
          first.month,
          _clampDay(year, first.month, first.day),
        );
        if (d.isAfter(rangeEnd)) break;
        consider(d, index);
        index++;
        year++;
        if (index > 200) break;
      }
  }
  result.sort();
  return result;
}

/// Next unpaid occurrence on/after [from], or null when the commitment is
/// finished (past end date / all installments paid / one-time and paid).
DateTime? nextOccurrence(Commitment c, DateTime from) {
  if (!c.active) return null;
  if (c.totalInstallments != null &&
      c.paidInstallments >= c.totalInstallments!) {
    return null;
  }
  final fromDay = dateOnly(from);
  // Finite installment schedules search from the first due date so an
  // overdue unpaid installment is still reported as due (not silently
  // skipped); open-ended recurrences roll forward from [from].
  final horizon = DateTime(fromDay.year + 3, fromDay.month, fromDay.day);
  final occurrences = occurrencesBetween(
    c,
    c.totalInstallments != null ? parseDateKey(c.firstDueDate) : fromDay,
    horizon,
  );
  for (var i = 0; i < occurrences.length; i++) {
    final d = occurrences[i];
    if (c.totalInstallments != null && i < c.paidInstallments) continue;
    if (c.lastPaidDate != null && !d.isAfter(parseDateKey(c.lastPaidDate!))) {
      continue;
    }
    return d;
  }
  // One-time commitment in the past and unpaid: still due (overdue).
  if (c.frequency == Frequency.once && c.lastPaidDate == null) {
    final first = parseDateKey(c.firstDueDate);
    if (c.endDate == null || !first.isAfter(parseDateKey(c.endDate!))) {
      return first;
    }
  }
  return null;
}

bool isOverdue(Commitment c, DateTime today) {
  final next = nextOccurrence(
    c,
    dateOnly(today).subtract(const Duration(days: 3660)),
  );
  if (next == null) return false;
  return next.isBefore(dateOnly(today));
}

/// Outgoing commitments due in [start, endExclusive), unpaid, as
/// (commitment, dueDate) pairs sorted by date. Incoming debts excluded.
List<(Commitment, DateTime)> upcomingCommitments(
  AppData data,
  DateTime start,
  DateTime endExclusive,
) {
  final pairs = <(Commitment, DateTime)>[];
  for (final c in data.commitments) {
    if (!c.active || c.isIncoming) continue;
    for (final d in occurrencesBetween(c, start, endExclusive)) {
      if (c.lastPaidDate != null && !d.isAfter(parseDateKey(c.lastPaidDate!))) {
        continue;
      }
      pairs.add((c, d));
    }
  }
  pairs.sort((a, b) => a.$2.compareTo(b.$2));
  return pairs;
}

// ---------------------------------------------------------------------------
// Safe to spend
// ---------------------------------------------------------------------------

class SafeToSpend {
  const SafeToSpend({
    required this.liquidMinor,
    required this.reservedCommitmentsMinor,
    required this.reservedGoalsMinor,
    required this.daysLeft,
    required this.cycle,
  });

  /// Sum of non-archived account balances right now.
  final int liquidMinor;

  /// Unpaid outgoing commitments due before next payday.
  final int reservedCommitmentsMinor;

  /// Monthly saving still needed to hit goal target dates this cycle.
  final int reservedGoalsMinor;
  final int daysLeft;
  final PaydayCycle cycle;

  int get availableMinor =>
      liquidMinor - reservedCommitmentsMinor - reservedGoalsMinor;

  /// Daily allowance; negative when commitments exceed liquid balance.
  int get dailyMinor {
    final available = availableMinor;
    if (daysLeft <= 0) return available;
    // Floor division toward negative infinity keeps the promise honest:
    // spending the daily amount every remaining day never overshoots.
    if (available >= 0) return available ~/ daysLeft;
    return -((-available + daysLeft - 1) ~/ daysLeft);
  }
}

/// Monthly amount to reserve for a goal so it completes by its target
/// date; 0 when no target date or already funded/overdue-funded.
int goalMonthlyReserve(Goal goal, DateTime today) {
  if (goal.archived || goal.remainingMinor <= 0) return 0;
  if (goal.targetDate == null) return 0;
  final target = parseDateKey(goal.targetDate!);
  final day = dateOnly(today);
  if (!target.isAfter(day)) return goal.remainingMinor;
  var months = (target.year - day.year) * 12 + (target.month - day.month);
  if (target.day < day.day) months -= 1;
  if (months < 1) months = 1;
  // Ceiling division so the plan actually reaches the target.
  return (goal.remainingMinor + months - 1) ~/ months;
}

SafeToSpend safeToSpend(AppData data, DateTime today) {
  final cycle = cycleFor(today, data.settings.paydayDay);
  final day = dateOnly(today);
  var reserved = 0;
  for (final (c, _) in upcomingCommitments(data, day, cycle.endExclusive)) {
    reserved += c.amountMinor;
  }
  // Overdue unpaid commitments also reserve money.
  for (final c in data.commitments) {
    if (!c.active || c.isIncoming) continue;
    if (isOverdue(c, day)) reserved += c.amountMinor;
  }
  var goalReserve = 0;
  for (final g in data.goals) {
    goalReserve += goalMonthlyReserve(g, day);
  }
  return SafeToSpend(
    liquidMinor: totalBalance(data),
    reservedCommitmentsMinor: reserved,
    reservedGoalsMinor: goalReserve,
    daysLeft: cycle.daysLeftIncluding(day),
    cycle: cycle,
  );
}

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.totalMinor);
  final String categoryId; // root category id, '' for uncategorized
  final int totalMinor;
}

/// Expense totals by root category in range, descending.
List<CategoryTotal> categoryBreakdown(
  AppData data,
  DateTime start,
  DateTime endExclusive,
) {
  final totals = <String, int>{};
  for (final tx in data.transactions) {
    if (tx.type != TxType.expense) continue;
    if (!_inRange(tx.dateTime, start, endExclusive)) continue;
    final root = rootCategoryId(data, tx.categoryId);
    totals[root] = (totals[root] ?? 0) + tx.amountMinor;
  }
  final list = totals.entries.map((e) => CategoryTotal(e.key, e.value)).toList()
    ..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));
  return list;
}

class MonthTotal {
  const MonthTotal(this.year, this.month, this.incomeMinor, this.expenseMinor);
  final int year;
  final int month;
  final int incomeMinor;
  final int expenseMinor;
  int get netMinor => incomeMinor - expenseMinor;
}

/// Calendar-month totals for the last [months] months ending with the
/// month containing [today], oldest first.
List<MonthTotal> monthlyTotals(AppData data, DateTime today, int months) {
  final result = <MonthTotal>[];
  for (var i = months - 1; i >= 0; i--) {
    final first = DateTime(today.year, today.month - i, 1);
    final next = DateTime(first.year, first.month + 1, 1);
    result.add(
      MonthTotal(
        first.year,
        first.month,
        incomeInRange(data, first, next),
        expenseInRange(data, first, next),
      ),
    );
  }
  return result;
}

/// Daily expense totals for [days] days ending today, oldest first.
List<int> dailyExpenseTrend(AppData data, DateTime today, int days) {
  final day = dateOnly(today);
  final start = day.subtract(Duration(days: days - 1));
  final totals = List<int>.filled(days, 0);
  for (final tx in data.transactions) {
    if (tx.type != TxType.expense) continue;
    final idx = dateOnly(tx.dateTime).difference(start).inDays;
    if (idx >= 0 && idx < days) totals[idx] += tx.amountMinor;
  }
  return totals;
}

/// dateKey -> (incomeMinor, expenseMinor) for a calendar month.
Map<String, (int, int)> calendarMonth(AppData data, int year, int month) {
  final start = DateTime(year, month, 1);
  final end = DateTime(year, month + 1, 1);
  final map = <String, (int, int)>{};
  for (final tx in data.transactions) {
    if (!_inRange(tx.dateTime, start, end)) continue;
    if (tx.type == TxType.transfer) continue;
    final key = tx.date;
    final current = map[key] ?? (0, 0);
    map[key] = tx.type == TxType.income
        ? (current.$1 + tx.amountMinor, current.$2)
        : (current.$1, current.$2 + tx.amountMinor);
  }
  return map;
}
