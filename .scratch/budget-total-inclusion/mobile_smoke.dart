// Device-only fixture. Uses production widgets with a separate, persistent DB.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:my_little_budget/core/theme/app_theme.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/providers.dart';
import 'package:my_little_budget/features/budget/providers.dart';
import 'package:my_little_budget/features/budget/totals.dart';
import 'package:my_little_budget/features/home/providers.dart';
import 'package:my_little_budget/features/settings/statement_period.dart';
import 'package:my_little_budget/features/transactions/validation.dart';
import 'package:my_little_budget/ui/mobile/budget/mobile_budget_screen.dart';
import 'package:my_little_budget/ui/shared/overview_widgets.dart';
import 'package:my_little_budget/ui/shared/transaction_budget_preview.dart';

const month = '2026-11';
late int sampleAccount;
late int sampleCategory;

// Android may request a reminder refresh at startup. This budget fixture must
// acknowledge completion without opening the separate reminder app's database.
@pragma('vm:entry-point')
Future<void> reminderBackgroundEntry() async {
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('BUDGET_SMOKE_BACKGROUND_SKIPPED');
  await const MethodChannel(
    'com.my_little_budget/reminder_background',
  ).invokeMethod<void>('finished');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.ensureSemantics();
  final directory = await getApplicationDocumentsDirectory();
  final db = AppDatabase.forTesting(
    NativeDatabase(File('${directory.path}/budget_total_smoke_v1.sqlite')),
  );
  sampleAccount = (await db.accountsDao.getActiveAccounts()).first.id;
  sampleCategory = (await db.categoriesDao.getActiveCategories(
    'expense',
  )).first.id;
  if ((await db.budgetDao.listBudgetGroups(month)).isEmpty) {
    await db.budgetDao.createBudgetGroup(
      name: '생활비',
      month: month,
      amount: 300000,
      categoryIds: [sampleCategory],
    );
    await db.budgetDao.createBudgetGroup(
      name: '식비 별도 관리',
      month: month,
      amount: 100000,
      categoryIds: [sampleCategory],
    );
    await db.transactionsDao.saveTransaction(
      draft: TransactionDraft(
        type: 'expense',
        amount: 90000,
        occurredOn: '2026-11-20',
        occurredTime: '12:00',
        accountId: sampleAccount,
        categoryId: sampleCategory,
      ),
    );
  }
  Future<void> logState() async {
    final rows = await db.budgetDao.budgetGroupVsActual(month);
    final totals = BudgetTotals(rows);
    debugPrint(
      'BUDGET_SMOKE_STATE ${jsonEncode({
        'budget': totals.budget,
        'spent': totals.spent,
        'remaining': totals.remaining,
        'groups': [
          for (final r in rows) {'name': r.groupName, 'include': r.includeInTotal, 'budget': r.budgetAmount, 'spent': r.spentAmount},
        ],
      })}',
    );
  }

  await logState();
  db.tableUpdates().listen((_) => logState());
  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        statementPeriodProvider.overrideWith(SmokeStatementPeriod.new),
        budgetMonthProvider.overrideWith(
          (ref) => StatementMonthController(month),
        ),
        homeMonthProvider.overrideWith(
          (ref) => StatementMonthController(month),
        ),
      ],
      child: const SmokeApp(),
    ),
  );
}

class SmokeStatementPeriod extends StatementPeriodController {
  @override
  Future<StatementPeriod> build() async => const StatementPeriod();
}

class SmokeApp extends ConsumerStatefulWidget {
  const SmokeApp({super.key});
  @override
  ConsumerState<SmokeApp> createState() => _SmokeAppState();
}

class _SmokeAppState extends ConsumerState<SmokeApp> {
  var tab = 0;
  final amount = TextEditingController(text: '10000');
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(homeOverviewProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        appBar: AppBar(title: const Text('예산 실행 테스트')),
        body: tab == 0
            ? const MobileBudgetScreen()
            : tab == 1
            ? overview.when(
                data: (value) => SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: BudgetOverviewCard(
                      overview: value,
                      onBudget: () => setState(() => tab = 0),
                    ),
                  ),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text('$error'),
              )
            : SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TransactionBudgetPreview(
                    amountController: amount,
                    type: 'expense',
                    date: DateTime(2026, 11, 30),
                    accountId: sampleAccount,
                    categoryId: sampleCategory,
                  ),
                ),
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              label: '예산',
            ),
            NavigationDestination(icon: Icon(Icons.home_outlined), label: '홈'),
            NavigationDestination(
              icon: Icon(Icons.edit_outlined),
              label: '입력 미리보기',
            ),
          ],
        ),
      ),
    );
  }
}
