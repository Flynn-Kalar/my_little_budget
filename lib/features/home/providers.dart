import '../settings/statement_period.dart';
import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/date.dart';
import '../../data/daos/budget_dao.dart';
import '../../data/daos/transactions_dao.dart';
import '../../data/providers.dart';
import '../budget/totals.dart';

final homeMonthProvider =
    StateNotifierProvider<StatementMonthController, String>(
      createStatementMonthController,
    );

class HomeOverview {
  const HomeOverview(this.summary, this.budgets, this.recent);
  final MonthlySummary summary;
  final List<BudgetVsActual> budgets;
  final List<TransactionRow> recent;

  BudgetTotals get totals => BudgetTotals(budgets);
  int get budget => totals.budget;
  int get spent => totals.spent;
  int get remaining => budget - spent;
}

final homeOverviewProvider = StreamProvider.autoDispose<HomeOverview>((ref) {
  final month = ref.watch(homeMonthProvider);
  final policyFuture = ref.watch(statementPeriodProvider.future);
  final db = ref.watch(appDatabaseProvider);
  final transactions = ref.watch(transactionsDaoProvider);
  final budget = ref.watch(budgetDaoProvider);
  // Observe writes directly, including sync, without retaining another page's
  // filtered or month-specific caches.
  final changes = Stream<void>.multi((controller) {
    final subscription = db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.transactions,
            db.accounts,
            db.categories,
            db.tags,
            db.transactionTags,
            db.budgetGroups,
            db.budgetGroupCategories,
            db.monthlyIncome,
          ]),
        )
        .listen((_) => controller.add(null), onError: controller.addError);
    controller.onCancel = subscription.cancel;
    controller.add(null);
  });
  return changes.asyncMap((_) async {
    final period = (await policyFuture).range(month);
    final results = await Future.wait<Object>([
      transactions.monthlySummary(month, period: period),
      budget.budgetGroupVsActual(month, period: period),
      transactions.listTransactionsByMonth(month, period: period),
    ]);
    final rows = results[2] as List<TransactionRow>;
    final today = currentDateKey();
    final recent =
        rows.where((row) => row.occurredOn.compareTo(today) <= 0).toList()
          ..sort((a, b) {
            final date = b.occurredOn.compareTo(a.occurredOn);
            if (date != 0) return date;
            final time = b.occurredTime.compareTo(a.occurredTime);
            return time != 0 ? time : b.id.compareTo(a.id);
          });
    return HomeOverview(
      results[0] as MonthlySummary,
      results[1] as List<BudgetVsActual>,
      recent.take(5).toList(),
    );
  });
});
