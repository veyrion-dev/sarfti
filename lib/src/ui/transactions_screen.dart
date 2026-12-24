library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../models.dart';
import 'add_transaction.dart';
import 'common.dart';
import 'theme.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({
    super.key,
    required this.controller,
    required this.strings,
  });
  final AppController controller;
  final AppStrings strings;
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _query = '';
  TxType? _typeFilter;
  String? _accountFilter;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = widget.strings;
    final query = _query.trim().toLowerCase();
    final filtered =
        c.data.transactions.where((tx) {
          if (_typeFilter != null && tx.type != _typeFilter) return false;
          if (_accountFilter != null &&
              tx.accountId != _accountFilter &&
              tx.toAccountId != _accountFilter) {
            return false;
          }
          if (query.isEmpty) return true;
          final haystack = [
            tx.note,
            categoryName(c, s, tx.categoryId),
            accountName(c, s, tx.accountId),
            tx.date,
          ].join(' ').toLowerCase();
          return haystack.contains(query);
        }).toList()..sort((a, b) {
          final byDate = b.date.compareTo(a.date);
          return byDate != 0 ? byDate : b.createdAtMs.compareTo(a.createdAtMs);
        });

    // Group by date, preserving order.
    final groups = <String, List<Tx>>{};
    for (final tx in filtered) {
      groups.putIfAbsent(tx.date, () => []).add(tx);
    }

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        Text(
          s.t('nav_transactions'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 14),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: s.t('search_hint'),
            prefixIcon: const Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 12),
        GlassSegmented(
          labels: [
            s.t('filter_all'),
            s.t('expense'),
            s.t('income'),
            s.t('transfer'),
          ],
          index: _typeFilter == null ? 0 : _typeFilter!.index + 1,
          onChanged: (i) => setState(
            () => _typeFilter = i == 0 ? null : TxType.values[i - 1],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(s.t('filter_all')),
              selected: _accountFilter == null,
              onSelected: (_) => setState(() => _accountFilter = null),
            ),
            for (final account in c.data.accounts.where((a) => !a.archived))
              ChoiceChip(
                label: Text(s.displayName(account.name, account.nameKey)),
                selected: _accountFilter == account.id,
                onSelected: (_) => setState(() => _accountFilter = account.id),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (filtered.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.search_off_rounded,
              message: c.data.transactions.isEmpty
                  ? s.t('no_transactions')
                  : s.t('no_results'),
            ),
          )
        else
          for (final entry in groups.entries) ...[
            SectionTitle(
              formatDate(s, parseDateKey(entry.key), today: c.today),
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (final tx in entry.value)
                    Dismissible(
                      key: ValueKey(tx.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: AlignmentDirectional.centerEnd,
                        padding: const EdgeInsetsDirectional.only(end: 18),
                        decoration: BoxDecoration(
                          color: SarftiColors.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.delete_outline_rounded,
                          color: SarftiColors.danger,
                        ),
                      ),
                      onDismissed: (_) async {
                        final deleted = await c.deleteTransaction(tx.id);
                        if (!context.mounted || deleted == null) return;
                        showUndoSnackBar(
                          context,
                          message: s.t('deleted'),
                          undoLabel: s.t('undo'),
                          onUndo: () => c.restoreTransaction(deleted),
                        );
                      },
                      child: TxTile(
                        controller: c,
                        strings: s,
                        tx: tx,
                        showDate: false,
                        onTap: () =>
                            showAddTransaction(context, c, s, existing: tx),
                      ),
                    ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}
