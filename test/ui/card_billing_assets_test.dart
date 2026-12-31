import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_little_budget/core/money.dart';
import 'package:my_little_budget/data/database.dart';
import 'package:my_little_budget/data/providers.dart';
import 'package:my_little_budget/features/accounts/validation.dart';
import 'package:my_little_budget/features/settings/statement_period.dart';
import 'package:my_little_budget/features/transactions/validation.dart';
import 'package:my_little_budget/ui/desktop/accounts/accounts_screen.dart';
import 'package:my_little_budget/ui/desktop/accounts/account_detail_screen.dart';
import 'package:my_little_budget/ui/desktop/accounts/widgets/account_form_dialog.dart';
import 'package:my_little_budget/ui/mobile/accounts/mobile_accounts_screen.dart';
import 'package:my_little_budget/ui/mobile/accounts/mobile_account_detail_screen.dart';
import 'package:my_little_budget/ui/mobile/mobile_widgets.dart';

void main() {
  final today = DateTime(2026, 11, 10);
  Future<({AppDatabase db, Account card})> seed({
    bool configured = true,
    bool reportedAmounts = false,
  }) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final accounts = await db.accountsDao.getActiveAccounts();
    final card = accounts.firstWhere((a) => a.kind == 'card');
    final bank = accounts.firstWhere((a) => a.kind == 'bank');
    await db.accountsDao.saveAccount(
      id: card.id,
      currentBalance: 0,
      asOf: today,
      draft: AccountDraft(
        name: card.name,
        kind: 'card',
        initialBalance: 0,
        color: card.color,
        excludeFromTotal: false,
        isInvestment: false,
        cardPaymentDay: configured ? 14 : null,
        cardClosingDay: configured ? 31 : null,
        cardPaymentAccountUuid: configured ? bank.uuid : null,
      ),
    );
    final category = (await db.categoriesDao.getActiveCategories(
      'expense',
    )).first;
    for (final entry in [
      if (!reportedAmounts) ('2026-10-31', 100000),
      ('2026-11-05', reportedAmounts ? 431210 : 30000),
      ('2026-11-20', reportedAmounts ? 48000 : 50000),
    ]) {
      await db.transactionsDao.saveTransaction(
        draft: TransactionDraft(
          type: 'expense',
          amount: entry.$2,
          occurredOn: entry.$1,
          occurredTime: '12:00',
          accountId: card.id,
          categoryId: category.id,
        ),
      );
    }
    if (reportedAmounts) {
      await db.transactionsDao.saveTransaction(
        draft: TransactionDraft(
          type: 'transfer',
          amount: 11368,
          occurredOn: '2026-10-31',
          occurredTime: '00:00',
          fromAccountId: bank.id,
          toAccountId: card.id,
        ),
      );
    }
    return (db: db, card: card);
  }

  Future<void> pump(
    WidgetTester tester,
    AppDatabase db,
    Widget body,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          statementTodayProvider.overrideWithValue(today),
        ],
        child: MaterialApp(home: Scaffold(body: body)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await db.close();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  for (final mobile in [false, true]) {
    testWidgets('card settlement on ${mobile ? "mobile" : "desktop"}', (
      tester,
    ) async {
      final data = await seed();
      try {
        await pump(
          tester,
          data.db,
          mobile ? const MobileAccountsScreen() : const AccountsScreen(),
          mobile ? const Size(320, 900) : const Size(1100, 1000),
        );
        final button = find.text('카드값 정산 · ${formatKRW(130000)}');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        for (final action in ['취소', '정산하기']) {
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.text('오늘까지 미납액 ${formatKRW(130000)}'), findsOneWidget);
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
        }
        expect(find.text('미납액 없음'), findsOneWidget);
        final balances = await data.db.accountsDao.getAccountBalances(
          asOf: today,
        );
        final card = balances.firstWhere((a) => a.uuid == data.card.uuid);
        final bank = balances.firstWhere(
          (a) => a.uuid == card.cardPaymentAccountUuid,
        );
        expect(card.balance, 0);
        expect(card.projectedBalance, -50000);
        expect(card.cardSpendingToDate, 30000);
        expect(bank.balance, -130000);
      } finally {
        await close(tester, data.db);
      }
    });

    testWidgets(
      '${mobile ? 'mobile' : 'desktop'} list and detail show both balances and card bill',
      (tester) async {
        final data = await seed();
        try {
          final size = mobile ? const Size(320, 900) : const Size(1100, 1000);
          await pump(
            tester,
            data.db,
            mobile ? const MobileAccountsScreen() : const AccountsScreen(),
            size,
          );
          expect(find.text('이번 결제 · 2026-11-16'), findsOneWidget);
          expect(find.text('이후 청구될 돈'), findsOneWidget);
          expect(find.text('연결 출금계좌'), findsOneWidget);
          expect(find.textContaining(formatKRW(30000)), findsWidgets);
          expect(find.textContaining(formatKRW(80000)), findsWidgets);
          expect(find.text(formatKRW(100000)), findsOneWidget);
          expect(find.textContaining(formatKRW(80000)), findsWidgets);
          expect(tester.takeException(), isNull);
          await pump(
            tester,
            data.db,
            mobile
                ? MobileAccountDetailScreen(accountId: data.card.id)
                : AccountDetailScreen(accountId: data.card.id),
            size,
          );
          expect(find.text('오늘까지 쓴 금액'), findsOneWidget);
          expect(find.text('이번 달 전체 지출액'), findsOneWidget);
          expect(find.text('현재 잔액 · 오늘까지'), findsNothing);
          expect(find.text('이번 결제 · 2026-11-16'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await close(tester, data.db);
        }
      },
    );
  }

  testWidgets(
    'desktop settings save linked bank and adjust today without consuming future spending',
    (tester) async {
      final data = await seed(configured: false);
      try {
        final account = (await data.db.accountsDao.getAccountBalance(
          data.card.id,
          asOf: today,
        ))!;
        await pump(
          tester,
          data.db,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  AccountFormDialog.show(context, account: account),
              child: const Text('편집 열기'),
            ),
          ),
          const Size(900, 1200),
        );
        await tester.tap(find.text('편집 열기'));
        await tester.pumpAndSettle();
        for (final entry in [
          ('card-payment-day', '3일'),
          ('card-closing-day', '5일'),
          ('card-payment-account', '주거래 통장'),
        ]) {
          await tester.tap(find.byKey(ValueKey(entry.$1)));
          await tester.pumpAndSettle();
          await tester.tap(find.text(entry.$2).last);
          await tester.pumpAndSettle();
        }
        final balance = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == '오늘까지 쓴 금액',
        );
        expect(tester.widget<TextField>(balance).controller!.text, '30,000');
        await tester.enterText(balance, '20000');
        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();
        final saved = (await data.db.accountsDao.getAccountBalance(
          data.card.id,
          asOf: today,
        ))!;
        // Closing on the 5th means the new usage period starts on Nov 6.
        // The Nov 5 purchase remains in the previous period.
        expect(saved.balance, -150000);
        expect(saved.projectedBalance, -200000);
        expect(saved.cardSpendingToDate, 20000);
        expect(saved.cardMonthSpending, 70000);
        expect(saved.cardPaymentDay, 3);
        expect(saved.cardClosingDay, 5);
        expect(saved.cardSpendingStart, '2026-11-06');
        expect(saved.cardPaymentAccountName, '주거래 통장');
        expect(tester.takeException(), isNull);
      } finally {
        await close(tester, data.db);
      }
    },
  );

  testWidgets(
    'mobile edit starts from today balance and preserves card settings',
    (tester) async {
      final data = await seed();
      try {
        await pump(
          tester,
          data.db,
          const MobileAccountsScreen(),
          const Size(390, 1000),
        );
        final cardWidget = find
            .ancestor(of: find.text('신용카드'), matching: find.byType(MobileCard))
            .first;
        final menu = find.descendant(
          of: cardWidget,
          matching: find.byType(PopupMenuButton<String>),
        );
        await tester.ensureVisible(menu);
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('수정'));
        await tester.pumpAndSettle();
        final balance = find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == '오늘까지 쓴 금액',
        );
        await tester.ensureVisible(balance);
        expect(
          tester
              .widget<TextField>(balance)
              .controller!
              .text
              .replaceAll(',', ''),
          '30000',
        );
        await tester.tap(balance);
        await tester.pumpAndSettle();
        for (final label in ['C', '2', '00', '00', '=']) {
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(find.text('저장'));
        await tester.tap(find.text('저장'));
        await tester.pumpAndSettle();
        final saved = (await data.db.accountsDao.getAccountBalance(
          data.card.id,
          asOf: today,
        ))!;
        expect(saved.balance, -120000);
        expect(saved.projectedBalance, -170000);
        expect(saved.cardSpendingToDate, 20000);
        expect(saved.cardMonthSpending, 70000);
        expect(saved.cardBilling!.dueAmount, 100000);
        expect(saved.cardBilling!.laterAmount, 70000);
        expect(saved.cardPaymentDay, 14);
        expect(saved.cardPaymentAccountName, '주거래 통장');
        expect(tester.takeException(), isNull);
      } finally {
        await close(tester, data.db);
      }
    },
  );

  for (final mobile in [false, true]) {
    testWidgets('unlinked card on ${mobile ? "mobile" : "desktop"}', (
      tester,
    ) async {
      final data = await seed(configured: false);
      try {
        await pump(
          tester,
          data.db,
          mobile ? const MobileAccountsScreen() : const AccountsScreen(),
          mobile ? const Size(320, 900) : const Size(1100, 1000),
        );
        final button = find.textContaining('카드값 정산');
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.textContaining('출금계좌로 연결해주세요'), findsOneWidget);
        expect(find.text('정산하기'), findsNothing);
      } finally {
        await close(tester, data.db);
      }
    });
    testWidgets(
      '${mobile ? 'mobile' : 'desktop'} entered 415191 is shown separately from 403823 debt',
      (tester) async {
        final data = await seed(reportedAmounts: true);
        try {
          final account = (await data.db.accountsDao.getAccountBalance(
            data.card.id,
            asOf: today,
          ))!;
          final size = mobile ? const Size(390, 1000) : const Size(1000, 1200);
          await pump(
            tester,
            data.db,
            mobile
                ? const MobileAccountsScreen()
                : Builder(
                    builder: (context) => TextButton(
                      onPressed: () =>
                          AccountFormDialog.show(context, account: account),
                      child: const Text('편집 열기'),
                    ),
                  ),
            size,
          );
          if (mobile) {
            final cardWidget = find
                .ancestor(
                  of: find.text('신용카드'),
                  matching: find.byType(MobileCard),
                )
                .first;
            final menu = find.descendant(
              of: cardWidget,
              matching: find.byType(PopupMenuButton<String>),
            );
            await tester.ensureVisible(menu);
            await tester.tap(menu);
            await tester.pumpAndSettle();
            await tester.tap(find.text('수정'));
          } else {
            await tester.tap(find.text('편집 열기'));
          }
          await tester.pumpAndSettle();
          final field = find.byWidgetPredicate(
            (widget) =>
                widget is TextField &&
                widget.decoration?.labelText == '오늘까지 쓴 금액',
          );
          await tester.ensureVisible(field);
          expect(
            tester
                .widget<TextField>(field)
                .controller!
                .text
                .replaceAll(',', ''),
            '431210',
          );
          if (mobile) {
            await tester.tap(field);
            await tester.pumpAndSettle();
            for (final label in ['C', '4', '1', '5', '1', '9', '1', '=']) {
              await tester.tap(find.text(label).last);
              await tester.pumpAndSettle();
            }
          } else {
            await tester.enterText(field, '415191');
          }
          await tester.ensureVisible(find.text('저장'));
          await tester.tap(find.text('저장'));
          await tester.pumpAndSettle();
          await pump(
            tester,
            data.db,
            mobile
                ? MobileAccountDetailScreen(accountId: data.card.id)
                : AccountDetailScreen(accountId: data.card.id),
            size,
          );
          expect(find.text('기간 사용액 ${formatKRW(415191)}'), findsOneWidget);
          expect(find.text('미결제 잔액 ${formatKRW(403823)}'), findsOneWidget);
          expect(find.text(formatKRW(415191)), findsOneWidget);
          expect(find.text('사용액 집계 2026-11-01 ~ 2026-11-30'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await close(tester, data.db);
        }
      },
    );
  }
}
