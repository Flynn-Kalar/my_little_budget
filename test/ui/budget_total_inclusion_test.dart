import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_little_budget/core/money.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/daos/transactions_dao.dart';
import 'package:my_little_budget/data/providers.dart';
import 'package:my_little_budget/features/budget/providers.dart';
import 'package:my_little_budget/features/home/providers.dart';
import 'package:my_little_budget/features/settings/statement_period.dart';
import 'package:my_little_budget/ui/desktop/budget/budget_screen.dart';
import 'package:my_little_budget/ui/mobile/budget/mobile_budget_screen.dart';
import 'package:my_little_budget/ui/shared/budget_total_switch.dart';
import 'package:my_little_budget/ui/shared/overview_widgets.dart';

void main() {
  late AppDatabase db;
  late int category;
  late String categoryName;
  late int account;
  const month = '2026-11';
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final cat = (await db.categoriesDao.getActiveCategories('expense')).first;
    category = cat.id;
    categoryName = cat.name;
    account = (await db.accountsDao.getActiveAccounts()).first.id;
  });
  tearDown(() => db.close());

  Future<void> boot(WidgetTester tester, bool mobile) async {
    await tester.binding.setSurfaceSize(
      mobile ? const Size(390, 844) : const Size(1100, 900),
    );
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          budgetMonthProvider.overrideWith(
            (ref) => StatementMonthController(month),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: mobile ? const MobileBudgetScreen() : const BudgetScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final mobile in [false, true]) {
    final layout = mobile ? 'mobile' : 'desktop';
    testWidgets(
      '$layout rejects duplicate and blank names without partial edits',
      (tester) async {
        for (final name in ['생활비', '여행비']) {
          await db.budgetDao.createBudgetGroup(
            name: name,
            month: month,
            amount: 30000,
            categoryIds: [category],
          );
        }
        await boot(tester, mobile);
        await press(
          tester,
          find.byTooltip(mobile ? '예산 수정' : '예산 그룹 수정').first,
        );
        final field = find.byKey(const ValueKey('budget-group-name'));
        final original = tester.widget<TextField>(field).controller!.text;
        await press(tester, find.byType(BudgetTotalSwitch));
        for (final invalid in ['   ', original == '생활비' ? '여행비' : '생활비']) {
          await tester.enterText(field, invalid);
          await press(tester, find.widgetWithText(FilledButton, '저장'));
          expect(
            tester.widget<TextField>(field).decoration!.errorText,
            isNotNull,
          );
          final rows = await db.budgetDao.listBudgetGroups(month);
          expect(rows.map((r) => r.name), unorderedEquals(['생활비', '여행비']));
          expect(rows.every((r) => r.includeInTotal), isTrue);
        }
      },
    );
    for (final mode in ['fixed', 'percentage', 'account']) {
      testWidgets(
        '$layout $mode edit excludes, cancels and re-includes budget',
        (tester) async {
          await db.budgetDao.setMonthlyExpectedIncome(month, 1000000);
          await db.budgetDao.createBudgetGroup(
            name: '테스트 예산',
            month: month,
            amount: 123000,
            categoryIds: mode == 'account' ? [] : [category],
            accountId: mode == 'account' ? account : null,
            percentage: mode == 'percentage' ? 10 : null,
          );
          await boot(tester, mobile);
          final edit = find.byTooltip(mobile ? '예산 수정' : '예산 그룹 수정');
          await press(tester, edit);
          final nameField = find.byKey(const ValueKey('budget-group-name'));
          expect(
            tester.widget<TextField>(nameField).controller!.text,
            '테스트 예산',
          );
          await tester.enterText(nameField, '  변경 예산  ');
          expect(
            tester
                .widget<BudgetTotalSwitch>(find.byType(BudgetTotalSwitch))
                .value,
            isTrue,
          );
          await press(tester, find.byType(BudgetTotalSwitch));
          await press(tester, find.widgetWithText(FilledButton, '저장'));
          final renamed = (await db.budgetDao.listBudgetGroups(month)).single;
          expect(renamed.name, '변경 예산');
          expect(renamed.accountId, mode == 'account' ? account : null);
          expect(renamed.percentage, mode == 'percentage' ? 10 : null);
          if (mode != 'account') expect(renamed.categories.single.id, category);
          if (mode == 'fixed') expect(renamed.amount, 123000);
          expect(
            (await db.budgetDao.listBudgetGroups(month)).single.includeInTotal,
            isFalse,
          );
          expect(find.text('전체 예산 제외'), findsOneWidget);
          expect(find.text('전체 예산에 포함된 그룹이 없습니다.'), findsOneWidget);
          await press(tester, edit);
          expect(tester.widget<TextField>(nameField).controller!.text, '변경 예산');
          await tester.enterText(nameField, '취소할 이름');
          expect(
            tester
                .widget<BudgetTotalSwitch>(find.byType(BudgetTotalSwitch))
                .value,
            isFalse,
          );
          await press(tester, find.byType(BudgetTotalSwitch));
          await press(tester, find.widgetWithText(TextButton, '취소'));
          expect(
            (await db.budgetDao.listBudgetGroups(month)).single.name,
            '변경 예산',
          );
          expect(
            (await db.budgetDao.listBudgetGroups(month)).single.includeInTotal,
            isFalse,
          );
          await press(tester, edit);
          await press(tester, find.byType(BudgetTotalSwitch));
          await press(tester, find.widgetWithText(FilledButton, '저장'));
          expect(
            (await db.budgetDao.listBudgetGroups(month)).single.includeInTotal,
            isTrue,
          );
          expect(find.text('전체 예산 제외'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('$layout creates excluded budget', (tester) async {
      await boot(tester, mobile);
      await press(
        tester,
        mobile ? find.byTooltip('예산 추가') : find.text('예산 그룹 추가'),
      );
      await tester.enterText(find.byType(TextField).first, '새 예산');
      await press(tester, find.byType(BudgetTotalSwitch));
      await press(tester, find.widgetWithText(FilterChip, categoryName));
      await press(tester, find.widgetWithText(FilledButton, '저장'));
      final row = (await db.budgetDao.listBudgetGroups(month)).single;
      expect(row.name, '새 예산');
      expect(row.includeInTotal, isFalse);
      expect(row.categories.single.id, category);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'home uses included totals and explains all excluded without hiding budgets',
    (tester) async {
      final includedId = await db.budgetDao.createBudgetGroup(
        name: '생활비',
        month: month,
        amount: 123000,
        categoryIds: [category],
      );
      await db.budgetDao.createBudgetGroup(
        name: '별도 관리',
        month: month,
        amount: 77000,
        categoryIds: [category],
        includeInTotal: false,
      );
      Future<void> showOverview() async {
        final rows = await db.budgetDao.budgetGroupVsActual(month);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BudgetOverviewCard(
                overview: HomeOverview(
                  const MonthlySummary(0, 0),
                  rows,
                  const [],
                ),
                onBudget: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await showOverview();
      expect(find.text(formatKRW(123000)), findsOneWidget);
      expect(find.text('1개 그룹의 예산·사용액은 합계에서 제외됩니다.'), findsOneWidget);
      await db.budgetDao.updateBudgetGroupIncludeInTotal(includedId, false);
      await showOverview();
      expect(find.text('전체 예산에 포함된 그룹이 없습니다.'), findsOneWidget);
      expect(find.text('예산 보기 · 조정'), findsOneWidget);
      expect(find.text('예산을 설정해 보세요'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
