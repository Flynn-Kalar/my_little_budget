import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../data/providers.dart';
import '../../data/daos/recurring_dao.dart';
import '../../data/daos/transaction_presets_dao.dart';
import '../accounts/providers.dart' as accounts_providers;
import 'package:my_little_budget/features/budget/providers.dart'
    as budget_providers;
import 'package:my_little_budget/features/stats/providers.dart'
    as stats_providers;
import 'package:my_little_budget/features/transactions/providers.dart'
    as transactions_providers;

final allCategoriesProvider = FutureProvider.autoDispose<List<Category>>(
  (ref) => ref.watch(categoriesDaoProvider).getAllCategories(),
);

final settingsTagsProvider = FutureProvider.autoDispose<List<Tag>>(
  (ref) => ref.watch(tagsDaoProvider).getTags(),
);

final settingsAccountsProvider = FutureProvider.autoDispose<List<Account>>(
  (ref) => ref.watch(accountsDaoProvider).getActiveAccounts(),
);

final settingsActiveCategoriesProvider =
    FutureProvider.autoDispose<List<Category>>(
      (ref) => ref.watch(categoriesDaoProvider).getActiveCategories(),
    );

final recurringItemsProvider =
    FutureProvider.autoDispose<List<RecurringListItem>>(
      (ref) => ref.watch(recurringDaoProvider).listRecurringTransactions(),
    );

const _presetOrderKey = 'transaction_preset_order';

Future<void> savePresetOrder(List<TransactionPresetListItem> items) async {
  final prefs = await SharedPreferences.getInstance();
  if (!await prefs.setStringList(_presetOrderKey, [
    for (final item in items) item.preset.uuid,
  ])) {
    throw StateError('프리셋 순서를 저장하지 못했습니다.');
  }
}

final transactionPresetItemsProvider =
    FutureProvider.autoDispose<List<TransactionPresetListItem>>((ref) async {
      final items = await ref
          .watch(transactionPresetsDaoProvider)
          .listPresets();
      final List<String>? order;
      try {
        final prefs = await SharedPreferences.getInstance();
        order = prefs.getStringList(_presetOrderKey);
      } on MissingPluginException {
        return items;
      }
      if (order == null || order.isEmpty) return items;
      // Keep new presets in name order after the saved items.
      final remaining = {for (final item in items) item.preset.uuid: item};
      return [
        for (final uuid in order) ?remaining.remove(uuid),
        ...remaining.values,
      ];
    });

void refreshCategories(WidgetRef ref) {
  ref.invalidate(transactions_providers.transactionsListProvider);
  ref.invalidate(accounts_providers.accountTransactionsProvider);
  ref.invalidate(accounts_providers.accountDetailCategoriesProvider);
  ref.invalidate(stats_providers.statsCategoryTransactionsProvider);
  ref.invalidate(stats_providers.statsTagTransactionsProvider);
  ref.invalidate(settingsTagsProvider);
  ref.invalidate(transactions_providers.allTagsProvider);
  ref.invalidate(transactions_providers.transactionTagSuggestionsProvider);
  ref.invalidate(allCategoriesProvider);
  ref.invalidate(settingsActiveCategoriesProvider);
  ref.invalidate(transactions_providers.activeCategoriesProvider);
  ref.invalidate(budget_providers.budgetExpenseCategoriesProvider);
  ref.invalidate(budget_providers.budgetRowsProvider);
  ref.invalidate(stats_providers.statsExpenseBreakdownProvider);
  ref.invalidate(stats_providers.yearlyExpenseByCategoryProvider);
}

void refreshTags(WidgetRef ref) {
  ref.invalidate(transactions_providers.transactionTagSuggestionsProvider);
  ref.invalidate(settingsTagsProvider);
  ref.invalidate(transactions_providers.allTagsProvider);
  ref.invalidate(transactions_providers.transactionsListProvider);
  ref.invalidate(stats_providers.statsTagBreakdownProvider);
  ref.invalidate(stats_providers.statsTagTransactionsProvider);
}

void refreshRecurring(WidgetRef ref) {
  ref.invalidate(recurringItemsProvider);
  ref.invalidate(transactions_providers.transactionsListProvider);
  ref.invalidate(transactions_providers.monthlySummaryProvider);
}

void refreshTransactionPresets(WidgetRef ref) {
  ref.invalidate(transactionPresetItemsProvider);
}
