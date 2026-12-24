library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../logic.dart';
import '../models.dart';
import '../money.dart';
import 'common.dart';
import 'editors.dart';
import 'theme.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({
    super.key,
    required this.controller,
    required this.strings,
  });
  final AppController controller;
  final AppStrings strings;
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = widget.strings;
    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        Text(
          s.t('nav_budget'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 14),
        GlassSegmented(
          labels: [
            s.t('tab_budgets'),
            s.t('tab_commitments'),
            s.t('tab_goals'),
          ],
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 16),
        switch (_tab) {
          0 => _BudgetsTab(c: c, s: s),
          1 => _CommitmentsTab(c: c, s: s),
          _ => _GoalsTab(c: c, s: s),
        },
      ],
    );
  }
}

class _BudgetsTab extends StatelessWidget {
  const _BudgetsTab({required this.c, required this.s});
  final AppController c;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final cycle = c.cycle;
    final buckets = bucketTotals(c.data, cycle.start, cycle.endExclusive);
    final income = incomeInRange(c.data, cycle.start, cycle.endExclusive);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('bucket_split'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                s.t('bucket_target_hint'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              for (final bucket in Bucket.values) ...[
                Row(
                  children: [
                    Expanded(child: Text(s.t('bucket_${bucket.name}'))),
                    Text(
                      income > 0
                          ? '${(buckets[bucket]! * 100 ~/ income)}% · ${money(c, s, buckets[bucket]!)}'
                          : money(c, s, buckets[bucket]!),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedProgress(
                  ratio: income > 0 ? buckets[bucket]! / income : 0,
                  color: switch (bucket) {
                    Bucket.fixed => const Color(0xFF3E7CB1),
                    Bucket.flexible => SarftiColors.amber,
                    Bucket.savings => SarftiColors.green,
                  },
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        SectionTitle(s.t('budgets')),
        if (c.data.budgets.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.pie_chart_outline_rounded,
              message: s.t('no_budgets'),
            ),
          )
        else
          for (final budget in c.data.budgets) ...[
            _BudgetCard(c: c, s: s, budget: budget),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 6),
        PrimaryButton(
          label: s.t('add_budget'),
          icon: Icons.add_rounded,
          onPressed: () => showBudgetEditor(context, c, s),
        ),
      ],
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({required this.c, required this.s, required this.budget});
  final AppController c;
  final AppStrings s;
  final Budget budget;

  @override
  Widget build(BuildContext context) {
    final status = budgetStatus(c.data, budget, c.cycle);
    final category = c.data.categoryById(budget.categoryId);
    final color = status.isOver
        ? SarftiColors.danger
        : status.isNearLimit
        ? SarftiColors.amber
        : SarftiColors.green;
    return AppCard(
      onTap: () => showBudgetEditor(context, c, s, existing: budget),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconAvatar(
                icon: category?.icon ?? 'tag',
                colorValue: category?.colorValue ?? 0xFF6B7280,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  categoryName(c, s, budget.categoryId),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    status.isOver
                        ? '${s.t('over_by')} ${money(c, s, -status.remainingMinor)}'
                        : '${s.t('remaining')} ${money(c, s, status.remainingMinor)}',
                    maxLines: 1,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: status.isOver ? SarftiColors.danger : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedProgress(ratio: status.ratio, color: color),
          const SizedBox(height: 8),
          Text(
            s
                .t('spent_of')
                .replaceAll('{spent}', money(c, s, status.spentMinor))
                .replaceAll('{limit}', money(c, s, status.limitMinor)),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommitmentsTab extends StatelessWidget {
  const _CommitmentsTab({required this.c, required this.s});
  final AppController c;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final commitments = [...c.data.commitments]
      ..sort((a, b) {
        final da = nextOccurrence(
          a,
          c.today.subtract(const Duration(days: 3660)),
        );
        final db = nextOccurrence(
          b,
          c.today.subtract(const Duration(days: 3660)),
        );
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (commitments.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.event_note_rounded,
              message: s.t('no_commitments'),
            ),
          )
        else
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final commitment in commitments)
                  _CommitmentTile(c: c, s: s, commitment: commitment),
              ],
            ),
          ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: s.t('add_commitment'),
          icon: Icons.add_rounded,
          onPressed: () => showCommitmentEditor(context, c, s),
        ),
      ],
    );
  }
}

class _CommitmentTile extends StatelessWidget {
  const _CommitmentTile({
    required this.c,
    required this.s,
    required this.commitment,
  });
  final AppController c;
  final AppStrings s;
  final Commitment commitment;

  @override
  Widget build(BuildContext context) {
    final next = nextOccurrence(
      commitment,
      c.today.subtract(const Duration(days: 3660)),
    );
    final overdue = next != null && next.isBefore(c.today);
    final typeLabel = s.t(switch (commitment.type) {
      CommitmentType.bill => 'type_bill',
      CommitmentType.subscription => 'type_subscription',
      CommitmentType.installment => 'type_installment',
      CommitmentType.gameya => 'type_gameya',
      CommitmentType.debtIOwe => 'type_debt_i_owe',
      CommitmentType.debtOwedToMe => 'type_debt_owed_to_me',
    });
    final subtitle = <String>[
      typeLabel,
      s.t('freq_${commitment.frequency.name}'),
      if (next == null)
        s.t('finished')
      else
        '${s.t('next_due')}: ${formatDate(s, next, today: c.today)}',
      if (commitment.remainingInstallments != null)
        s
            .t('installments_left')
            .replaceAll('{n}', '${commitment.remainingInstallments}'),
    ].join(' · ');
    return PressScale(
      onTap: () => showCommitmentEditor(context, c, s, existing: commitment),
      semanticLabel: commitment.title,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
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
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: overdue
                          ? SarftiColors.danger
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(
                    c,
                    s,
                    commitment.isIncoming
                        ? commitment.amountMinor
                        : -commitment.amountMinor,
                    alwaysSign: true,
                  ),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: commitment.isIncoming ? SarftiColors.income : null,
                  ),
                ),
                if (next != null)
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
                    child: Text(
                      s.t(
                        commitment.isIncoming ? 'mark_received' : 'mark_paid',
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalsTab extends StatelessWidget {
  const _GoalsTab({required this.c, required this.s});
  final AppController c;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final goals = c.data.goals.where((g) => !g.archived).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (goals.isEmpty)
          AppCard(
            child: EmptyState(
              icon: Icons.flag_outlined,
              message: s.t('no_goals'),
            ),
          )
        else
          for (final goal in goals) ...[
            _GoalCard(c: c, s: s, goal: goal),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 6),
        PrimaryButton(
          label: s.t('add_goal'),
          icon: Icons.add_rounded,
          onPressed: () => showGoalEditor(context, c, s),
        ),
      ],
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.c, required this.s, required this.goal});
  final AppController c;
  final AppStrings s;
  final Goal goal;

  Future<void> _contribute(BuildContext context) async {
    final amountController = TextEditingController();
    String? accountId = c.data.accounts.isEmpty
        ? null
        : c.data.accounts.first.id;
    await showAppSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            24 + MediaQuery.of(context).padding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(title: '${s.t('add_saving')} · ${goal.name}'),
              const SizedBox(height: 16),
              AmountField(
                controller: amountController,
                label: s.t('amount'),
                suffix: c.settings.currency.symbol(s.arabic),
                autofocus: true,
              ),
              const SizedBox(height: 16),
              AccountChips(
                controller: c,
                strings: s,
                selectedId: accountId,
                onChanged: (id) => setState(() => accountId = id),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: s.t('save'),
                onPressed: () async {
                  final amount = parseAmountToMinor(
                    amountController.text,
                    c.settings.currency,
                  );
                  if (amount == null || amount <= 0 || accountId == null) {
                    return;
                  }
                  await c.contributeToGoal(
                    goal,
                    amountMinor: amount,
                    accountId: accountId!,
                  );
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
    amountController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final monthly = goalMonthlyReserve(goal, c.today);
    return AppCard(
      onTap: () => showGoalEditor(context, c, s, existing: goal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconAvatar(
                icon: goal.icon,
                colorValue: goal.colorValue,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  goal.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '${(goal.progress * 100).round()}%',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedProgress(ratio: goal.progress, color: Color(goal.colorValue)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.remainingMinor <= 0
                      ? s.t('goal_done')
                      : '${money(c, s, goal.savedMinor)} / ${money(c, s, goal.targetMinor)}'
                            '${monthly > 0 ? ' · ${s.t('monthly_needed').replaceAll('{amount}', money(c, s, monthly))}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _contribute(context),
                child: Text(s.t('add_saving')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
