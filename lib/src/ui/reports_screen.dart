library;

import 'package:flutter/material.dart';

import '../controller.dart';
import '../l10n.dart';
import '../logic.dart';
import 'charts.dart';
import 'common.dart';
import 'theme.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({
    super.key,
    required this.controller,
    required this.strings,
  });
  final AppController controller;
  final AppStrings strings;
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _range = 0; // 0 cycle, 1 month, 2 last 30 days
  late DateTime _calendarMonth = DateTime(
    widget.controller.today.year,
    widget.controller.today.month,
  );

  (DateTime, DateTime) get _bounds {
    final c = widget.controller;
    return switch (_range) {
      0 => (c.cycle.start, c.cycle.endExclusive),
      1 => (
        DateTime(c.today.year, c.today.month, 1),
        DateTime(c.today.year, c.today.month + 1, 1),
      ),
      _ => (
        c.today.subtract(const Duration(days: 29)),
        c.today.add(const Duration(days: 1)),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = widget.strings;
    final (start, end) = _bounds;
    final breakdown = categoryBreakdown(c.data, start, end);
    final totalExpense = expenseInRange(c.data, start, end);
    final totalIncome = incomeInRange(c.data, start, end);
    final months = monthlyTotals(c.data, c.today, 6);
    final trend = dailyExpenseTrend(c.data, c.today, 30);
    final hasData = c.data.transactions.isNotEmpty;

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        Text(
          s.t('nav_reports'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 14),
        GlassSegmented(
          labels: [s.t('this_cycle'), s.t('this_month'), s.t('last_30_days')],
          index: _range,
          onChanged: (i) => setState(() => _range = i),
        ),
        const SizedBox(height: 16),
        if (!hasData)
          AppCard(
            child: EmptyState(
              icon: Icons.bar_chart_rounded,
              message: s.t('no_report_data'),
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  label: s.t('income'),
                  value: money(c, s, totalIncome),
                  color: SarftiColors.income,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStat(
                  label: s.t('expense'),
                  value: money(c, s, totalExpense),
                  color: SarftiColors.expense,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryStat(
                  label: s.t('net'),
                  value: money(c, s, totalIncome - totalExpense),
                  color: SarftiColors.green,
                ),
              ),
            ],
          ),
          SectionTitle(s.t('report_breakdown')),
          AppCard(
            child: breakdown.isEmpty
                ? EmptyState(
                    icon: Icons.pie_chart_outline_rounded,
                    message: s.t('no_report_data'),
                  )
                : Column(
                    children: [
                      DonutChart(
                        slices: [
                          for (final item in breakdown)
                            DonutSlice(
                              item.totalMinor,
                              Color(
                                c.data
                                        .categoryById(item.categoryId)
                                        ?.colorValue ??
                                    0xFF6B7280,
                              ),
                            ),
                        ],
                        centerLabel: s.t('expense'),
                        centerValue: money(c, s, totalExpense),
                      ),
                      const SizedBox(height: 16),
                      for (final item in breakdown.take(8))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(
                                    c.data
                                            .categoryById(item.categoryId)
                                            ?.colorValue ??
                                        0xFF6B7280,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  categoryName(c, s, item.categoryId),
                                ),
                              ),
                              Text(
                                totalExpense > 0
                                    ? '${(item.totalMinor * 100 ~/ totalExpense)}%'
                                    : '0%',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                money(c, s, item.totalMinor),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          SectionTitle(s.t('report_trend')),
          AppCard(child: TrendArea(values: trend)),
          SectionTitle(s.t('report_monthly')),
          AppCard(
            child: GroupedBars(
              labels: [
                for (final m in months)
                  monthName(
                    s,
                    m.month,
                  ).substring(0, monthName(s, m.month).length.clamp(0, 4)),
              ],
              income: [for (final m in months) m.incomeMinor],
              expense: [for (final m in months) m.expenseMinor],
            ),
          ),
          SectionTitle(s.t('report_top')),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: breakdown.isEmpty
                ? EmptyState(
                    icon: Icons.leaderboard_outlined,
                    message: s.t('no_report_data'),
                  )
                : Column(
                    children: [
                      for (final (index, item) in breakdown.take(5).indexed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: SarftiColors.green,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  categoryName(c, s, item.categoryId),
                                ),
                              ),
                              Text(
                                money(c, s, item.totalMinor),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          SectionTitle(s.t('report_calendar')),
          AppCard(child: _calendar(context)),
        ],
      ],
    );
  }

  Widget _calendar(BuildContext context) {
    final c = widget.controller;
    final s = widget.strings;
    final year = _calendarMonth.year;
    final month = _calendarMonth.month;
    final data = calendarMonth(c.data, year, month);
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // Monday-first offset.
    final offset = firstDay.weekday - 1;
    final weekdays = s.t('weekdays_short').split(',');
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () =>
                  setState(() => _calendarMonth = DateTime(year, month - 1)),
              icon: Icon(
                isRtl
                    ? Icons.chevron_right_rounded
                    : Icons.chevron_left_rounded,
              ),
            ),
            Expanded(
              child: Text(
                '${monthName(s, month)} $year',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              onPressed: () =>
                  setState(() => _calendarMonth = DateTime(year, month + 1)),
              icon: Icon(
                isRtl
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final day in weekdays)
              Expanded(
                child: Text(
                  day,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 0.82,
          ),
          itemCount: offset + daysInMonth,
          itemBuilder: (context, index) {
            if (index < offset) return const SizedBox.shrink();
            final day = index - offset + 1;
            final key =
                '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
            final totals = data[key];
            final isToday =
                c.today.year == year &&
                c.today.month == month &&
                c.today.day == day;
            final dark = Theme.of(context).brightness == Brightness.dark;
            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: isToday
                    ? SarftiColors.green.withValues(alpha: 0.16)
                    : (dark
                          ? Colors.white.withValues(alpha: 0.04)
                          : Colors.black.withValues(alpha: 0.03)),
                border: isToday
                    ? Border.all(color: SarftiColors.green, width: 1.4)
                    : null,
              ),
              padding: const EdgeInsets.all(3),
              child: Column(
                children: [
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  if (totals != null && totals.$2 > 0)
                    Text(
                      _compact(totals.$2),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: SarftiColors.expense,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (totals != null && totals.$1 > 0)
                    Text(
                      _compact(totals.$1),
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: SarftiColors.income,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  String _compact(int minor) {
    final currency = widget.controller.settings.currency;
    final major = minor ~/ currency.minorPerMajor;
    if (major >= 10000) return '${major ~/ 1000}k';
    return '$major';
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: color,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
