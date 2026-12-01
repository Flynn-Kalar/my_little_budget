import '../../data/daos/budget_dao.dart';

/// Overall budget totals. Exclusion affects both allocation and spending;
/// the original rows remain available for individual tracking and warnings.
class BudgetTotals {
  BudgetTotals(Iterable<BudgetVsActual> rows) {
    for (final row in rows) {
      if (row.includeInTotal) {
        budget += row.budgetAmount;
        spent += row.spentAmount;
        includedCount++;
      } else {
        excludedCount++;
      }
    }
  }

  int budget = 0;
  int spent = 0;
  int includedCount = 0;
  int excludedCount = 0;
  int get remaining => budget - spent;

  String get exclusionNotice => includedCount == 0
      ? '전체 예산에 포함된 그룹이 없습니다.'
      : '$excludedCount개 그룹의 예산·사용액은 합계에서 제외됩니다.';
}
