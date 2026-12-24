library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../models.dart';
import '../money.dart';
import 'common.dart';
import 'theme.dart';

Future<void> showAddTransaction(
  BuildContext context,
  AppController c,
  AppStrings s, {
  Tx? existing,
  TxType initialType = TxType.expense,
}) {
  return showAppSheet<void>(
    context,
    builder: (_) => _AddTransaction(
      c: c,
      s: s,
      existing: existing,
      initialType: initialType,
    ),
  );
}

class _AddTransaction extends StatefulWidget {
  const _AddTransaction({
    required this.c,
    required this.s,
    this.existing,
    required this.initialType,
  });
  final AppController c;
  final AppStrings s;
  final Tx? existing;
  final TxType initialType;
  @override
  State<_AddTransaction> createState() => _AddTransactionState();
}

class _AddTransactionState extends State<_AddTransaction> {
  late TxType _type = widget.existing?.type ?? widget.initialType;
  late String _expression = widget.existing == null
      ? ''
      : amountFieldText(
          widget.existing!.amountMinor,
          widget.c.settings.currency,
        );
  late String? _accountId =
      widget.existing?.accountId ??
      (widget.c.data.accounts.isEmpty ? null : widget.c.data.accounts.first.id);
  late String? _toAccountId = widget.existing?.toAccountId;
  late String? _categoryId = widget.existing?.categoryId;
  late DateTime _date = widget.existing?.dateTime ?? widget.c.today;
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  int? get _amountMinor {
    if (_expression.trim().isEmpty) return null;
    try {
      return evaluateExpression(
        _expression,
      ).toMinor(widget.c.settings.currency);
    } on FormatException {
      return null;
    }
  }

  void _key(String key) {
    setState(() {
      _error = null;
      if (key == '⌫') {
        if (_expression.isNotEmpty) {
          _expression = _expression.substring(0, _expression.length - 1);
        }
      } else if (key == 'C') {
        _expression = '';
      } else {
        if (_expression.length < 24) _expression += key;
      }
    });
  }

  Future<void> _save() async {
    final s = widget.s;
    final amount = _amountMinor;
    if (amount == null || amount <= 0) {
      setState(() => _error = s.t('invalid_amount'));
      return;
    }
    if (_accountId == null) {
      setState(() => _error = s.t('choose_account'));
      return;
    }
    if (_type == TxType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      setState(() => _error = s.t('same_account_error'));
      return;
    }
    final nowMs = widget.c.now.millisecondsSinceEpoch;
    final tx =
        widget.existing?.copy() ??
        Tx(
          id: newId(),
          type: _type,
          amountMinor: amount,
          accountId: _accountId!,
          date: dateKey(_date),
          createdAtMs: nowMs,
          updatedAtMs: nowMs,
        );
    tx
      ..type = _type
      ..amountMinor = amount
      ..accountId = _accountId!
      ..toAccountId = _type == TxType.transfer ? _toAccountId : null
      ..categoryId = _type == TxType.transfer ? null : _categoryId
      ..date = dateKey(_date)
      ..note = _note.text.trim();
    if (widget.existing == null) {
      await widget.c.addTransaction(tx, strings: s);
    } else {
      await widget.c.updateTransaction(tx);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final currency = widget.c.settings.currency;
    final amount = _amountMinor;
    final title = widget.existing != null
        ? s.t('edit_transaction')
        : s.t(switch (_type) {
            TxType.expense => 'add_expense',
            TxType.income => 'add_income',
            TxType.transfer => 'add_transfer',
          });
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
        children: [
          SheetHeader(
            title: title,
            onDelete: widget.existing == null
                ? null
                : () async {
                    final deleted = await widget.c.deleteTransaction(
                      widget.existing!.id,
                    );
                    if (!context.mounted) return;
                    Navigator.pop(context);
                    if (deleted != null) {
                      showUndoSnackBar(
                        context,
                        message: s.t('deleted'),
                        undoLabel: s.t('undo'),
                        onUndo: () => widget.c.restoreTransaction(deleted),
                      );
                    }
                  },
          ),
          const SizedBox(height: 14),
          GlassSegmented(
            labels: [s.t('expense'), s.t('income'), s.t('transfer')],
            index: _type.index,
            onChanged: (i) => setState(() {
              _type = TxType.values[i];
              _categoryId = null;
            }),
          ),
          const SizedBox(height: 18),
          // Amount display: expression plus evaluated preview.
          Center(
            child: Column(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    _expression.isEmpty ? '0' : _expression,
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  amount == null
                      ? currency.symbol(s.arabic)
                      : money(widget.c, s, amount),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _Keypad(onKey: _key),
          const SizedBox(height: 18),
          if (_type != TxType.transfer) ...[
            Text(
              s.t('category'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            CategoryPicker(
              controller: widget.c,
              strings: s,
              kind: _type == TxType.income
                  ? CategoryKind.income
                  : CategoryKind.expense,
              selectedId: _categoryId,
              onChanged: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            _type == TxType.transfer ? s.t('from_account') : s.t('account'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          AccountChips(
            controller: widget.c,
            strings: s,
            selectedId: _accountId,
            onChanged: (id) => setState(() => _accountId = id),
          ),
          if (_type == TxType.transfer) ...[
            const SizedBox(height: 16),
            Text(
              s.t('to_account'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            AccountChips(
              controller: widget.c,
              strings: s,
              selectedId: _toAccountId,
              excludeId: _accountId,
              onChanged: (id) => setState(() => _toAccountId = id),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_month_rounded),
                  label: Text(formatDate(s, _date, today: widget.c.today)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: InputDecoration(hintText: s.t('note_hint')),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: SarftiColors.danger)),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            label: s.t('save'),
            icon: Icons.check_rounded,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});
  final ValueChanged<String> onKey;

  static const _rows = [
    ['7', '8', '9', '÷'],
    ['4', '5', '6', '×'],
    ['1', '2', '3', '-'],
    ['C', '0', '.', '+'],
    ['(', ')', '⌫', ''],
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Calculator keypads keep LTR layout even in Arabic (7-8-9 row).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          for (final row in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final key in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: key.isEmpty
                            ? const SizedBox(height: 52)
                            : PressScale(
                                onTap: () => onKey(key),
                                semanticLabel: key,
                                child: Container(
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    color: '÷×-+()'.contains(key)
                                        ? SarftiColors.green.withValues(
                                            alpha: 0.14,
                                          )
                                        : (dark
                                              ? Colors.white.withValues(
                                                  alpha: 0.06,
                                                )
                                              : Colors.white.withValues(
                                                  alpha: 0.8,
                                                )),
                                  ),
                                  child: key == '⌫'
                                      ? const Icon(
                                          Icons.backspace_outlined,
                                          size: 22,
                                        )
                                      : Text(
                                          key,
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: '÷×-+'.contains(key)
                                                ? SarftiColors.green
                                                : null,
                                          ),
                                        ),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
