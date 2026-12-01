import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_little_budget/data/backup.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/daos/transactions_dao.dart';
import 'package:my_little_budget/data/local_sync_store.dart';
import 'package:my_little_budget/data/sync_models.dart';
import 'package:my_little_budget/features/budget/entry_preview.dart';
import 'package:my_little_budget/features/budget/totals.dart';
import 'package:my_little_budget/features/home/providers.dart';
import 'package:my_little_budget/features/settings/statement_period.dart';
import 'package:my_little_budget/features/transactions/validation.dart';

void main() {
  late AppDatabase db;
  late int category;
  late int account;
  const month = '2026-11';

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    category = (await db.categoriesDao.getActiveCategories('expense')).first.id;
    account = (await db.accountsDao.getActiveAccounts()).first.id;
  });
  tearDown(() => db.close());

  test(
    'excluded overlapping budget keeps spending, preview and alerts but not totals',
    () async {
      await db.budgetDao.createBudgetGroup(
        name: '생활비',
        month: month,
        amount: 300000,
        categoryIds: [category],
      );
      final excludedId = await db.budgetDao.createBudgetGroup(
        name: '식비 별도 관리',
        month: month,
        amount: 100000,
        categoryIds: [category],
        includeInTotal: false,
      );
      final draft = TransactionDraft(
        type: 'expense',
        amount: 90000,
        occurredOn: '2026-11-20',
        occurredTime: '12:00',
        accountId: account,
        categoryId: category,
      );
      await db.transactionsDao.saveTransaction(draft: draft);
      final rows = await db.budgetDao.budgetGroupVsActual(month);
      final overview = HomeOverview(
        const MonthlySummary(0, 90000),
        rows,
        const [],
      );
      expect(rows.length, 2);
      expect(rows.map((r) => r.spentAmount), everyElement(90000));
      expect(overview.budget, 300000);
      expect(overview.spent, 90000);
      expect(overview.remaining, 210000);
      expect(overview.totals.excludedCount, 1);
      expect(
        previewEntryBudgets(
          rows: rows,
          draft: draft,
          policy: const StatementPeriod(),
          today: DateTime(2026, 11, 20),
        ).map((p) => p.row.groupId),
        contains(excludedId),
      );
      expect(
        (await db.budgetDao.budgetLimitWarningsFor(
          draft,
        )).map((w) => w.groupId),
        contains(excludedId),
      );

      await db.budgetDao.updateBudgetGroupIncludeInTotal(excludedId, true);
      final included = BudgetTotals(
        await db.budgetDao.budgetGroupVsActual(month),
      );
      expect(included.budget, 400000);
      expect(included.spent, 180000);
      expect(included.excludedCount, 0);
      for (final row in rows) {
        await db.budgetDao.updateBudgetGroupIncludeInTotal(row.groupId, false);
      }
      final allExcluded = BudgetTotals(
        await db.budgetDao.budgetGroupVsActual(month),
      );
      expect(
        [allExcluded.budget, allExcluded.spent, allExcluded.remaining],
        [0, 0, 0],
      );
      expect(allExcluded.includedCount, 0);
      expect(allExcluded.excludedCount, 2);
      expect(BudgetTotals([]).remaining, 0);
    },
  );

  test(
    'month copy preserves exclusion for fixed, percentage and account budgets',
    () async {
      await db.budgetDao.setMonthlyExpectedIncome(month, 1000000);
      for (final mode in ['fixed', 'percentage', 'account']) {
        await db.budgetDao.createBudgetGroup(
          name: mode,
          month: month,
          amount: 100000,
          includeInTotal: false,
          categoryIds: mode == 'account' ? [] : [category],
          accountId: mode == 'account' ? account : null,
          percentage: mode == 'percentage' ? 10 : null,
          carryForward: true,
        );
      }
      expect(
        await db.budgetDao.copyBudgetGroupsWithCarryforward(month, '2026-12'),
        3,
      );
      final copies = await db.budgetDao.listBudgetGroups('2026-12');
      expect(copies.map((r) => r.includeInTotal), everyElement(false));
      expect(copies.singleWhere((r) => r.name == 'fixed').adjustment, 100000);
      expect(copies.singleWhere((r) => r.name == 'account').accountId, account);
    },
  );

  test(
    'backup restores false and old backups default to included; accepts 0/1',
    () async {
      await db.budgetDao.createBudgetGroup(
        name: '식비',
        month: month,
        amount: 100000,
        categoryIds: [category],
        includeInTotal: false,
      );
      final backup = await db.backupDao.exportBackup();
      final parsed = parseBackup(backup.toJsonString());
      expect(parsed.isOk, isTrue, reason: parsed.error);
      await db.backupDao.importBackup(parsed.backup!);
      expect(
        (await db.budgetDao.listBudgetGroups(month)).single.includeInTotal,
        isFalse,
      );
      final json = backup.toJson();
      final group =
          ((json['data'] as Map)['budgetGroups'] as List).single as Map;
      group.remove('includeInTotal');
      final legacy = parseBackup(jsonEncode(json));
      expect(legacy.isOk, isTrue, reason: legacy.error);
      await db.backupDao.importBackup(legacy.backup!);
      expect(
        (await db.budgetDao.listBudgetGroups(month)).single.includeInTotal,
        isTrue,
      );
      for (final number in [0, 1]) {
        group['includeInTotal'] = number;
        expect(
          parseBackup(
            jsonEncode(json),
          ).backup!.budgetGroups.single.includeInTotal,
          number == 1,
        );
      }
    },
  );

  test(
    'sync round-trips choice and old clients preserve existing choice',
    () async {
      final id = await db.budgetDao.createBudgetGroup(
        name: 'sync',
        month: month,
        amount: 100000,
        includeInTotal: false,
      );
      final source = (await db.select(db.budgetGroups).get()).singleWhere(
        (g) => g.id == id,
      );
      final store = LocalSyncStore(db);
      final payload = (await store.buildPayload('budget_groups', source.uuid))!;
      expect(payload['include_in_total'], isFalse);
      final target = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(target.close);
      final targetStore = LocalSyncStore(target);
      Future<int> receive(
        String uuid,
        Map<String, Object?> data,
        int revision,
      ) => targetStore.applyRemotePage(
        entity: 'budget_groups',
        rows: [
          RemoteSyncRow(
            uuid: uuid,
            payload: data,
            updatedAt: DateTime.utc(2030, 1, revision).toIso8601String(),
            deletedAt: null,
            revision: revision,
          ),
        ],
        bootstrap: true,
      );
      await receive(source.uuid, payload, 1);
      expect(
        (await target.select(target.budgetGroups).get()).single.includeInTotal,
        isFalse,
      );
      final oldPayload = {...payload}..remove('include_in_total');
      await receive(source.uuid, oldPayload, 2);
      expect(
        (await target.select(target.budgetGroups).get()).single.includeInTotal,
        isFalse,
      );
      await receive('old-client-new-budget', {
        ...oldPayload,
        'name': 'legacy',
      }, 3);
      expect(
        (await target.select(target.budgetGroups).get())
            .singleWhere((g) => g.name == 'legacy')
            .includeInTotal,
        isTrue,
      );
      await receive(source.uuid, {...payload, 'include_in_total': true}, 4);
      expect(
        (await target.select(target.budgetGroups).get())
            .singleWhere((g) => g.name == 'sync')
            .includeInTotal,
        isTrue,
      );
    },
  );
}
