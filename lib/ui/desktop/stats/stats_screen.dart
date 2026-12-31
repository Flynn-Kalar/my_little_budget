import '../../../features/settings/statement_period.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/date.dart';
import '../desktop_section.dart';
import '../../shared/stats_detail_actions.dart';
import '../../shared/stats_period_tabs.dart';
import '../../../core/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/daos/transactions_dao.dart';
import 'package:my_little_budget/features/stats/providers.dart';
import 'widgets/monthly_insight_card.dart';
import 'widgets/stats_month_nav.dart';

part 'expense_breakdown.dart';
part 'breakdown_detail.dart';
part 'monthly_trend.dart';

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(statsMonthProvider);
    final breakdown = ref.watch(statsExpenseBreakdownProvider);
    final trend = ref.watch(statsMonthlyTrendProvider);
    final selectedCategory = ref.watch(statsSelectedCategoryProvider);
    final selectedTag = ref.watch(statsSelectedTagProvider);
    final detailPanelOpen = ref.watch(statsDetailPanelOpenProvider);
    final selectedTransactions = ref.watch(statsCategoryTransactionsProvider);
    final tagBreakdown = ref.watch(statsTagBreakdownProvider);
    final tagTransactions = ref.watch(statsTagTransactionsProvider);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1100),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '통계',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                ),
                StatsPeriodTabs(
                  yearly: false,
                  onChanged: (yearly) {
                    if (yearly) context.go('/stats/yearly');
                  },
                ),
              ],
            ),
            SizedBox(height: 20),
            StatsMonthNav(month: month),
            SizedBox(height: 16),
            MonthlyInsightCard(breakdown: breakdown, trend: trend),
            const SizedBox(height: 12),
            SizedBox(width: 360, child: StatsDetailActions(month: month)),
            SizedBox(height: 16),
            breakdown.when(
              data: (rows) {
                final effectiveCategory =
                    selectedCategory ?? (rows.isEmpty ? null : rows.first);
                return DesktopSection(
                  minWidth: 700,
                  child: _ExpenseBreakdownCard(
                    rows: rows,
                    tagRows: tagBreakdown,
                    netAmount: _netForMonth(trend, month),
                    selectedCategoryId: effectiveCategory?.categoryId,
                    selectedTag: selectedTag,
                  ),
                );
              },
              loading: () => const _StatsCard(
                child: LinearProgressIndicator(minHeight: 3),
              ),
              error: (error, _) => _ErrorCard(message: error.toString()),
            ),
            if (detailPanelOpen)
              breakdown.maybeWhen(
                data: (rows) {
                  final effectiveCategory =
                      selectedCategory ?? (rows.isEmpty ? null : rows.first);
                  if (effectiveCategory == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: DesktopSection(
                      minWidth: 700,
                      child: _CategoryAndTagDetailCard(
                        category: effectiveCategory,
                        categoryRows: selectedTransactions,
                        tagRows: tagTransactions,
                        tagBreakdown: tagBreakdown,
                        selectedTag: selectedTag,
                        month: month,
                      ),
                    ),
                  );
                },
                orElse: () => const SizedBox.shrink(),
              ),
            SizedBox(height: 16),
            trend.when(
              data: (rows) =>
                  DesktopSection(minWidth: 960, child: _TrendCard(rows: rows)),
              loading: () => const _StatsCard(
                child: LinearProgressIndicator(minHeight: 3),
              ),
              error: (error, _) => _ErrorCard(message: error.toString()),
            ),
            SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

int? _netForMonth(AsyncValue<List<MonthlyTrendRow>> trend, String month) {
  return trend.maybeWhen(
    data: (rows) {
      return rows.isEmpty ? null : rows.last.net;
    },
    orElse: () => null,
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(message, style: TextStyle(color: context.desktopMuted)),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _StatsCard(
      child: Text(message, style: TextStyle(color: context.desktopExpense)),
    );
  }
}

class _ErrorInline extends StatelessWidget {
  const _ErrorInline({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Text(message, style: TextStyle(color: context.desktopExpense)),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: SizedBox(width: 10, height: 10),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

Color _parseColor(String hex, Color fallback) {
  final normalized = hex.replaceFirst('#', '');
  final value = int.tryParse(normalized, radix: 16);
  if (value == null) return fallback;
  return Color(0xFF000000 | value);
}
