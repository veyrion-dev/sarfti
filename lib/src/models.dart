/// Data model for Sarfti. All amounts are integer minor units.
/// Dates for transactions/commitments are stored as local calendar dates
/// in `yyyy-MM-dd` form so timezone changes never move a transaction to a
/// different day.
library;

import 'money.dart';

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDateKey(String key) {
  final parts = key.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

int _idCounter = 0;
String newId() {
  _idCounter++;
  final now = DateTime.now().microsecondsSinceEpoch;
  return '${now.toRadixString(36)}-${_idCounter.toRadixString(36)}';
}

enum AccountType { cash, bank, ewallet, savings, other }

enum CategoryKind { expense, income }

/// Monarch-style flexible buckets for expense categories.
enum Bucket { fixed, flexible, savings }

enum TxType { expense, income, transfer }

enum CommitmentType {
  bill,
  subscription,
  installment,
  gameya,
  debtIOwe,
  debtOwedToMe,
}

enum Frequency { once, weekly, monthly, yearly }

enum LanguageMode { auto, arabic, english }

enum ThemeChoice { auto, light, dark }

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

class Account {
  Account({
    required this.id,
    required this.name,
    this.nameKey,
    required this.type,
    this.openingMinor = 0,
    this.icon = 'wallet',
    this.colorValue = 0xFF0E7C5B,
    this.archived = false,
    this.sortOrder = 0,
  });

  final String id;
  String name;

  /// Localization key for seeded default accounts; null for user accounts.
  String? nameKey;
  AccountType type;
  int openingMinor;
  String icon;
  int colorValue;
  bool archived;
  int sortOrder;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'nameKey': nameKey,
    'type': type.name,
    'openingMinor': openingMinor,
    'icon': icon,
    'colorValue': colorValue,
    'archived': archived,
    'sortOrder': sortOrder,
  };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    nameKey: j['nameKey'] as String?,
    type: _enumByName(AccountType.values, j['type'], AccountType.cash),
    openingMinor: (j['openingMinor'] as num?)?.toInt() ?? 0,
    icon: j['icon'] as String? ?? 'wallet',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF0E7C5B,
    archived: j['archived'] as bool? ?? false,
    sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
  );

  Account copy() => Account.fromJson(toJson());
}

class Category {
  Category({
    required this.id,
    required this.name,
    this.nameKey,
    required this.kind,
    this.bucket = Bucket.flexible,
    this.parentId,
    this.icon = 'tag',
    this.colorValue = 0xFF5B8DEF,
    this.archived = false,
    this.sortOrder = 0,
  });

  final String id;
  String name;
  String? nameKey;
  CategoryKind kind;
  Bucket bucket;
  String? parentId;
  String icon;
  int colorValue;
  bool archived;
  int sortOrder;

  bool get isSubcategory => parentId != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'nameKey': nameKey,
    'kind': kind.name,
    'bucket': bucket.name,
    'parentId': parentId,
    'icon': icon,
    'colorValue': colorValue,
    'archived': archived,
    'sortOrder': sortOrder,
  };

  factory Category.fromJson(Map<String, dynamic> j) => Category(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    nameKey: j['nameKey'] as String?,
    kind: _enumByName(CategoryKind.values, j['kind'], CategoryKind.expense),
    bucket: _enumByName(Bucket.values, j['bucket'], Bucket.flexible),
    parentId: j['parentId'] as String?,
    icon: j['icon'] as String? ?? 'tag',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFF5B8DEF,
    archived: j['archived'] as bool? ?? false,
    sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
  );

  Category copy() => Category.fromJson(toJson());
}

class Tx {
  Tx({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.date,
    this.note = '',
    this.commitmentId,
    this.goalId,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  TxType type;

  /// Always positive; direction comes from [type].
  int amountMinor;
  String accountId;
  String? toAccountId;
  String? categoryId;

  /// Local calendar date, `yyyy-MM-dd`.
  String date;
  String note;
  String? commitmentId;
  String? goalId;
  final int createdAtMs;
  int updatedAtMs;

  DateTime get dateTime => parseDateKey(date);

  /// Signed effect on [accountId] balance; for transfers the destination
  /// account gains the amount (handled in balance computation).
  int get signedForAccount =>
      type == TxType.income ? amountMinor : -amountMinor;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'amountMinor': amountMinor,
    'accountId': accountId,
    'toAccountId': toAccountId,
    'categoryId': categoryId,
    'date': date,
    'note': note,
    'commitmentId': commitmentId,
    'goalId': goalId,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
  };

  factory Tx.fromJson(Map<String, dynamic> j) => Tx(
    id: j['id'] as String,
    type: _enumByName(TxType.values, j['type'], TxType.expense),
    amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
    accountId: j['accountId'] as String? ?? '',
    toAccountId: j['toAccountId'] as String?,
    categoryId: j['categoryId'] as String?,
    date: j['date'] as String? ?? dateKey(DateTime.now()),
    note: j['note'] as String? ?? '',
    commitmentId: j['commitmentId'] as String?,
    goalId: j['goalId'] as String?,
    createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
    updatedAtMs: (j['updatedAtMs'] as num?)?.toInt() ?? 0,
  );

  Tx copy() => Tx.fromJson(toJson());
}

class Budget {
  Budget({
    required this.id,
    required this.categoryId,
    required this.limitMinor,
    this.alertThresholdPercent = 80,
  });

  final String id;
  String categoryId;
  int limitMinor;
  int alertThresholdPercent;

  Map<String, Object?> toJson() => {
    'id': id,
    'categoryId': categoryId,
    'limitMinor': limitMinor,
    'alertThresholdPercent': alertThresholdPercent,
  };

  factory Budget.fromJson(Map<String, dynamic> j) => Budget(
    id: j['id'] as String,
    categoryId: j['categoryId'] as String? ?? '',
    limitMinor: (j['limitMinor'] as num?)?.toInt() ?? 0,
    alertThresholdPercent: (j['alertThresholdPercent'] as num?)?.toInt() ?? 80,
  );

  Budget copy() => Budget.fromJson(toJson());
}

class Commitment {
  Commitment({
    required this.id,
    required this.title,
    required this.type,
    required this.amountMinor,
    this.accountId,
    this.categoryId,
    this.frequency = Frequency.monthly,
    required this.firstDueDate,
    this.endDate,
    this.totalInstallments,
    this.paidInstallments = 0,
    this.reminderDaysBefore = 1,
    this.active = true,
    this.note = '',
    this.lastPaidDate,
  });

  final String id;
  String title;
  CommitmentType type;
  int amountMinor;
  String? accountId;
  String? categoryId;
  Frequency frequency;

  /// First due date, `yyyy-MM-dd`. Recurrence is derived from this intent,
  /// never stored as only the next fire time.
  String firstDueDate;
  String? endDate;
  int? totalInstallments;
  int paidInstallments;
  int reminderDaysBefore;
  bool active;
  String note;

  /// Last occurrence date that was paid (yyyy-MM-dd), if any.
  String? lastPaidDate;

  /// Money coming in (someone owes me) vs money going out.
  bool get isIncoming => type == CommitmentType.debtOwedToMe;

  int? get remainingInstallments => totalInstallments == null
      ? null
      : (totalInstallments! - paidInstallments).clamp(0, 1 << 30);

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'type': type.name,
    'amountMinor': amountMinor,
    'accountId': accountId,
    'categoryId': categoryId,
    'frequency': frequency.name,
    'firstDueDate': firstDueDate,
    'endDate': endDate,
    'totalInstallments': totalInstallments,
    'paidInstallments': paidInstallments,
    'reminderDaysBefore': reminderDaysBefore,
    'active': active,
    'note': note,
    'lastPaidDate': lastPaidDate,
  };

  factory Commitment.fromJson(Map<String, dynamic> j) => Commitment(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    type: _enumByName(CommitmentType.values, j['type'], CommitmentType.bill),
    amountMinor: (j['amountMinor'] as num?)?.toInt() ?? 0,
    accountId: j['accountId'] as String?,
    categoryId: j['categoryId'] as String?,
    frequency: _enumByName(Frequency.values, j['frequency'], Frequency.monthly),
    firstDueDate: j['firstDueDate'] as String? ?? dateKey(DateTime.now()),
    endDate: j['endDate'] as String?,
    totalInstallments: (j['totalInstallments'] as num?)?.toInt(),
    paidInstallments: (j['paidInstallments'] as num?)?.toInt() ?? 0,
    reminderDaysBefore: (j['reminderDaysBefore'] as num?)?.toInt() ?? 1,
    active: j['active'] as bool? ?? true,
    note: j['note'] as String? ?? '',
    lastPaidDate: j['lastPaidDate'] as String?,
  );

  Commitment copy() => Commitment.fromJson(toJson());
}

class Goal {
  Goal({
    required this.id,
    required this.name,
    required this.targetMinor,
    this.savedMinor = 0,
    this.targetDate,
    this.icon = 'target',
    this.colorValue = 0xFFB7791F,
    this.archived = false,
  });

  final String id;
  String name;
  int targetMinor;
  int savedMinor;
  String? targetDate;
  String icon;
  int colorValue;
  bool archived;

  int get remainingMinor => (targetMinor - savedMinor).clamp(0, 1 << 62);
  double get progress =>
      targetMinor <= 0 ? 0 : (savedMinor / targetMinor).clamp(0.0, 1.0);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'targetMinor': targetMinor,
    'savedMinor': savedMinor,
    'targetDate': targetDate,
    'icon': icon,
    'colorValue': colorValue,
    'archived': archived,
  };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    targetMinor: (j['targetMinor'] as num?)?.toInt() ?? 0,
    savedMinor: (j['savedMinor'] as num?)?.toInt() ?? 0,
    targetDate: j['targetDate'] as String?,
    icon: j['icon'] as String? ?? 'target',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFFB7791F,
    archived: j['archived'] as bool? ?? false,
  );

  Goal copy() => Goal.fromJson(toJson());
}

class Settings {
  Settings({
    this.languageMode = LanguageMode.auto,
    this.themeChoice = ThemeChoice.auto,
    this.currencyCode = 'EGP',
    this.paydayDay = 1,
    this.onboarded = false,
    this.lockEnabled = false,
    this.biometricEnabled = false,
    this.pinSalt,
    this.pinHash,
    this.remindersEnabled = true,
    this.budgetAlertsEnabled = true,
  });

  LanguageMode languageMode;
  ThemeChoice themeChoice;
  String currencyCode;

  /// Day of month salary arrives, 1..31 (clamped to month length).
  int paydayDay;
  bool onboarded;
  bool lockEnabled;
  bool biometricEnabled;
  String? pinSalt;
  String? pinHash;
  bool remindersEnabled;
  bool budgetAlertsEnabled;

  CurrencyInfo get currency => currencyByCode(currencyCode);

  Map<String, Object?> toJson() => {
    'languageMode': languageMode.name,
    'themeChoice': themeChoice.name,
    'currencyCode': currencyCode,
    'paydayDay': paydayDay,
    'onboarded': onboarded,
    'lockEnabled': lockEnabled,
    'biometricEnabled': biometricEnabled,
    'pinSalt': pinSalt,
    'pinHash': pinHash,
    'remindersEnabled': remindersEnabled,
    'budgetAlertsEnabled': budgetAlertsEnabled,
  };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
    languageMode: _enumByName(
      LanguageMode.values,
      j['languageMode'],
      LanguageMode.auto,
    ),
    themeChoice: _enumByName(
      ThemeChoice.values,
      j['themeChoice'],
      ThemeChoice.auto,
    ),
    currencyCode: j['currencyCode'] as String? ?? 'EGP',
    paydayDay: ((j['paydayDay'] as num?)?.toInt() ?? 1).clamp(1, 31),
    onboarded: j['onboarded'] as bool? ?? false,
    lockEnabled: j['lockEnabled'] as bool? ?? false,
    biometricEnabled: j['biometricEnabled'] as bool? ?? false,
    pinSalt: j['pinSalt'] as String?,
    pinHash: j['pinHash'] as String?,
    remindersEnabled: j['remindersEnabled'] as bool? ?? true,
    budgetAlertsEnabled: j['budgetAlertsEnabled'] as bool? ?? true,
  );
}

class AppData {
  AppData({
    this.schemaVersion = currentSchemaVersion,
    Settings? settings,
    List<Account>? accounts,
    List<Category>? categories,
    List<Tx>? transactions,
    List<Budget>? budgets,
    List<Commitment>? commitments,
    List<Goal>? goals,
  }) : settings = settings ?? Settings(),
       accounts = accounts ?? [],
       categories = categories ?? [],
       transactions = transactions ?? [],
       budgets = budgets ?? [],
       commitments = commitments ?? [],
       goals = goals ?? [];

  static const int currentSchemaVersion = 1;

  int schemaVersion;
  Settings settings;
  List<Account> accounts;
  List<Category> categories;
  List<Tx> transactions;
  List<Budget> budgets;
  List<Commitment> commitments;
  List<Goal> goals;

  Account? accountById(String? id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Category? categoryById(String? id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Budget? budgetForCategory(String categoryId) {
    for (final b in budgets) {
      if (b.categoryId == categoryId) return b;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'settings': settings.toJson(),
    'accounts': accounts.map((e) => e.toJson()).toList(),
    'categories': categories.map((e) => e.toJson()).toList(),
    'transactions': transactions.map((e) => e.toJson()).toList(),
    'budgets': budgets.map((e) => e.toJson()).toList(),
    'commitments': commitments.map((e) => e.toJson()).toList(),
    'goals': goals.map((e) => e.toJson()).toList(),
  };

  /// Strict-ish decode used for both the on-device store and backup
  /// restore: unknown/missing lists default to empty, but a non-map root
  /// or a future schema version is rejected so restore fails closed.
  factory AppData.fromJson(Map<String, dynamic> j) {
    final version = (j['schemaVersion'] as num?)?.toInt() ?? 1;
    if (version > currentSchemaVersion) {
      throw FormatException('unsupported schema version $version');
    }
    List<T> list<T>(String key, T Function(Map<String, dynamic>) decode) {
      final raw = j[key];
      if (raw == null) return [];
      if (raw is! List) throw FormatException('$key is not a list');
      return raw
          .map((e) => decode(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    final settingsRaw = j['settings'];
    return AppData(
      schemaVersion: version,
      settings: settingsRaw is Map
          ? Settings.fromJson(Map<String, dynamic>.from(settingsRaw))
          : Settings(),
      accounts: list('accounts', Account.fromJson),
      categories: list('categories', Category.fromJson),
      transactions: list('transactions', Tx.fromJson),
      budgets: list('budgets', Budget.fromJson),
      commitments: list('commitments', Commitment.fromJson),
      goals: list('goals', Goal.fromJson),
    );
  }
}

/// Seeded defaults. These are editable starting points, not user data.
/// Names carry a localization key so they follow the app language until
/// the user renames them.
AppData seedData() {
  var order = 0;
  Account acc(String key, AccountType type, String icon, int color) => Account(
    id: newId(),
    name: key,
    nameKey: key,
    type: type,
    icon: icon,
    colorValue: color,
    sortOrder: order++,
  );
  order = 0;
  Category cat(
    String key,
    Bucket bucket,
    String icon,
    int color, {
    CategoryKind kind = CategoryKind.expense,
  }) => Category(
    id: newId(),
    name: key,
    nameKey: key,
    kind: kind,
    bucket: bucket,
    icon: icon,
    colorValue: color,
    sortOrder: order++,
  );

  return AppData(
    accounts: [
      acc('acc_cash', AccountType.cash, 'cash', 0xFF0E7C5B),
      acc('acc_bank', AccountType.bank, 'bank', 0xFF2563EB),
      acc('acc_ewallet', AccountType.ewallet, 'phone', 0xFF7C3AED),
    ],
    categories: [
      cat('cat_food', Bucket.flexible, 'food', 0xFFE07A3F),
      cat('cat_groceries', Bucket.fixed, 'cart', 0xFF3FA34D),
      cat('cat_transport', Bucket.flexible, 'car', 0xFF3E7CB1),
      cat('cat_bills', Bucket.fixed, 'bolt', 0xFFB7791F),
      cat('cat_rent', Bucket.fixed, 'home', 0xFF8A5A44),
      cat('cat_health', Bucket.fixed, 'health', 0xFFD6455B),
      cat('cat_education', Bucket.fixed, 'book', 0xFF5B8DEF),
      cat('cat_shopping', Bucket.flexible, 'bag', 0xFF9B5DE5),
      cat('cat_entertainment', Bucket.flexible, 'film', 0xFFF15BB5),
      cat('cat_family', Bucket.flexible, 'people', 0xFF00A896),
      cat('cat_savings', Bucket.savings, 'piggy', 0xFF0E7C5B),
      cat('cat_other', Bucket.flexible, 'tag', 0xFF6B7280),
      cat(
        'cat_salary',
        Bucket.fixed,
        'briefcase',
        0xFF0E7C5B,
        kind: CategoryKind.income,
      ),
      cat(
        'cat_extra_income',
        Bucket.flexible,
        'plus',
        0xFF3FA34D,
        kind: CategoryKind.income,
      ),
      cat(
        'cat_gift',
        Bucket.flexible,
        'gift',
        0xFFF15BB5,
        kind: CategoryKind.income,
      ),
    ],
  );
}
