library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import 'add_transaction.dart';
import 'common.dart';
import 'theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.strings,
    required this.onOpenSettings,
    required this.onSeeAllTransactions,
  });

  final AppController controller;
  final AppStrings strings;
  final VoidCallback onOpenSettings;
  final VoidCallback onSeeAllTransactions;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = strings;
    final safe = safeToSpend(c.data, c.today);
    final cycle = safe.cycle;
    final income = incomeInRange(c.data, cycle.start, cycle.endExclusive);
    final expense = expenseInRange(c.data, cycle.start, cycle.endExclusive);
    final upcoming = <(Commitment, DateTime)>[
      for (final pair in upcomingCommitments(
        c.data,
        c.today,
        c.today.add(const Duration(days: 31)),
      ))
        pair,
    ];
    // Overdue first.
    final overdue = c.data.commitments
        .where((cm) => cm.active && !cm.isIncoming && isOverdue(cm, c.today))
        .toList();
    final recent = [...c.data.transactions]
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.createdAtMs.compareTo(a.createdAtMs);
      });

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.appName,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    s.t('tagline'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            PressScale(
              onTap: onOpenSettings,
              semanticLabel: s.t('settings'),
              child: GlassSurface(
                borderRadius: 999,
                padding: const EdgeInsets.all(11),
                child: const Icon(Icons.settings_rounded, size: 22),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // Safe-to-spend hero.
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [SarftiColors.green, SarftiColors.deepGreen],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x440E7C5B),
                blurRadius: 28,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.t('safe_to_spend'),
                      style: const TextStyle(
                        color: Color(0xCCFFF6E5),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  PressScale(
                    onTap: () => _showSafeExplain(context, safe),
                    semanticLabel: s.t('safe_explain'),
                    child: const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xCCFFF6E5),
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                money(c, s, safe.dailyMinor),
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: SarftiColors.cream,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${safe.daysLeft} ${s.t('days_left')} · ${s.t('cycle_until')} ${formatDate(s, cycle.lastDay, today: c.today)}',
                style: const TextStyle(color: Color(0xB3FFF6E5)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _HeroStat(
                      label: s.t('income_cycle'),
                      value: money(c, s, income),
                      icon: Icons.arrow_downward_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _HeroStat(
                      label: s.t('expense_cycle'),
                      value: money(c, s, expense),
                      icon: Icons.arrow_upward_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        SectionTitle(
          s.t('accounts'),
          trailing: Text(
            money(c, s, totalBalance(c.data)),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        SizedBox(
          height: 104,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: c.data.accounts.where((a) => !a.archived).length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final accounts =
                  c.data.accounts.where((a) => !a.archived).toList()
                    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
              final account = accounts[i];
              return SizedBox(
                width: 168,
                child: AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconAvatar(
                        icon: account.icon,
                        colorValue: account.colorValue,
                        size: 36,
                      ),
                      const Spacer(),
                      Text(
                        s.displayName(account.name, account.nameKey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        money(c, s, accountBalance(c.data, account.id)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SectionTitle(s.t('upcoming')),
        if (overdue.isEmpty && upcoming.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.event_available_rounded,
              message: s.t('no_upcoming'),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final commitment in overdue)
                  _CommitmentRow(
                    controller: c,
                    strings: s,
                    commitment: commitment,
                    due: nextOccurrence(
                      commitment,
                      c.today.subtract(const Duration(days: 3660)),
                    )!,
                    overdue: true,
                  ),
                for (final (commitment, due) in upcoming.take(5))
                  _CommitmentRow(
                    controller: c,
                    strings: s,
                    commitment: commitment,
                    due: due,
                    overdue: false,
                  ),
              ],
            ),
          ),
        SectionTitle(
          s.t('recent'),
          trailing: TextButton(
            onPressed: onSeeAllTransactions,
            child: Text(s.t('see_all')),
          ),
        ),
        if (recent.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.receipt_long_rounded,
              message: s.t('no_transactions'),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final tx in recent.take(6))
                  TxTile(
                    controller: c,
                    strings: s,
                    tx: tx,
                    onTap: () =>
                        showAddTransaction(context, c, s, existing: tx),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  void _showSafeExplain(BuildContext context, SafeToSpend safe) {
    final c = controller;
    final s = strings;
    showAppSheet<void>(
      context,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(title: s.t('safe_explain')),
            const SizedBox(height: 16),
            _ExplainRow(s.t('liquid_balance'), money(c, s, safe.liquidMinor)),
            _ExplainRow(
              s.t('reserved_commitments'),
              money(c, s, -safe.reservedCommitmentsMinor),
            ),
            _ExplainRow(
              s.t('reserved_goals'),
              money(c, s, -safe.reservedGoalsMinor),
            ),
            const Divider(height: 28),
            _ExplainRow(
              s.t('available_until_payday'),
              money(c, s, safe.availableMinor),
              bold: true,
            ),
            _ExplainRow(
              '${safe.daysLeft} ${s.t('days_left')}',
              money(c, s, safe.dailyMinor),
              bold: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExplainRow extends StatelessWidget {
  const _ExplainRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      fontSize: 15,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Colors.white.withValues(alpha: 0.13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: SarftiColors.amber),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xB3FFF6E5),
                    fontSize: 11.5,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: SarftiColors.cream,
                    fontWeight: FontWeight.w800,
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

class _CommitmentRow extends StatelessWidget {
  const _CommitmentRow({
    required this.controller,
    required this.strings,
    required this.commitment,
    required this.due,
    required this.overdue,
  });

  final AppController controller;
  final AppStrings strings;
  final Commitment commitment;
  final DateTime due;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = strings;
    final days = due.difference(c.today).inDays;
    final dueLabel = overdue
        ? s.t('overdue')
        : days == 0
        ? s.t('due_today')
        : s.t('due_in_days').replaceAll('{n}', '$days');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          IconAvatar(
            icon: switch (commitment.type) {
              CommitmentType.bill => 'bolt',
              CommitmentType.subscription => 'film',
              CommitmentType.installment => 'bag',
              CommitmentType.gameya => 'people',
              CommitmentType.debtIOwe => 'wallet',
              CommitmentType.debtOwedToMe => 'plus',
            },
            colorValue: overdue ? 0xFFD6455B : 0xFFB7791F,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  commitment.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '$dueLabel · ${formatDate(s, due, today: c.today)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: overdue
                        ? SarftiColors.danger
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: overdue ? FontWeight.w700 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(c, s, commitment.amountMinor),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () async {
                  final accountId =
                      commitment.accountId ??
                      (c.data.accounts.isEmpty
                          ? null
                          : c.data.accounts.first.id);
                  if (accountId == null) return;
                  await c.payCommitment(
                    commitment,
                    accountId: accountId,
                    strings: s,
                  );
                },
                child: Text(s.t(commitment.isIncoming ? 'receive' : 'pay')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
