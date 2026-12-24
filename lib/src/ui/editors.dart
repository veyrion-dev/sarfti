library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../models.dart';
import '../money.dart';
import 'common.dart';
import 'theme.dart';

Widget _sheetBody(BuildContext context, List<Widget> children) {
  return SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      8,
      20,
      24 + MediaQuery.of(context).padding.bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    ),
  );
}

Future<void> showAccountEditor(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Account? existing,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _AccountEditor(c: c, s: s, existing: existing),
  );
}

class _AccountEditor extends StatefulWidget {
  const _AccountEditor({required this.c, required this.s, this.existing});
  final AppController c;
  final AppStrings s;
  final Account? existing;
  @override
  State<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<_AccountEditor> {
  late final _name = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.s.displayName(widget.existing!.name, widget.existing!.nameKey),
  );
  late final _opening = TextEditingController(
    text: amountFieldText(
      widget.existing?.openingMinor ?? 0,
      widget.c.settings.currency,
    ),
  );
  late AccountType _type = widget.existing?.type ?? AccountType.cash;
  late String _icon = widget.existing?.icon ?? 'wallet';
  late int _color = widget.existing?.colorValue ?? kColorChoices.first;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = widget.s;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = s.t('required_field'));
      return;
    }
    final opening = _opening.text.trim().isEmpty
        ? 0
        : parseAmountToMinor(_opening.text, widget.c.settings.currency);
    if (opening == null) {
      setState(() => _error = s.t('invalid_amount'));
      return;
    }
    final account =
        widget.existing?.copy() ?? Account(id: newId(), name: '', type: _type);
    account
      ..name = _name.text.trim()
      ..nameKey = null
      ..type = _type
      ..openingMinor = opening
      ..icon = _icon
      ..colorValue = _color;
    await widget.c.saveAccount(account);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final typeLabels = {
      AccountType.cash: s.t('acc_cash'),
      AccountType.bank: s.t('acc_bank'),
      AccountType.ewallet: s.t('acc_ewallet'),
      AccountType.savings: s.t('bucket_savings'),
      AccountType.other: s.t('cat_other'),
    };
    return _sheetBody(context, [
      SheetHeader(
        title: s.t(widget.existing == null ? 'add_account' : 'edit_account'),
        onDelete: widget.existing == null
            ? null
            : () async {
                if (await confirmDelete(
                  context,
                  s,
                  body: s.t('delete_account_warn'),
                )) {
                  await widget.c.deleteAccount(widget.existing!.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: s.t('name')),
      ),
      const SizedBox(height: 12),
      AmountField(
        controller: _opening,
        label: s.t('opening_balance'),
        suffix: widget.c.settings.currency.symbol(s.arabic),
      ),
      const SizedBox(height: 16),
      Text(s.t('account_type'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final entry in typeLabels.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: _type == entry.key,
              onSelected: (_) => setState(() => _type = entry.key),
            ),
        ],
      ),
      const SizedBox(height: 16),
      IconColorPicker(
        icon: _icon,
        colorValue: _color,
        onIcon: (v) => setState(() => _icon = v),
        onColor: (v) => setState(() => _color = v),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
      ],
      const SizedBox(height: 20),
      PrimaryButton(label: s.t('save'), onPressed: _save),
    ]);
  }
}

Future<void> showCategoryEditor(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Category? existing,
  CategoryKind kind = CategoryKind.expense,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _CategoryEditor(c: c, s: s, existing: existing, kind: kind),
  );
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({
    required this.c,
    required this.s,
    this.existing,
    required this.kind,
  });
  final AppController c;
  final AppStrings s;
  final Category? existing;
  final CategoryKind kind;
  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  late final _name = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.s.displayName(widget.existing!.name, widget.existing!.nameKey),
  );
  late CategoryKind _kind = widget.existing?.kind ?? widget.kind;
  late Bucket _bucket = widget.existing?.bucket ?? Bucket.flexible;
  late String? _parentId = widget.existing?.parentId;
  late String _icon = widget.existing?.icon ?? 'tag';
  late int _color = widget.existing?.colorValue ?? kColorChoices[1];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = widget.s.t('required_field'));
      return;
    }
    final category =
        widget.existing?.copy() ?? Category(id: newId(), name: '', kind: _kind);
    category
      ..name = _name.text.trim()
      ..nameKey = null
      ..kind = _kind
      ..bucket = _bucket
      ..parentId = _parentId == category.id ? null : _parentId
      ..icon = _icon
      ..colorValue = _color;
    await widget.c.saveCategory(category);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final parents = widget.c.data.categories
        .where(
          (cat) =>
              cat.kind == _kind &&
              cat.parentId == null &&
              cat.id != widget.existing?.id,
        )
        .toList();
    return _sheetBody(context, [
      SheetHeader(
        title: s.t(widget.existing == null ? 'add_category' : 'edit_category'),
        onDelete: widget.existing == null
            ? null
            : () async {
                if (await confirmDelete(
                  context,
                  s,
                  body: s.t('delete_category_warn'),
                )) {
                  await widget.c.deleteCategory(widget.existing!.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: s.t('name')),
      ),
      const SizedBox(height: 16),
      GlassSegmented(
        labels: [s.t('expense'), s.t('income')],
        index: _kind == CategoryKind.expense ? 0 : 1,
        onChanged: (i) => setState(() {
          _kind = i == 0 ? CategoryKind.expense : CategoryKind.income;
          _parentId = null;
        }),
      ),
      if (_kind == CategoryKind.expense) ...[
        const SizedBox(height: 16),
        Text(s.t('bucket'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final bucket in Bucket.values)
              ChoiceChip(
                label: Text(s.t('bucket_${bucket.name}')),
                selected: _bucket == bucket,
                onSelected: (_) => setState(() => _bucket = bucket),
              ),
          ],
        ),
      ],
      const SizedBox(height: 16),
      Text(
        s.t('parent_category'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(s.t('no_parent')),
            selected: _parentId == null,
            onSelected: (_) => setState(() => _parentId = null),
          ),
          for (final parent in parents)
            ChoiceChip(
              label: Text(s.displayName(parent.name, parent.nameKey)),
              selected: _parentId == parent.id,
              onSelected: (_) => setState(() => _parentId = parent.id),
            ),
        ],
      ),
      const SizedBox(height: 16),
      IconColorPicker(
        icon: _icon,
        colorValue: _color,
        onIcon: (v) => setState(() => _icon = v),
        onColor: (v) => setState(() => _color = v),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
      ],
      const SizedBox(height: 20),
      PrimaryButton(label: s.t('save'), onPressed: _save),
    ]);
  }
}

Future<void> showBudgetEditor(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Budget? existing,
  String? presetCategoryId,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _BudgetEditor(
      c: c,
      s: s,
      existing: existing,
      presetCategoryId: presetCategoryId,
    ),
  );
}

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({
    required this.c,
    required this.s,
    this.existing,
    this.presetCategoryId,
  });
  final AppController c;
  final AppStrings s;
  final Budget? existing;
  final String? presetCategoryId;
  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late String? _categoryId =
      widget.existing?.categoryId ?? widget.presetCategoryId;
  late final _limit = TextEditingController(
    text: amountFieldText(
      widget.existing?.limitMinor ?? 0,
      widget.c.settings.currency,
    ),
  );
  late double _alert = (widget.existing?.alertThresholdPercent ?? 80)
      .toDouble();
  String? _error;

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final limit = parseAmountToMinor(_limit.text, widget.c.settings.currency);
    if (_categoryId == null) {
      setState(() => _error = widget.s.t('choose_category'));
      return;
    }
    if (limit == null || limit <= 0) {
      setState(() => _error = widget.s.t('invalid_amount'));
      return;
    }
    final budget =
        widget.existing?.copy() ??
        Budget(id: newId(), categoryId: _categoryId!, limitMinor: limit);
    budget
      ..categoryId = _categoryId!
      ..limitMinor = limit
      ..alertThresholdPercent = _alert.round();
    await widget.c.saveBudget(budget);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return _sheetBody(context, [
      SheetHeader(
        title: s.t(widget.existing == null ? 'add_budget' : 'edit_budget'),
        onDelete: widget.existing == null
            ? null
            : () async {
                if (await confirmDelete(context, s)) {
                  await widget.c.deleteBudget(widget.existing!.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
      ),
      const SizedBox(height: 16),
      Text(s.t('category'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      CategoryPicker(
        controller: widget.c,
        strings: s,
        kind: CategoryKind.expense,
        selectedId: _categoryId,
        onChanged: (id) => setState(() => _categoryId = id),
      ),
      const SizedBox(height: 16),
      AmountField(
        controller: _limit,
        label: s.t('budget_limit'),
        suffix: widget.c.settings.currency.symbol(s.arabic),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: Text(s.t('alert_at'))),
          Text(
            '${_alert.round()}%',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
      Slider(
        value: _alert,
        min: 50,
        max: 100,
        divisions: 10,
        activeColor: SarftiColors.green,
        onChanged: (v) => setState(() => _alert = v),
      ),
      if (_error != null)
        Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
      const SizedBox(height: 16),
      PrimaryButton(label: s.t('save'), onPressed: _save),
    ]);
  }
}

Future<void> showCommitmentEditor(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Commitment? existing,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _CommitmentEditor(c: c, s: s, existing: existing),
  );
}

class _CommitmentEditor extends StatefulWidget {
  const _CommitmentEditor({required this.c, required this.s, this.existing});
  final AppController c;
  final AppStrings s;
  final Commitment? existing;
  @override
  State<_CommitmentEditor> createState() => _CommitmentEditorState();
}

class _CommitmentEditorState extends State<_CommitmentEditor> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _amount = TextEditingController(
    text: amountFieldText(
      widget.existing?.amountMinor ?? 0,
      widget.c.settings.currency,
    ),
  );
  late final _totalInstallments = TextEditingController(
    text: widget.existing?.totalInstallments?.toString() ?? '',
  );
  late CommitmentType _type = widget.existing?.type ?? CommitmentType.bill;
  late Frequency _frequency = widget.existing?.frequency ?? Frequency.monthly;
  late DateTime _firstDue = widget.existing == null
      ? widget.c.today
      : parseDateKey(widget.existing!.firstDueDate);
  late String? _accountId =
      widget.existing?.accountId ??
      (widget.c.data.accounts.isEmpty ? null : widget.c.data.accounts.first.id);
  late String? _categoryId = widget.existing?.categoryId;
  late int _reminderDays = widget.existing?.reminderDaysBefore ?? 1;
  late bool _active = widget.existing?.active ?? true;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _totalInstallments.dispose();
    super.dispose();
  }

  String _typeLabel(CommitmentType type) => widget.s.t(switch (type) {
    CommitmentType.bill => 'type_bill',
    CommitmentType.subscription => 'type_subscription',
    CommitmentType.installment => 'type_installment',
    CommitmentType.gameya => 'type_gameya',
    CommitmentType.debtIOwe => 'type_debt_i_owe',
    CommitmentType.debtOwedToMe => 'type_debt_owed_to_me',
  });

  Future<void> _save() async {
    final amount = parseAmountToMinor(_amount.text, widget.c.settings.currency);
    if (_title.text.trim().isEmpty) {
      setState(() => _error = widget.s.t('required_field'));
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = widget.s.t('invalid_amount'));
      return;
    }
    final commitment =
        widget.existing?.copy() ??
        Commitment(
          id: newId(),
          title: '',
          type: _type,
          amountMinor: amount,
          firstDueDate: dateKey(_firstDue),
        );
    commitment
      ..title = _title.text.trim()
      ..type = _type
      ..amountMinor = amount
      ..frequency = _frequency
      ..firstDueDate = dateKey(_firstDue)
      ..accountId = _accountId
      ..categoryId = _categoryId
      ..totalInstallments = int.tryParse(_totalInstallments.text.trim())
      ..reminderDaysBefore = _reminderDays
      ..active = _active;
    await widget.c.saveCommitment(commitment, strings: widget.s);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return _sheetBody(context, [
      SheetHeader(
        title: s.t(
          widget.existing == null ? 'add_commitment' : 'edit_commitment',
        ),
        onDelete: widget.existing == null
            ? null
            : () async {
                if (await confirmDelete(context, s)) {
                  await widget.c.deleteCommitment(
                    widget.existing!.id,
                    strings: s,
                  );
                  if (context.mounted) Navigator.pop(context);
                }
              },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _title,
        decoration: InputDecoration(labelText: s.t('name')),
      ),
      const SizedBox(height: 12),
      AmountField(
        controller: _amount,
        label: s.t('amount'),
        suffix: widget.c.settings.currency.symbol(s.arabic),
      ),
      const SizedBox(height: 16),
      Text(
        s.t('commitment_type'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final type in CommitmentType.values)
            ChoiceChip(
              label: Text(_typeLabel(type)),
              selected: _type == type,
              onSelected: (_) => setState(() => _type = type),
            ),
        ],
      ),
      const SizedBox(height: 16),
      Text(s.t('frequency'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final f in Frequency.values)
            ChoiceChip(
              label: Text(s.t('freq_${f.name}')),
              selected: _frequency == f,
              onSelected: (_) => setState(() => _frequency = f),
            ),
        ],
      ),
      const SizedBox(height: 16),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(s.t('first_due')),
        subtitle: Text(formatDate(s, _firstDue, today: widget.c.today)),
        trailing: const Icon(Icons.calendar_month_rounded),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: _firstDue,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) setState(() => _firstDue = picked);
        },
      ),
      if (_type == CommitmentType.installment || _type == CommitmentType.gameya)
        TextField(
          controller: _totalInstallments,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: s.t('total_installments')),
        ),
      const SizedBox(height: 16),
      Text(s.t('account'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      AccountChips(
        controller: widget.c,
        strings: s,
        selectedId: _accountId,
        onChanged: (id) => setState(() => _accountId = id),
      ),
      const SizedBox(height: 16),
      Text(s.t('category'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      CategoryPicker(
        controller: widget.c,
        strings: s,
        kind: _type == CommitmentType.debtOwedToMe
            ? CategoryKind.income
            : CategoryKind.expense,
        selectedId: _categoryId,
        onChanged: (id) => setState(() => _categoryId = id),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(child: Text(s.t('reminder_before'))),
          IconButton(
            onPressed: _reminderDays > 0
                ? () => setState(() => _reminderDays--)
                : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
          ),
          Text(
            '$_reminderDays',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          IconButton(
            onPressed: _reminderDays < 30
                ? () => setState(() => _reminderDays++)
                : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(s.t('active')),
        value: _active,
        activeThumbColor: SarftiColors.green,
        onChanged: (v) => setState(() => _active = v),
      ),
      if (_error != null)
        Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
      const SizedBox(height: 16),
      PrimaryButton(label: s.t('save'), onPressed: _save),
    ]);
  }
}

Future<void> showGoalEditor(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Goal? existing,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _GoalEditor(c: c, s: s, existing: existing),
  );
}

class _GoalEditor extends StatefulWidget {
  const _GoalEditor({required this.c, required this.s, this.existing});
  final AppController c;
  final AppStrings s;
  final Goal? existing;
  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _target = TextEditingController(
    text: amountFieldText(
      widget.existing?.targetMinor ?? 0,
      widget.c.settings.currency,
    ),
  );
  late DateTime? _targetDate = widget.existing?.targetDate == null
      ? null
      : parseDateKey(widget.existing!.targetDate!);
  late String _icon = widget.existing?.icon ?? 'target';
  late int _color = widget.existing?.colorValue ?? 0xFFB7791F;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = parseAmountToMinor(_target.text, widget.c.settings.currency);
    if (_name.text.trim().isEmpty) {
      setState(() => _error = widget.s.t('required_field'));
      return;
    }
    if (target == null || target <= 0) {
      setState(() => _error = widget.s.t('invalid_amount'));
      return;
    }
    final goal =
        widget.existing?.copy() ??
        Goal(id: newId(), name: '', targetMinor: target);
    goal
      ..name = _name.text.trim()
      ..targetMinor = target
      ..targetDate = _targetDate == null ? null : dateKey(_targetDate!)
      ..icon = _icon
      ..colorValue = _color;
    await widget.c.saveGoal(goal);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return _sheetBody(context, [
      SheetHeader(
        title: s.t(widget.existing == null ? 'add_goal' : 'edit_goal'),
        onDelete: widget.existing == null
            ? null
            : () async {
                if (await confirmDelete(context, s)) {
                  await widget.c.deleteGoal(widget.existing!.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: s.t('name')),
      ),
      const SizedBox(height: 12),
      AmountField(
        controller: _target,
        label: s.t('goal_target'),
        suffix: widget.c.settings.currency.symbol(s.arabic),
      ),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('${s.t('goal_target_date')} (${s.t('optional')})'),
        subtitle: Text(
          _targetDate == null
              ? '—'
              : formatDate(s, _targetDate!, today: widget.c.today),
        ),
        trailing: const Icon(Icons.calendar_month_rounded),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate:
                _targetDate ?? widget.c.today.add(const Duration(days: 180)),
            firstDate: widget.c.today,
            lastDate: DateTime(2100),
          );
          if (picked != null) setState(() => _targetDate = picked);
        },
      ),
      const SizedBox(height: 8),
      IconColorPicker(
        icon: _icon,
        colorValue: _color,
        onIcon: (v) => setState(() => _icon = v),
        onColor: (v) => setState(() => _color = v),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
      ],
      const SizedBox(height: 20),
      PrimaryButton(label: s.t('save'), onPressed: _save),
    ]);
  }
}
